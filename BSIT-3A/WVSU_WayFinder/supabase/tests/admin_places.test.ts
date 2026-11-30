// @vitest-environment node
import { PGlite } from "@electric-sql/pglite";
import { readFileSync, readdirSync } from "node:fs";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 45_000 });

const ADMIN = "00000000-0000-0000-0000-00000000000a";
const MEMBER = "00000000-0000-0000-0000-00000000000b";
const INACTIVE = "00000000-0000-0000-0000-00000000000c";
const migrationFile = "0013_wayfinder_place_admin.sql";
const migration = readFileSync(`supabase/migrations/${migrationFile}`, "utf8");
const rollback = readFileSync("supabase/production/place_admin_rollback.sql", "utf8");
let db: PGlite;
let previousContract: unknown[];

async function baseContract() {
  return (await db.query(`
    select c.relname, c.relacl::text as acl, c.relrowsecurity, c.relforcerowsecurity,
           (select array_agg(pg_get_triggerdef(t.oid) order by t.tgname)
             from pg_trigger t where t.tgrelid = c.oid and not t.tgisinternal) as triggers,
           (select jsonb_agg(p order by p.polname) from pg_policy p where p.polrelid = c.oid) as policies
      from pg_class c where c.oid in ('places'::regclass, 'faculty_directory'::regclass, 'wayfinder_admins'::regclass)
     order by c.relname
  `)).rows;
}

beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    grant usage on schema public to anon, authenticated, service_role;
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    grant usage on schema auth to anon, authenticated;
    insert into auth.users values ('${ADMIN}'), ('${MEMBER}'), ('${INACTIVE}');
    create schema storage;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (id serial primary key, bucket_id text, name text);
    alter table storage.objects enable row level security;
    create function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name, '/') $$;
  `);
  const files = readdirSync("supabase/migrations").filter(file => file.endsWith(".sql")).sort();
  for (const file of files.filter(file => file < migrationFile)) {
    await db.exec(readFileSync(`supabase/migrations/${file}`, "utf8"));
  }
  await db.exec(`
    insert into wayfinder_admins (user_id, is_active) values ('${ADMIN}', true), ('${INACTIVE}', false);
    insert into places (id, kind, name, status) values
      ('test-building', 'building', 'Test Building', 'verified'),
      ('test-demo', 'landmark', 'Test Sample', 'demo'),
      ('test-archived', 'landmark', 'Test Archive', 'archived'),
      ('test-college', 'college', 'Test College', 'unverified');
    insert into places (id, kind, name, parent_id, status)
      values ('test-unit', 'unit', 'Test Unit', 'test-college', 'unverified');
    insert into places (id, kind, name, room_code, parent_id, status, source, verified_by, verified_at,
                        short_name, room_label, room_type, aka, review_note)
      values ('test-office', 'office', 'Test Office', 'OF11', 'test-building', 'verified',
        'Original source', 'original reviewer', '2026-01-01T00:00:00Z', 'Office short',
        'Printed office', 'office', array['Alias'], 'Synthetic review note');
    -- A broader existing grant simulates manual project drift. The patch must preserve it.
    grant insert on places to anon;
    alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
    alter default privileges in schema public grant execute on functions to anon, service_role;
  `);
  previousContract = await baseContract();
  await db.exec(migration);
});

afterAll(async () => { await db?.close(); });

async function as<T>(role: "anon" | "authenticated" | "service_role", user: string, sql: string, values: unknown[] = []) {
  await db.exec(`set role ${role}; select set_config('test.uid', '${user}', false);`);
  try {
    return (await db.query<T>(sql, values)).rows;
  } finally {
    await db.exec("reset role;");
  }
}

const admin = <T>(sql: string, values?: unknown[]) => as<T>("authenticated", ADMIN, sql, values);
const saveQuery = "select public.save_wayfinder_place($1, $2, $3) as id";
const save = (id: string, values: Record<string, unknown>, version: string | null = null) =>
  admin<{ id: string }>(saveQuery, [id, JSON.stringify(values), version]);

async function place(id: string) {
  const [row] = await admin<{
    id: string; name: string; status: string; source: string | null; verified_by: string | null;
    verified_at: string | null; updated_at: string; short_name: string | null; parent_id: string | null;
  }>(`select id, name, status, source, verified_by, verified_at::text, updated_at::text, short_name, parent_id
      from wayfinder_admin_places where id = $1`, [id]);
  return row;
}

describe("guarded place administration", () => {
  it("denies anonymous, ordinary authenticated, inactive, and missing-identity callers", async () => {
    await expect(as("anon", "", "select id from wayfinder_admin_places")).rejects.toMatchObject({ code: "42501" });
    for (const user of [MEMBER, INACTIVE, ""]) {
      await expect(as("authenticated", user, "select id from wayfinder_admin_places")).resolves.toEqual([]);
      await expect(as("authenticated", user, saveQuery, ["test-denied", '{"kind":"landmark","name":"Denied"}', null]))
        .rejects.toMatchObject({ code: "42501", message: expect.stringMatching(/active wayfinder administrator/i) });
    }
    for (const role of ["anon", "service_role"] as const) {
      await expect(as(role, ADMIN, saveQuery, ["test-denied", '{"kind":"landmark","name":"Denied"}', null]))
        .rejects.toMatchObject({ code: "42501" });
    }
    await expect(admin("update wayfinder_admin_places set name = 'Denied'")).rejects.toMatchObject({ code: "42501" });
  });

  it("reads every status with explicit provenance while preserving base grants and policies", async () => {
    const rows = await admin<{ status: string }>("select id, status from wayfinder_admin_places order by name, id");
    expect(new Set(rows.map(row => row.status))).toEqual(new Set(["verified", "unverified", "demo", "archived"]));
    expect(await place("test-office")).toMatchObject({ source: "Original source", verified_by: "original reviewer" });
    expect(await baseContract()).toEqual(previousContract);
    await expect(as("anon", "", "select source from places where id = 'test-office'"))
      .resolves.toEqual([{ source: "Original source" }]);
  });

  it("creates drafts and publishes, preserves a verified no-op, then archives and republishes", async () => {
    await expect(save("test-new", { kind: "room", name: "New Room", parent_id: "test-building", room_code: "new-22" }))
      .resolves.toEqual([{ id: "test-new" }]);
    const draft = await place("test-new");
    expect(draft).toMatchObject({ status: "unverified", verified_by: null, verified_at: null });
    await expect(save(draft.id, { status: "verified", source: " \t\n" }, draft.updated_at))
      .rejects.toMatchObject({ code: "22023", message: expect.stringMatching(/information source/i) });
    await save(draft.id, { status: "verified", source: "Synthetic plan" }, draft.updated_at);
    const published = await place(draft.id);
    expect(published).toMatchObject({ status: "verified", verified_by: ADMIN, verified_at: expect.any(String) });
    expect(published.updated_at).not.toBe(draft.updated_at);
    await save(published.id, { status: "verified", name: published.name }, published.updated_at);
    expect(await place(published.id)).toEqual(published);
    await save(published.id, { status: "archived" }, published.updated_at);
    const archived = await place(published.id);
    expect(archived).toMatchObject({ status: "archived", source: "Synthetic plan", verified_by: null, verified_at: null });
    await expect(as("anon", "", "select id from places where id = 'test-new'")).resolves.toEqual([]);
    await save(archived.id, { status: "verified" }, archived.updated_at);
    expect(await place(archived.id)).toMatchObject({ status: "verified", verified_by: ADMIN });
  });

  it("requires explicit reverification of changed facts, rejects forged metadata, and preserves omitted fields", async () => {
    const office = await place("test-office");
    for (const protectedField of ["id", "verified_by", "verified_at", "updated_at"]) {
      await expect(save(office.id, { [protectedField]: "from client" }, office.updated_at))
        .rejects.toMatchObject({ code: "22023" });
    }
    await expect(save(office.id, { name: "Updated Office" }, office.updated_at))
      .rejects.toMatchObject({ code: "22023", message: expect.stringMatching(/explicitly save as published/i) });
    await save(office.id, { name: "Updated Office", status: "verified", short_name: null }, office.updated_at);
    const updated = await place(office.id);
    expect(updated).toMatchObject({ id: office.id, name: "Updated Office", verified_by: ADMIN,
      source: office.source, short_name: null });
    expect(updated.verified_at).not.toBe(office.verified_at);
    expect((await db.query("select room_code, room_label, room_type, aka, review_note from places where id = 'test-office'")).rows)
      .toEqual([{ room_code: "OF11", room_label: "Printed office", room_type: "office", aka: ["Alias"], review_note: "Synthetic review note" }]);
  });

  it("rejects duplicate codes and IDs, invalid edits, and stale updates", async () => {
    await expect(save("test-duplicate", { kind: "room", name: "Duplicate", parent_id: "test-building", room_code: "of-11" }))
      .rejects.toMatchObject({ code: "23505", message: expect.stringMatching(/room code/i) });
    await expect(save("test-building", { kind: "building", name: "Duplicate" })).rejects.toMatchObject({ code: "23505" });
    for (const values of [{ kind: "unknown" }, { status: null }, { name: " \t" }, { floor: 1.5 },
      { lng: "NaN", lat: 0 }, { lng: 181, lat: 0 }, { lng: 121 }, { room_code: "??" }]) {
      await expect(save("test-invalid", { kind: "landmark", name: "Test", ...values })).rejects.toMatchObject({ code: "22023" });
    }
    const before = await place("test-office");
    await save(before.id, { status: "unverified", description: "First editor" }, before.updated_at);
    await expect(save(before.id, { name: "Stale editor" }, before.updated_at))
      .rejects.toMatchObject({ code: "PT409", message: expect.stringMatching(/refresh the directory/i) });
    expect(await place(before.id)).toMatchObject({ name: before.name, verified_by: null, verified_at: null });
    await expect(save("missing", { name: "Missing" }, before.updated_at)).rejects.toMatchObject({ code: "PT409" });
  });

  it("validates relationship targets and blocks self-parenting, cycles, and invalidating child links", async () => {
    for (const parent of [null, "missing", "test-college", "test-bad-room"]) {
      await expect(save("test-bad-room", { kind: "room", name: "Room", parent_id: parent }))
        .rejects.toMatchObject({ code: "22023", message: expect.stringMatching(/parent/i) });
    }
    const college = await place("test-college");
    await expect(save(college.id, { parent_id: "test-unit" }, college.updated_at))
      .rejects.toMatchObject({ code: "22023", message: expect.stringMatching(/cycle/i) });
    const unit = await place("test-unit");
    await save(unit.id, { name: "Updated Unit" }, unit.updated_at);
    expect(await place(unit.id)).toMatchObject({ parent_id: "test-college" });
    const building = await place("test-building");
    await expect(save(building.id, { kind: "landmark" }, building.updated_at))
      .rejects.toMatchObject({ code: "22023", message: expect.stringMatching(/parent of another place/i) });
  });

  it("requires verified buildings for indoor publication and reverification while preserving legacy no-ops", async () => {
    await db.exec(`
      insert into places (id, kind, name) values ('test-pending-building', 'building', 'Pending Building');
      insert into places (id, kind, name, parent_id, status, source, verified_by, verified_at)
      values ('test-legacy-office', 'office', 'Legacy Office', 'test-pending-building', 'verified',
              'Synthetic source', 'previous reviewer', now());
    `);
    await save("test-pending-room", { kind: "room", name: "Pending Room", parent_id: "test-pending-building" });
    await save("test-relocating-room", { kind: "room", name: "Relocating Room", parent_id: "test-building",
      status: "verified", source: "Synthetic evidence" });
    const room = await place("test-pending-room");
    const office = await place("test-legacy-office");
    for (const [id, fields, version] of [
      ["test-direct-office", { kind: "office", name: "New Office", parent_id: "test-pending-building" }, null],
      [room.id, {}, room.updated_at],
      [office.id, { name: "Changed Office" }, office.updated_at],
      ["test-relocating-room", { parent_id: "test-pending-building" }, (await place("test-relocating-room")).updated_at],
    ] as const) {
      await expect(save(id, { ...fields, status: "verified", source: "New evidence" }, version))
        .rejects.toMatchObject({ code: "22023", message: expect.stringMatching(/publish the parent building/i) });
    }
    await save(office.id, { status: "verified" }, office.updated_at);
    expect(await place(office.id)).toEqual(office);
    await save(office.id, { status: "archived" }, office.updated_at);
    expect(await place(office.id)).toMatchObject({ status: "archived" });
  });

  it("rejects building withdrawal without cascading and allows withdrawal after verified links are resolved", async () => {
    await db.exec(`
      insert into places (id, kind, name, status) values ('test-withdraw', 'building', 'Withdraw Hall', 'verified');
      insert into places (id, kind, name, parent_id, status) values
        ('test-withdraw-room', 'room', 'Withdraw Room', 'test-withdraw', 'verified'),
        ('test-withdraw-office', 'office', 'Withdraw Office', 'test-withdraw', 'unverified'),
        ('test-withdraw-college', 'college', 'Withdraw College', 'test-withdraw', 'verified');
    `);
    const building = await place("test-withdraw");
    const room = await place("test-withdraw-room");
    for (const status of ["unverified", "archived", "demo"]) {
      await expect(save(building.id, { status }, building.updated_at))
        .rejects.toMatchObject({ code: "22023", message: expect.stringMatching(/before unpublishing/i) });
    }
    expect(await place(building.id)).toEqual(building);
    expect(await place(room.id)).toEqual(room);
    await save(room.id, { status: "archived" }, room.updated_at);
    const assets = [
      "insert into floor_plans (id, building_id, floor, image_url, status) values ('test-withdraw-plan', 'test-withdraw', 1, '/test.png', 'verified')",
      "insert into entrances (id, building_id, name, lng, lat, status) values ('test-withdraw-entry', 'test-withdraw', 'Entry', 122, 11, 'verified')",
      "insert into building_features (feature_id, place_id, status) values (9001, 'test-withdraw', 'verified')",
      "insert into room_code_prefixes (prefix, building_id, status) values ('WTH', 'test-withdraw', 'verified')",
    ];
    for (const [index, table] of ["floor_plans", "entrances", "building_features", "room_code_prefixes"].entries()) {
      await db.exec(assets[index]);
      await expect(save(building.id, { status: "archived" }, building.updated_at))
        .rejects.toMatchObject({ code: "22023", message: expect.stringMatching(/before unpublishing/i) });
      const foreignKey = table === "building_features" ? "place_id" : "building_id";
      await db.query(`update ${table} set status = 'unverified' where ${foreignKey} = $1`, [building.id]);
    }
    await save(building.id, { status: "archived" }, building.updated_at);
    expect(await place("test-withdraw-college")).toMatchObject({ status: "verified", parent_id: building.id });
    expect(await place("test-withdraw-office")).toMatchObject({ status: "unverified", parent_id: building.id });
  });

  it("protects each inbound kind contract while allowing documented gate and legacy repairs", async () => {
    await db.exec(`
      insert into places (id, kind, name) values
        ('kind-college', 'college', 'College'), ('kind-plan', 'building', 'Plan Building'),
        ('kind-prefix', 'building', 'Prefix Building'), ('kind-entry', 'landmark', 'Entry Gate'),
        ('kind-feature', 'landmark', 'Feature Gate'), ('kind-legacy', 'landmark', 'Legacy Affiliation');
      insert into places (id, kind, name, parent_id) values
        ('kind-office', 'office', 'Office', 'test-building'),
        ('kind-placement', 'room', 'Placed Room', 'test-building'),
        ('kind-process', 'office', 'Process Office', 'test-building');
      insert into faculty_directory (full_name, college_id, office_id)
        values ('Kind Check', 'kind-college', 'kind-office'), ('Legacy Link', 'kind-legacy', null);
      insert into floor_plans (id, building_id, floor, image_url) values ('kind-plan', 'kind-plan', 1, '/test.png');
      insert into floor_plan_rooms (id, floor_plan_id, place_id, label, shape, x, y)
        values ('kind-spot', 'kind-plan', 'kind-placement', 'Spot', 'marker', 0, 0);
      insert into processes (id, name) values ('kind-process', 'Process');
      insert into process_steps (process_id, position, office_place_id, title, action)
        values ('kind-process', 1, 'kind-process', 'Visit', 'Visit the office');
      insert into entrances (id, building_id, name, lng, lat) values ('kind-entry', 'kind-entry', 'Gate', 122, 11);
      insert into building_features (feature_id, place_id) values (9002, 'kind-feature');
      insert into room_code_prefixes (prefix, building_id) values ('KND', 'kind-prefix');
    `);
    for (const [suffix, kind] of [
      ["college", "landmark"], ["office", "landmark"], ["plan", "landmark"], ["placement", "landmark"],
      ["process", "landmark"], ["entry", "unit"], ["feature", "unit"], ["prefix", "landmark"],
    ]) {
      const record = await place(`kind-${suffix}`);
      await expect(save(record.id, { kind, parent_id: null }, record.updated_at))
        .rejects.toMatchObject({ code: "22023", message: expect.stringMatching(/invalidate a linked/i) });
    }
    for (const [suffix, kind] of [["entry", "building"], ["feature", "building"], ["legacy", "unit"],
      ["college", "unit"], ["office", "room"]]) {
      const record = await place(`kind-${suffix}`);
      await expect(save(record.id, { kind }, record.updated_at)).resolves.toEqual([{ id: record.id }]);
    }
    expect((await db.query("select building_id from entrances where id = 'kind-entry'")).rows)
      .toEqual([{ building_id: "kind-entry" }]);
    expect((await db.query("select place_id from building_features where feature_id = 9002")).rows)
      .toEqual([{ place_id: "kind-feature" }]);
  });

  it("keeps faculty administration compatible and rolls back only the new objects", async () => {
    const office = await place("test-office");
    await expect(admin(`
      select save_wayfinder_faculty(null, 'Test Faculty', 'Instructor', 'test-college', 'test-office',
        null, null, 'verified', 'Synthetic directory') as id
    `)).resolves.toEqual([{ id: expect.any(String) }]);
    const facultyQuery = "select college_name, office_name from wayfinder_admin_faculty where full_name = 'Test Faculty'";
    const faculty = await admin(facultyQuery);
    expect(faculty).toEqual([{ college_name: "Test College", office_name: office.name }]);
    await db.exec(rollback);
    expect(await baseContract()).toEqual(previousContract);
    expect(await admin(facultyQuery)).toEqual(faculty);
    await expect(admin("select id from wayfinder_admin_places")).rejects.toMatchObject({ code: "42P01" });
    await expect(admin(saveQuery, [office.id, "{}", null])).rejects.toMatchObject({ code: "42883" });
    await db.exec(migration);
    expect(await place(office.id)).toEqual(office);
  });

  it("fails preflight on a disabled timestamp trigger and leaves the guarded objects absent", async () => {
    await db.exec(rollback);
    await db.exec("alter table places disable trigger trg_wayfinder_places_updated_at");
    try {
      await expect(db.exec(migration)).rejects.toThrow(/expected the existing places updated_at trigger/i);
      await db.exec("rollback");
      await expect(admin("select id from wayfinder_admin_places")).rejects.toMatchObject({ code: "42P01" });
    } finally {
      await db.exec("rollback; alter table places enable trigger trg_wayfinder_places_updated_at");
      await db.exec(migration);
    }
  });

  it("fails preflight when a required inbound foreign key is missing", async () => {
    await db.exec(rollback);
    await db.exec("alter table process_steps drop constraint process_steps_office_place_id_fkey");
    try {
      await expect(db.exec(migration)).rejects.toThrow(/reference or status schema on public\.process_steps\.office_place_id/i);
    } finally {
      await db.exec(`
        rollback;
        alter table process_steps add constraint process_steps_office_place_id_fkey
          foreign key (office_place_id) references places(id) on delete set null;
      `);
      await db.exec(migration);
    }
  });
});
