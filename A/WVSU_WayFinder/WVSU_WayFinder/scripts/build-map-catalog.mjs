// Build the shared offline map catalog from the verified SQL seed. --check audits without writing.
import { PGlite } from '@electric-sql/pglite';
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { basename } from 'node:path';

const read = (path) => readFileSync(path, 'utf8');
const check = process.argv.includes('--check');
const migrations = readdirSync('supabase/migrations').filter((f) => f.endsWith('.sql')).sort();
const drafts = ['blueprint_rooms_draft.sql', 'pilot_quezon_hall_qh1.sql', 'floor_plans_18_publish.sql'];
const seed = read('supabase/seed/room_directory.sql');
const appIds = {
  administration: 'administration', 'center-for-foreign-languages': 'cfl', 'cict-building': 'cict-building',
  'college-of-business-and-management': 'cbm', 'college-of-communication': 'coc', 'college-of-dentistry': 'cod',
  'college-of-medicine-roxas-hall': 'com-roxas', 'psfw-building-college-of-medicine-annex-1': 'com-annex1',
  'college-of-medicine-annex-3': 'com-annex3', 'com-sdg-rooms': 'com-sdg-rooms', 'coop-building': 'coop',
  hometel: 'hometel', 'quezon-hall': 'quezon-hall', 'cop-building': 'cop', 'college-of-law': 'col',
  'research-building-1': 'rb1', 'research-building-2': 'rb2', 'new-academic-building': 'nab',
  'rizal-hall': 'rizal-hall', 'college-of-nursing': 'nursing',
  'college-of-education': 'coe',
};

async function database() {
  const db = new PGlite();
  await db.exec(`create role anon; create role authenticated; create role service_role;
    create schema auth; create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql as $$ select null::uuid $$;
    create schema storage;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (name text, bucket_id text);
    create function storage.foldername(name text) returns text[] language sql as $$ select string_to_array(name, '/') $$;`);
  for (const file of migrations) await db.exec(read(`supabase/migrations/${file}`));
  return db;
}

const db = await database();
await db.exec(seed);
await db.exec(read('supabase/seed/campus_walkways.sql'));
const rows = async (sql) => (await db.query(sql)).rows;
const buildings = (await rows(`select id, name, short_name, aka, lat, lng, description from places
  where kind = 'building' and status = 'verified' order by id`)).map((b) => ({ ...b, app: appIds[b.id.slice(5)] ?? b.id }));
const verifiedPlans = await rows(`select f.id, f.building_id, f.floor, f.label, f.image_url from floor_plans f
  join places b on b.id = f.building_id and b.status = 'verified' where f.status = 'verified' order by f.id`);
const assetDirectories = ['public/wf/floors', 'mobile/assets/wf/floors'];
const plans = verifiedPlans.map(({ image_url, ...plan }) => {
  const file = basename(image_url);
  const png = readFileSync(`supabase/seed/floor-plans/${file}`);
  for (const dir of assetDirectories) {
    const path = `${dir}/${file}`;
    if (check) {
      if (!png.equals(readFileSync(path))) throw new Error(`Image differs from SQL seed: ${path}`);
    } else writeFileSync(path, png);
  }
  return { ...plan, src: `assets/floors/${file}`, w: png.readUInt32BE(16), h: png.readUInt32BE(20) };
});
const rooms = await rows(`select r.id, r.parent_id as building_id, r.name, r.room_label, r.room_code,
  coalesce(r.room_type, r.kind) as type, r.floor, r.aka, r.review_note
  from places r join places b on b.id = r.parent_id and b.kind = 'building' and b.status = 'verified'
  where r.kind in ('room', 'office') and r.status = 'verified' order by r.id`);
const spots = await rows(`select s.id, s.place_id, s.floor_plan_id, s.shape, s.x, s.y, s.w, s.h, s.points
  from floor_plan_rooms s join places r on r.id = s.place_id and r.status = 'verified'
  join floor_plans p on p.id = s.floor_plan_id and p.status = 'verified' and p.building_id = r.parent_id
       and p.floor is not distinct from r.floor where s.status = 'verified' order by s.id`);
const prefixes = await rows("select prefix, building_id from room_code_prefixes where status = 'verified' order by prefix");
const paths = {
  entrances: await rows(`select id, building_id as "buildingId", name, lng, lat, node_id as "nodeId"
    from entrances where status = 'verified' order by id`),
  nodes: await rows("select id, lng, lat, landmark from walk_nodes where status = 'verified' order by id"),
  edges: await rows(`select id, from_node as "from", to_node as "to", length_m as "lengthM", pedestrian_access as access, way_name as "wayName", access_note as "accessNote"
    from walk_edges where status = 'verified' order by id`),
};
// Inverse of the campus-outline fit in build_room_directory.py, for display only.
const projection = [[1.4723286663558611e-5, 6.58086661148596e-8, 122.55905821557585],
  [2.124032844678229e-8, -1.4268644499158765e-5, 10.71758498538617]];
const data = { buildings, plans, rooms, spots, prefixes, paths, projection };
const output = 'mobile/assets/wf/map-catalog.json';
const json = JSON.stringify(data) + '\n';
if (check) {
  if (read(output).replace(/\r\n/g, '\n') !== json) throw new Error(`Regenerate ${output} with node scripts/build-map-catalog.mjs`);
} else writeFileSync(output, json);
await db.close();

// Replay the older intake separately. Its records are audited here and never exported to the apps.
const audit = await database();
for (const file of drafts) {
  await audit.exec(read(`supabase/drafts/${file}`).replace("'<REVIEWER NAME>'::text", "'local SQL audit'::text"));
}
await audit.exec(seed);
const all = (await audit.query("select id, parent_id as building_id, name, floor, status from places where kind in ('room','office') order by id")).rows;
const submittedIds = new Set(rooms.map((r) => r.id));
const positioned = new Set(spots.map((s) => s.place_id));
const draftOnly = all.filter((r) => !submittedIds.has(r.id));
const draftPlans = (await audit.query('select id from floor_plans order by id')).rows.filter((r) => !plans.some((p) => p.id === r.id));
const draftSpots = (await audit.query('select id, place_id, floor_plan_id, status from floor_plan_rooms order by id')).rows.filter((r) => !spots.some((s) => s.id === r.id));
const neighbors = new Map(paths.nodes.map((n) => [n.id, []]));
for (const edge of paths.edges) {
  if (!neighbors.has(edge.from) || !neighbors.has(edge.to)) continue;
  if (edge.access == null || edge.access === 'both' || edge.access === 'forward') neighbors.get(edge.from).push(edge.to);
  if (edge.access == null || edge.access === 'both' || edge.access === 'reverse') neighbors.get(edge.to).push(edge.from);
}
const reachable = (starts) => {
  const component = new Set(starts.filter((id) => neighbors.has(id)));
  for (const id of component) for (const next of neighbors.get(id)) component.add(next);
  return component;
};
const connected = new Set();
for (const entrance of paths.entrances) {
  const served = reachable([entrance.nodeId]);
  for (const target of paths.entrances) {
    if (target.buildingId !== entrance.buildingId && served.has(target.nodeId)) connected.add(target.buildingId);
  }
}
const gateNodes = reachable(paths.entrances.filter((e) => e.buildingId === 'landmark-entrance-main-gate').map((e) => e.nodeId));
console.log('Main Gate reachable SQL buildings:', buildings.filter((b) => paths.entrances.some((e) => e.buildingId === b.id && gateNodes.has(e.nodeId))).map((b) => b.name));
console.table(buildings.map((b) => {
  const listed = rooms.filter((r) => r.building_id === b.id);
  return { building: b.name, sql: all.filter((r) => r.building_id === b.id).length, app: listed.length,
    noPlan: listed.filter((r) => !plans.some((p) => p.building_id === b.id && p.floor === r.floor)).length,
    noFloorNumber: listed.filter((r) => r.floor === null).length,
    noHighlight: listed.filter((r) => !positioned.has(r.id)).length, noRoute: connected.has(b.id) ? 0 : listed.length,
    draftOnly: draftOnly.filter((r) => r.building_id === b.id).length };
}));
console.log({ records: all.length, app: rooms.length, plans: plans.length, highlights: positioned.size,
  entrances: paths.entrances.length, edges: paths.edges.length, draftOnly, draftPlans, draftSpots });
console.log('Published without a highlight:', rooms.filter((r) => !positioned.has(r.id)));
await audit.close();
