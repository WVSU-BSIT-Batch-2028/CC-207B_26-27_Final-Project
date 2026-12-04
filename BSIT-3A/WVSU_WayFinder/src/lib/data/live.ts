// LIVE data from Supabase REST (PostgREST) with the publishable key. RLS limits every table to
// published/verified rows; queries also filter explicitly and name their columns.
import { looksLikeRoomCode, normalizeRoomCode } from "../search";
import type { BuildingDetails, BuildingRef, CampusPaths, Faculty, FloorPlan, Place, PlaceView, ProcessDocument, ProcessGuide, RoomSpot } from "../types";
import { processDocumentUrl } from "../processDocuments";
import { assembleBuilding } from "./building";
import { appMode } from "../../config/runtimeMode";

const url = appMode === "live" ? import.meta.env.VITE_SUPABASE_URL?.replace(/\/$/, "") : undefined;
const key = appMode === "live" ? import.meta.env.VITE_SUPABASE_ANON_KEY : undefined;

export const isLiveConfigured = Boolean(url && key);
export const functionsUrl = url ? `${url}/functions/v1` : "";
export const publishableKey = key ?? "";

export class RestError extends Error {
  constructor(public status: number) { super(`Supabase REST ${status}`); }
}

async function get<T>(path: string): Promise<T> {
  if (!isLiveConfigured) throw new Error("Live Supabase access is unavailable.");
  const res = await fetch(`${url}/rest/v1/${path}`, {
    headers: { apikey: key!, Authorization: `Bearer ${key}`, Accept: "application/json" },
  });
  if (!res.ok) throw new RestError(res.status);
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


export async function liveBuildingPhotos(): Promise<Record<string, string>> {
  const rows = await get<{ id: string; photo_url: string | null }[]>(
    "places?select=id,photo_url&kind=in.(building,landmark)&status=eq.verified&photo_url=not.is.null&limit=500",
  );
  const map: Record<string, string> = {};
  for (const row of rows) {
    if (row.photo_url) map[row.id] = row.photo_url;
  }
  return map;
}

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

export async function liveGetPlace(id: string, projection: "details" | "process-office" = "details"): Promise<PlaceView | null> {
  const filter = `id=eq.${encodeURIComponent(id)}&limit=1`;
  const fields = "id,kind,name,status";
  const rows = projection === "process-office"
    ? await get<Row[]>(`places?select=${fields},parent:parent_id(${fields})&status=eq.verified&kind=in.(office,room)&${filter}`)
    : await places(filter);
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

const BUILDING_SELECT = "select=id,kind,name,short_name,floor,parent_id,status,description,photo_url";
const OFFICE_SELECT = "select=id,kind,name,short_name,floor,parent_id,status,description,parent:parent_id(id,kind,name,short_name,status)";

/** Published buildings only, with slim columns for the Directory Buildings tab. */
export async function liveBuildings(): Promise<PlaceView[]> {
  const rows = await get<Row[]>(
    `places?${BUILDING_SELECT}&status=eq.verified&kind=eq.building&order=name.asc,id.asc&limit=500`,
  );
  return rows.map(toView);
}

/**
 * Published offices only, with the building each one sits in. The Offices tab used to download every published
 * place (rooms included) and filter in the browser; this asks the database for offices alone.
 */
export async function liveOffices(): Promise<PlaceView[]> {
  const pageSize = 500;
  const allRows: Row[] = [];
  for (let offset = 0; ; offset += pageSize) {
    const page = await get<Row[]>(
      `places?${OFFICE_SELECT}&status=eq.verified&kind=eq.office&order=name.asc,id.asc&limit=${pageSize}&offset=${offset}`,
    );
    allRows.push(...page);
    if (page.length < pageSize) break;
  }
  return allRows.map(toView);
}

// ---- Faculty -----------------------------------------------------------------------------
const FACULTY_COLUMNS = "id,full_name,position_title,college_id,office_id,official_email,office_hours";
const FACULTY_PLACE_COLUMNS = "id,kind,name,short_name,floor,parent_id,lng,lat,status";

interface FacultyRow {
  id: string; full_name: string; position_title: string | null;
  college_id: string | null; office_id: string | null;
  official_email: string | null; office_hours: string | null;
}

async function verifiedFacultyPlaces(ids: Iterable<string | null>): Promise<Map<string, Row>> {
  const unique = [...new Set([...ids].filter((id): id is string => id !== null))];
  const byId = new Map<string, Row>();
  for (let offset = 0; offset < unique.length; offset += 50) {
    const filter = unique.slice(offset, offset + 50).map((id) => encodeURIComponent(`"${id.replace(/["\\]/g, "\\$&")}"`)).join(",");
    const linked = await get<Row[]>(`places?select=${FACULTY_PLACE_COLUMNS}&status=eq.verified&id=in.(${filter})`);
    for (const place of linked) byId.set(place.id, place);
  }
  return byId;
}

async function facultyQuery(filter: string, pageSize: number): Promise<Faculty[]> {
  const rows: FacultyRow[] = [];
  for (let offset = 0; ; offset += pageSize) {
    const page = await get<FacultyRow[]>(
      `faculty_directory?select=${FACULTY_COLUMNS}&status=eq.verified${filter}&order=full_name.asc,id.asc&limit=${pageSize}&offset=${offset}`,
    );
    rows.push(...page);
    if (pageSize === 1 || page.length < pageSize) break;
  }

  const links = await verifiedFacultyPlaces(rows.flatMap((row) => [row.college_id, row.office_id]));
  const parents = await verifiedFacultyPlaces([...links.values()]
    .filter((place) => (place.kind === "office" || place.kind === "room") && place.parent_id && !links.has(place.parent_id))
    .map((place) => place.parent_id));

  return rows.map((row) => {
    const college = links.get(row.college_id ?? "");
    const office = links.get(row.office_id ?? "");
    const parentId = office?.parent_id ?? "";
    const parent = links.get(parentId) ?? parents.get(parentId);
    return {
      id: row.id, fullName: row.full_name, positionTitle: row.position_title ?? undefined,
      officialEmail: row.official_email ?? undefined, officeHours: row.office_hours ?? undefined,
      collegeUnit: college?.name, collegeCode: college?.short_name ?? undefined, isDemo: false,
      office: office && (office.kind === "office" || office.kind === "room") ? {
        id: office.id, name: office.name, floor: office.floor ?? undefined, status: office.status,
        lng: office.lng ?? undefined, lat: office.lat ?? undefined,
        parent: parent?.kind === "building" ? {
          id: parent.id, name: parent.name, status: parent.status,
          lng: parent.lng ?? undefined, lat: parent.lat ?? undefined,
        } : undefined,
      } : undefined,
    };
  });
}

export function liveSearchFaculty(name: string): Promise<Faculty[]> {
  const term = encodeURIComponent(clean(name));
  const filter = term ? `&or=(full_name.ilike.*${term}*,position_title.ilike.*${term}*,official_email.ilike.*${term}*)` : "";
  return facultyQuery(filter, 100);
}

export async function liveGetFaculty(id: string): Promise<Faculty | null> {
  return (await facultyQuery(`&id=eq.${encodeURIComponent(id)}`, 1))[0] ?? null;
}

// ---- Processes (0004_processes.sql) ------------------------------------------------------
interface ProcessRow {
  id: string; name: string; summary: string | null; before_you_start: string | null;
  source: string | null;
  process_requirements: { position: number; kind: "document" | "note"; text: string }[];
  process_steps: { position: number; office_place_id: string | null; title: string; action: string }[];
}
const PROCESS_SELECT =
  "select=id,name,summary,before_you_start,source,process_requirements(position,kind,text),process_steps(position,office_place_id,title,action)";

const toProcess = (r: ProcessRow): ProcessGuide => ({
  id: r.id, name: r.name, summary: r.summary ?? undefined, beforeYouStart: r.before_you_start ?? undefined,
  source: r.source ?? undefined,
  requirements: [...(r.process_requirements ?? [])].sort((a, b) => a.position - b.position)
    .map((q) => ({ position: q.position, kind: q.kind, text: q.text })),
  steps: [...(r.process_steps ?? [])].sort((a, b) => a.position - b.position)
    .map((s) => ({ position: s.position, officePlaceId: s.office_place_id ?? undefined, title: s.title, action: s.action })),
  isDemo: false,
});

// Sample and template documents (0024_process_documents.sql). Fail soft: until that migration is applied, or if the
// request fails, the guide still loads without its documents.
interface ProcessDocumentRow {
  id: string; process_id: string; label: string; file_name: string; mime_type: string; size_bytes: number; storage_path: string;
}
const DOCUMENT_SELECT = "select=id,process_id,label,file_name,mime_type,size_bytes,storage_path&order=position.asc";

async function liveProcessDocuments(filter: string): Promise<Map<string, ProcessDocument[]>> {
  const byProcess = new Map<string, ProcessDocument[]>();
  try {
    const rows = await get<ProcessDocumentRow[]>(`process_documents?${DOCUMENT_SELECT}${filter}`);
    for (const row of rows) {
      const list = byProcess.get(row.process_id) ?? [];
      list.push({
        id: row.id, label: row.label, fileName: row.file_name, mimeType: row.mime_type, sizeBytes: row.size_bytes,
        storagePath: row.storage_path, url: processDocumentUrl(url!, row.storage_path, row.file_name),
      });
      byProcess.set(row.process_id, list);
    }
  } catch {
    // Documents are supplementary. The guide itself must still load.
  }
  return byProcess;
}

// Requirement-to-document links (0025_process_requirement_documents.sql). Read separately and fail soft, so the guide
// list still loads before that migration is applied. Without it, the requirement simply has no attached file.
async function liveRequirementLinks(filter: string): Promise<Map<string, Map<number, string>>> {
  const links = new Map<string, Map<number, string>>();
  try {
    const rows = await get<{ process_id: string; position: number; document_id: string }[]>(
      `process_requirements?select=process_id,position,document_id&document_id=not.is.null${filter}`,
    );
    for (const row of rows) {
      const byPosition = links.get(row.process_id) ?? new Map<number, string>();
      byPosition.set(row.position, row.document_id);
      links.set(row.process_id, byPosition);
    }
  } catch {
    // Attachments are supplementary. The guide itself must still load.
  }
  return links;
}

function attachLinks(guide: ProcessGuide, links: Map<number, string> | undefined) {
  if (!links) return;
  guide.requirements = guide.requirements.map((r) => (links.has(r.position) ? { ...r, documentId: links.get(r.position) } : r));
}

export async function liveProcesses(q: string): Promise<ProcessGuide[]> {
  const query = q.trim().toLowerCase();
  const guides: ProcessGuide[] = [];
  for (let offset = 0; ; offset += 500) {
    const rows = await get<ProcessRow[]>(`processes?${PROCESS_SELECT}&is_published=eq.true&status=eq.verified&order=name.asc,id.asc&limit=500&offset=${offset}`);
    for (const row of rows) {
      const guide = toProcess(row);
      const text = [guide.name, guide.summary, guide.beforeYouStart,
        ...guide.requirements.map(r => r.text), ...guide.steps.flatMap(step => [step.title, step.action])];
      if (!query || text.join(" ").toLowerCase().includes(query)) guides.push(guide);
    }
    if (rows.length < 500) break;
  }
  if (guides.length === 0) return guides;
  const documents = await liveProcessDocuments("&limit=1000");
  for (const guide of guides) guide.documents = documents.get(guide.id) ?? [];
  const links = await liveRequirementLinks("&limit=5000");
  for (const guide of guides) attachLinks(guide, links.get(guide.id));
  return guides;
}

export async function liveProcess(id: string): Promise<ProcessGuide | null> {
  const rows = await get<ProcessRow[]>(`processes?${PROCESS_SELECT}&is_published=eq.true&status=eq.verified&id=eq.${encodeURIComponent(id)}`);
  if (!rows[0]) return null;
  const guide = toProcess(rows[0]);
  guide.documents = (await liveProcessDocuments(`&process_id=eq.${encodeURIComponent(id)}`)).get(id) ?? [];
  attachLinks(guide, (await liveRequirementLinks(`&process_id=eq.${encodeURIComponent(id)}`)).get(id));
  return guide;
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
