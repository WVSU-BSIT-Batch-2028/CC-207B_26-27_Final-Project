// LIVE data from Supabase REST (PostgREST) with the publishable key. RLS limits every table to
// published/verified rows; queries also filter explicitly and name their columns.
import { looksLikeRoomCode, normalizeRoomCode } from "../search";
import type { BuildingDetails, BuildingRef, CampusPaths, Faculty, FloorPlan, Place, PlaceView, ProcessGuide, RoomSpot } from "../types";
import { assembleBuilding } from "./building";

const url = import.meta.env.VITE_SUPABASE_URL?.replace(/\/$/, "");
const key = import.meta.env.VITE_SUPABASE_ANON_KEY;

export const isLiveConfigured = Boolean(url && key);
export const functionsUrl = url ? `${url}/functions/v1` : "";
export const publishableKey = key ?? "";

export class RestError extends Error {
  constructor(public status: number, public code?: string) { super(`Supabase REST ${status}`); }
}

async function get<T>(path: string): Promise<T> {
  const res = await fetch(`${url}/rest/v1/${path}`, {
    headers: { apikey: key!, Authorization: `Bearer ${key}`, Accept: "application/json" },
  });
  if (!res.ok) {
    let code: string | undefined;
    try { code = (await res.json()).code; } catch { /* Non-JSON error response. */ }
    throw new RestError(res.status, code);
  }
  return (await res.json()) as T;
}

/** Characters that have meaning inside a PostgREST filter value. */
const clean = (s: string) => s.replace(/[*,()\\]/g, " ").trim();

// ---- Places ------------------------------------------------------------------------------
interface Row {
  id: string; kind: Place["kind"]; name: string; short_name: string | null; room_code: string | null; room_label?: string | null; aka?: string[] | null;
  floor: number | null; parent_id: string | null; lng: number | null; lat: number | null;
  status: Place["status"]; source: string | null; parent?: Row | null;
  description?: string | null; photo_url?: string | null; phone_extension?: string | null;
}

function toPlace(r: Row): Place {
  return {
    id: r.id, kind: r.kind, name: r.name, shortName: r.short_name ?? undefined, roomCode: r.room_code ?? undefined, roomLabel: r.room_label ?? undefined,
    floor: r.floor ?? undefined, parentId: r.parent_id ?? undefined, lng: r.lng ?? undefined, lat: r.lat ?? undefined,
    status: r.status, source: r.source ?? undefined, description: r.description ?? undefined,
    photoUrl: r.photo_url ?? undefined, phoneExtension: r.phone_extension ?? undefined,
  };
}

const toView = (r: Row): PlaceView => ({ place: toPlace(r), parent: r.parent && !Array.isArray(r.parent) ? toPlace(r.parent) : undefined });
// `parent:parent_id(*)` embeds the row parent_id points to (one object); `parent:places!parent_id(*)`
// would make PostgREST return the row's children as a list instead.
const SELECT = "select=*,parent:parent_id(*)";
const places = (query: string) => get<Row[]>(`places?${SELECT}&status=eq.verified&${query}`);


export async function liveSearch(q: string): Promise<PlaceView[]> {
  const trimmed = q.trim();
  if (!trimmed) return [];

  // First: exact canonical room-code search.
  if (looksLikeRoomCode(trimmed)) {
    const code = normalizeRoomCode(trimmed);

    const exactMatches = await places(
      `room_code=eq.${encodeURIComponent(code)}`
    );

    if (exactMatches.length > 0) {
      return exactMatches.map(toView);
    }
  }
  const n = clean(trimmed).toLocaleLowerCase();
  const direct = await places(`or=(name.ilike.*${encodeURIComponent(n)}*,short_name.ilike.${encodeURIComponent(n)})&limit=25`);
  if (direct.length > 0) return direct.map(toView);
  const rows = await places("order=id.asc&limit=500");
  return rows.filter((row) => [row.room_label, ...(row.aka ?? [])].some((label) => label?.toLocaleLowerCase().includes(n))).slice(0, 25).map(toView);
}

export async function liveGetPlace(id: string): Promise<PlaceView | null> {
  const rows = await places(`id=eq.${encodeURIComponent(id)}&limit=1`);
  return rows[0] ? toView(rows[0]) : null;
}

export async function liveList(): Promise<PlaceView[]> {
  const pageSize = 500;
  const allRows: Row[] = [];

  for (let offset = 0; ; offset += pageSize) {
    const page = await places(
      `order=name.asc,id.asc&limit=${pageSize}&offset=${offset}`
    );

    allRows.push(...page);

    if (page.length < pageSize) break;
  }

  return allRows.map(toView);
}

// ---- Faculty -----------------------------------------------------------------------------
export const FACULTY_COLUMNS = "record_id,full_name,college_unit,college_code,department,position_title";
export const FACULTY_0002_COLUMNS = "id,full_name,department,college_id,office_id,official_email,office_hours,verified_at";
const FACULTY_PUBLIC_COLUMNS = "id,full_name,department,position_title,official_email,office_hours,college_name,college_code," +
  "office_id,office_name,office_floor,office_lng,office_lat,office_parent_id,office_parent_name,office_parent_lng,office_parent_lat";

interface FacultyPublicRow {
  id: string; full_name: string; department: string | null; position_title: string | null;
  official_email: string | null; office_hours: string | null;
  college_name: string | null; college_code: string | null;
  office_id: string | null; office_name: string | null; office_floor: number | null; office_lng: number | null; office_lat: number | null;
  office_parent_id: string | null; office_parent_name: string | null; office_parent_lng: number | null; office_parent_lat: number | null;
}

function toPublicFaculty(row: FacultyPublicRow): Faculty {
  const { office_id, office_name, office_parent_id, office_parent_name } = row;
  return {
    id: row.id, fullName: row.full_name, department: row.department ?? undefined, positionTitle: row.position_title ?? undefined,
    officialEmail: row.official_email ?? undefined, officeHours: row.office_hours ?? undefined,
    collegeUnit: row.college_name ?? undefined, collegeCode: row.college_code ?? undefined, isDemo: false,
    office: office_id && office_name ? {
      id: office_id, name: office_name, status: "verified", floor: row.office_floor ?? undefined,
      lng: row.office_lng ?? undefined, lat: row.office_lat ?? undefined,
      parent: office_parent_id && office_parent_name ? {
        id: office_parent_id, name: office_parent_name, status: "verified",
        lng: row.office_parent_lng ?? undefined, lat: row.office_parent_lat ?? undefined,
      } : undefined,
    } : undefined,
  };
}

interface LegacyDirectoryRow {
  record_id: string | number; full_name: string; college_unit: string | null; college_code: string | null;
  department: string | null; position_title: string | null;
}
interface FacultyTableRow {
  id: string; full_name: string; department?: string | null; position_title?: string | null;
  college_id: string | null; office_id: string | null;
  official_email?: string | null; office_hours?: string | null;
}

async function fromFacultyTable(rows: FacultyTableRow[]): Promise<Faculty[]> {
  const ids = [...new Set(rows.flatMap((row) => [row.office_id, row.college_id]).filter((id): id is string => !!id))];
  const linked = ids.length ? await places(`id=in.(${ids.map((id) => `"${encodeURIComponent(clean(id))}"`).join(",")})`) : [];
  const byId = new Map(linked.map((row) => [row.id, row]));
  return rows.map((row) => {
    const office = row.office_id ? byId.get(row.office_id) : undefined;
    const college = row.college_id ? byId.get(row.college_id) : undefined;
    return {
      id: row.id, fullName: row.full_name, department: row.department ?? undefined, positionTitle: row.position_title ?? undefined,
      officialEmail: row.official_email ?? undefined, officeHours: row.office_hours ?? undefined,
      collegeUnit: college?.name, collegeCode: college?.short_name ?? undefined, isDemo: false,
      office: office && (office.kind === "office" || office.kind === "room") ? {
        id: office.id, name: office.name, floor: office.floor ?? undefined, status: office.status,
        lng: office.lng ?? undefined, lat: office.lat ?? undefined,
        parent: office.parent ? {
          id: office.parent.id, name: office.parent.name, status: office.parent.status,
          lng: office.parent.lng ?? undefined, lat: office.parent.lat ?? undefined,
        } : undefined,
      } : undefined,
    };
  });
}

async function facultyQuery({ name = "", id }: { name?: string; id?: string }): Promise<Faculty[]> {
  const term = encodeURIComponent(clean(name));
  const idFilter = id ? `&id=eq.${encodeURIComponent(id)}` : "";
  const exactName = term ? `&full_name=ilike.*${term}*` : "";
  const search = term ? `&or=(full_name.ilike.*${term}*,position_title.ilike.*${term}*,official_email.ilike.*${term}*)` : "";
  const query = id ? "&limit=1" : "&order=full_name.asc,id.asc&limit=500";
  try {
    return (await get<FacultyPublicRow[]>(`wayfinder_faculty?select=${FACULTY_PUBLIC_COLUMNS}${idFilter}${search}${query}`)).map(toPublicFaculty);
  } catch (error) {
    if (!(error instanceof RestError && error.status === 404)) throw error;
  }

  // Older deployments used either the publication view or the migration's original faculty table.
  const legacyId = id ? `&record_id=eq.${encodeURIComponent(id)}` : "";
  try {
    const rows = await get<LegacyDirectoryRow[]>(
      `faculty_directory?select=${FACULTY_COLUMNS}&is_published=eq.true&review_status=eq.verified${exactName}${legacyId}&order=full_name.asc&limit=${id ? 1 : 100}`,
    );
    return rows.map((row) => ({
      id: String(row.record_id), fullName: row.full_name, collegeUnit: row.college_unit ?? undefined,
      collegeCode: row.college_code ?? undefined, department: row.department ?? undefined,
      positionTitle: row.position_title ?? undefined, isDemo: false,
    }));
  } catch (error) {
    if (!(error instanceof RestError)) throw error;
    if (error.code === "42703") {
      const rows = await get<FacultyTableRow[]>(
        `faculty_directory?select=id,full_name,position_title,college_id,office_id,official_email,office_hours&status=eq.verified${idFilter}${search}${query}`,
      );
      return fromFacultyTable(rows);
    }
    if (error.status !== 404) throw error;
    return fromFacultyTable(await get<FacultyTableRow[]>(`faculty?select=${FACULTY_0002_COLUMNS}${exactName}${idFilter}${query}`));
  }
}

export const liveSearchFaculty = (name: string) => facultyQuery({ name });

export async function liveGetFaculty(id: string): Promise<Faculty | null> {
  return (await facultyQuery({ id }))[0] ?? null;
}

// ---- Processes (0004_processes.sql) ------------------------------------------------------
interface ProcessRow {
  id: string; name: string; summary: string | null; before_you_start: string | null;
  process_requirements: { position: number; kind: "document" | "note"; text: string }[];
  process_steps: { position: number; office_place_id: string | null; title: string; action: string }[];
}
const PROCESS_SELECT =
  "select=id,name,summary,before_you_start,process_requirements(position,kind,text),process_steps(position,office_place_id,title,action)";

const toProcess = (r: ProcessRow): ProcessGuide => ({
  id: r.id, name: r.name, summary: r.summary ?? undefined, beforeYouStart: r.before_you_start ?? undefined,
  requirements: [...(r.process_requirements ?? [])].sort((a, b) => a.position - b.position),
  steps: [...(r.process_steps ?? [])].sort((a, b) => a.position - b.position)
    .map((s) => ({ position: s.position, officePlaceId: s.office_place_id ?? undefined, title: s.title, action: s.action })),
  isDemo: false,
});

export async function liveProcesses(q: string): Promise<ProcessGuide[]> {
  const n = clean(q);
  const filter = n ? `&or=(name.ilike.*${encodeURIComponent(n)}*,summary.ilike.*${encodeURIComponent(n)}*)` : "";
  return (await get<ProcessRow[]>(`processes?${PROCESS_SELECT}&is_published=eq.true&status=eq.verified${filter}&order=name.asc`)).map(toProcess);
}

export async function liveProcess(id: string): Promise<ProcessGuide | null> {
  const rows = await get<ProcessRow[]>(`processes?${PROCESS_SELECT}&is_published=eq.true&status=eq.verified&id=eq.${encodeURIComponent(id)}`);
  return rows[0] ? toProcess(rows[0]) : null;
}

// ---- Campus paths (0005_campus_paths.sql) ------------------------------------------------
interface PlanRow { id: string; building_id: string; floor: number; label: string | null; image_url: string; width_px?: number | null; height_px?: number | null }
/**
 * floor_plans.image_url may be a full URL, an app path (/demo/...), or a Storage path
 * ("floor-plans/quezon-hall-floor-1.png") that resolves against this project's public Storage URL,
 * so SQL never needs the project URL.
 */
export const storageUrl = (u: string) => (/^(https?:)?\/\//.test(u) || u.startsWith("/") ? u : `${url}/storage/v1/object/public/${u.replace(/^\/+/, "")}`);
const toPlan = (f: PlanRow): FloorPlan => ({
  id: f.id, buildingId: f.building_id, floor: f.floor ?? null, label: f.label ?? undefined, imageUrl: storageUrl(f.image_url),
  width: f.width_px ?? undefined, height: f.height_px ?? undefined,
});
interface SpotRow { id: string; floor_plan_id: string; place_id: string; label: string; shape: RoomSpot["shape"]; x: number; y: number; w: number | null; h: number | null; points: [number, number][] | null }

/** Room positions on blueprints (0007). Before that migration is applied the table 404s: no spots yet. */
async function liveRoomSpots(): Promise<RoomSpot[]> {
  try {
    const rows = await get<SpotRow[]>("floor_plan_rooms?select=id,floor_plan_id,place_id,label,shape,x,y,w,h,points&status=eq.verified");
    return rows.map((r) => ({ id: r.id, floorPlanId: r.floor_plan_id, placeId: r.place_id, label: r.label, shape: r.shape, x: r.x, y: r.y, w: r.w ?? undefined, h: r.h ?? undefined, points: r.points ?? undefined }));
  } catch (e) {
    if (e instanceof RestError && e.status === 404) return [];
    throw e;
  }
}

export async function liveWalkGraph(): Promise<Pick<CampusPaths, "entrances" | "nodes" | "edges">> {
  const v = "status=eq.verified";
  const [entrances, nodes, edges] = await Promise.all([
    // select=* so position_source (proposed 0008) is picked up once it exists; until then every row is "survey".
    get<{ id: string; building_id: string; name: string; lng: number; lat: number; node_id: string | null; position_source?: string | null }[]>(`entrances?select=*&${v}`),
    get<{ id: string; lng: number; lat: number; landmark?: string | null }[]>(`walk_nodes?select=*&${v}`),
    get<{ id: string; from_node: string; to_node: string; length_m: number | null; pedestrian_access?: string | null; way_name?: string | null; access_note?: string | null }[]>(`walk_edges?select=*&${v}`),
  ]);
  return {
    entrances: entrances.map((e) => ({
      id: e.id, buildingId: e.building_id, name: e.name, lng: e.lng, lat: e.lat, nodeId: e.node_id ?? undefined,
      positionSource: e.position_source === "map_estimate" ? "map_estimate" : "survey",
    })),
    nodes: nodes.map((n) => ({ ...n, landmark: n.landmark ?? undefined })),
    edges: edges.map((e) => ({ id: e.id, from: e.from_node, to: e.to_node, lengthM: e.length_m ?? undefined,
      access: e.pedestrian_access ?? undefined, wayName: e.way_name ?? undefined, accessNote: e.access_note ?? undefined })),
  };
}

export async function liveCampus(): Promise<CampusPaths> {
  const [graph, floorPlans, roomSpots] = await Promise.all([
    liveWalkGraph(),
    get<PlanRow[]>("floor_plans?select=*&status=eq.verified"),
    liveRoomSpots(),
  ]);
  return { ...graph, floorPlans: floorPlans.map(toPlan), roomSpots };
}

// ---- Building card (0006_building_features.sql) ------------------------------------------
/**
 * The verified place linked to a tapped polygon (or a place ID), with its rooms, offices and approved
 * floor plans. null = no verified link: the card still opens with the map's building name.
 * A 404 (migration 0006 not applied yet) also means "no link", never an error for the student.
 */
export async function liveBuilding(ref: BuildingRef): Promise<BuildingDetails | null> {
  const v = "status=eq.verified";
  try {
    let placeId: string | undefined;
    if ("placeId" in ref) placeId = ref.placeId;
    else {
      const ids = ref.featureIds.filter((n) => Number.isInteger(n) && n > 0);
      if (!ids.length) return null;
      const link = await get<{ place_id: string }[]>(`building_features?select=place_id&feature_id=in.(${ids.join(",")})&${v}&order=feature_id.asc&limit=1`);
      placeId = link[0]?.place_id;
    }
    if (!placeId) return null;
    const id = encodeURIComponent(placeId);
    const [rows, children, floorPlans, featureLinks] = await Promise.all([
      // A gate is a landmark record linked to its polygon the same way (route survey).
      get<(Row & { description?: string | null; photo_url?: string | null })[]>(`places?select=*&id=eq.${id}&kind=in.(building,landmark)&${v}&limit=1`),
      get<Row[]>(`places?select=*&parent_id=eq.${id}&${v}&order=name.asc&limit=500`),
      get<PlanRow[]>(`floor_plans?select=*&building_id=eq.${id}&${v}&order=floor.asc`),
      get<{ feature_id: number }[]>(`building_features?select=feature_id&place_id=eq.${id}&${v}`),
    ]);
    const row = rows[0];
    if (!row) return null;
    return assembleBuilding({
      place: toPlace(row), description: row.description ?? undefined, photoUrl: row.photo_url ?? undefined,
      children: children.map(toPlace),
      floorPlans: floorPlans.map(toPlan),
      featureIds: featureLinks.map((l) => l.feature_id),
    });
  } catch (e) {
    if (e instanceof RestError && e.status === 404) return null;
    throw e;
  }
}
