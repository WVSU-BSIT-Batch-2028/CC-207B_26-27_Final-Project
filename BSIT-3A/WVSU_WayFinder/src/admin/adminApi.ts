import type { AdminOfficial, AdminOfficialInput } from "./types";
import type { AuditEntry, AuditFilter } from "./types";
import { ADMIN_PLACE_KINDS } from "./types";
import type { AdminFaculty, AdminFacultyInput, AdminPlace, AdminPlaceInput, AdminProcess, AdminSession, AdminUser } from "./types";
import type { ProcessDocument } from "../lib/types";
import { PROCESS_DOCUMENT_BUCKET, PROCESS_DOCUMENT_MAX_BYTES, processDocumentUrl, resolveProcessDocument } from "../lib/processDocuments";
import { appMode } from "../config/runtimeMode";

const supabaseUrl = appMode === "live" ? import.meta.env.VITE_SUPABASE_URL?.replace(/\/$/, "") : undefined;
const anonKey = appMode === "live" ? import.meta.env.VITE_SUPABASE_ANON_KEY : undefined;
export const ADMIN_SESSION_STORAGE_KEY = "wvsu-wayfinder-admin-session-v1";
const SESSION_KEY = ADMIN_SESSION_STORAGE_KEY;
const PAGE_SIZE = 500;
const ADMIN_PLACES = "wayfinder_admin_places";
const SAVE_ADMIN_PLACE = "rpc/save_wayfinder_place";
const DELETE_ADMIN_PLACE = "rpc/delete_wayfinder_place";

function isMissingRpcError(error: unknown): boolean {
  return error instanceof Error && /Could not find the function|PGRST202|schema cache/i.test(error.message);
}

export const isAdminSupabaseConfigured = Boolean(supabaseUrl && anonKey);

export class AdminAccessError extends Error {}

interface PlaceRow {
  id: string;
  kind: AdminPlace["kind"];
  name: string;
  short_name: string | null;
  room_code: string | null;
  floor: number | null;
  parent_id: string | null;
  lng: number | null;
  lat: number | null;
  status: AdminPlace["status"];
  source: string | null;
  description: string | null;
  photo_url: string | null;
  updated_at: string;
  verified_at: string | null;
}

function requireConfig() {
  if (!supabaseUrl || !anonKey) {
    throw new Error("Supabase is not configured. Check VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY in your .env file, then restart Vite.");
  }
}

async function responseError(response: Response, guardedPlace = false): Promise<Error> {
  let message = `Supabase request failed (${response.status}).`;
  let code: string | undefined;
  try {
    const body = await response.json() as { code?: string; message?: string; error_description?: string; details?: string; hint?: string };
    code = body.code;
    message = body.message ?? body.error_description ?? body.details ?? message;
    if (body.hint) message += ` ${body.hint}`;
  } catch {
    // Keep the HTTP status message when the response is not JSON.
  }
  if (guardedPlace && (response.status === 404 || code === "PGRST202" || code === "PGRST205")) {
    return new Error("Place management is unavailable. Ask the database administrator to install the Stage C.1 place interface and refresh the API schema cache.");
  }
  if (guardedPlace && code === "55P03") {
    return new Error("The place directory is busy. Try saving again.");
  }
  return (response.status === 401 || response.status === 403) ? new AdminAccessError(message) : new Error(message);
}

async function proxyRequest<T>(path:string,init:RequestInit={}):Promise<T>{
 requireConfig();const headers=new Headers(init.headers);headers.set("X-Wayfinder-Admin","1");if(init.body && !(init.body instanceof File))headers.set("Content-Type","application/json");
 const response=await fetch(`/api/admin/${path}`,{...init,credentials:"same-origin",headers});
 if(!response.ok)throw await responseError(response,path.startsWith(`rest/${ADMIN_PLACES}?`) || path===`rest/${SAVE_ADMIN_PLACE}`);const text=await response.text();return (text?JSON.parse(text):undefined) as T;
}
/** Discard credentials left behind by versions that used browser storage. */
export function storeAdminSession(_session:AdminSession|null){try{window.localStorage.removeItem(SESSION_KEY);}catch{/* Storage may be disabled. */}}
export function readStoredAdminSession():null {storeAdminSession(null);return null;}
export async function authorizeWayfinderAdmin(_session:AdminSession):Promise<AdminSession>{return proxyRequest("session");}
export async function signInWayfinderAdmin(email:string,password:string):Promise<AdminSession>{storeAdminSession(null);return proxyRequest("login",{method:"POST",body:JSON.stringify({email,password})});}
export async function restoreWayfinderAdminSession():Promise<AdminSession|null>{storeAdminSession(null);if(appMode==="demo")return null;try{return await proxyRequest("session");}catch(error){if(error instanceof AdminAccessError)return null;throw error;}}
export async function signOutWayfinderAdmin(_session:AdminSession|null){storeAdminSession(null);await proxyRequest("logout",{method:"POST"});}
async function adminRequest<T>(_session:AdminSession,path:string,init:RequestInit={}):Promise<T>{return proxyRequest(`rest/${path}`,init);}

function toAdminPlace(row: PlaceRow): AdminPlace {
  const date = row.updated_at ?? row.verified_at;
  return {
    id: row.id,
    kind: row.kind,
    name: row.name,
    shortName: row.short_name ?? undefined,
    roomCode: row.room_code ?? undefined,
    floor: row.floor ?? undefined,
    parentId: row.parent_id ?? undefined,
    lng: row.lng ?? undefined,
    lat: row.lat ?? undefined,
    status: row.status,
    source: row.source ?? undefined,
    description: row.description ?? undefined,
    photoUrl: row.photo_url ?? undefined,
    updatedAt: date ? new Date(date).toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" }) : "—",
    updatedAtToken: row.updated_at,
  };
}

export async function fetchAdminPlaces(session: AdminSession): Promise<AdminPlace[]> {
  const all: PlaceRow[] = [];
  for (let offset = 0; ; offset += PAGE_SIZE) {
    const page = await adminRequest<PlaceRow[]>(
      session,
      `${ADMIN_PLACES}?select=id,kind,name,short_name,room_code,floor,parent_id,lng,lat,status,source,description,photo_url,updated_at,verified_at&kind=in.(${ADMIN_PLACE_KINDS.join(",")})&order=name.asc,id.asc&limit=${PAGE_SIZE}&offset=${offset}`,
    );
    all.push(...page);
    if (page.length < PAGE_SIZE) break;
  }
  return all.filter(row => (ADMIN_PLACE_KINDS as readonly string[]).includes(row.kind)).map(toAdminPlace);
}

export async function saveAdminPlace(
  session: AdminSession,
  place: AdminPlaceInput,
  expectedUpdatedAt: string | null,
): Promise<void> {
  if (!(ADMIN_PLACE_KINDS as readonly string[]).includes(place.kind)) throw new Error("This location type is not supported in the admin directory.");
  const savedId = await adminRequest<string>(session, SAVE_ADMIN_PLACE, {
    method: "POST",
    body: JSON.stringify({
      p_id: place.id,
      p_expected_updated_at: expectedUpdatedAt,
      p_values: {
        kind: place.kind,
        name: place.name,
        short_name: place.shortName,
        room_code: place.roomCode,
        floor: place.floor,
        parent_id: place.parentId,
        lng: place.lng,
        lat: place.lat,
        status: place.status,
        source: place.source,
        description: place.description,
        photo_url: place.photoUrl,
      },
    }),
  });
  if (savedId !== place.id) {
    throw new Error("The place save could not be confirmed. Refresh the directory before retrying.");
  }
}

/** Permanently deletes an unreferenced place record through the guarded SQL RPC. */
export async function deleteAdminPlace(session: AdminSession, placeId: string): Promise<void> {
  if (!placeId) throw new Error("The place ID is missing.");
  let deletedId: string;
  try {
    deletedId = await adminRequest<string>(session, DELETE_ADMIN_PLACE, {
      method: "POST",
      body: JSON.stringify({ p_id: placeId }),
    });
  } catch (error) {
    if (isMissingRpcError(error)) {
      throw new Error("Location deletion needs migration 0023 applied. Ask the database administrator to run supabase/migrations/0023_wayfinder_admin_crud_and_hardening.sql and refresh the API schema cache.");
    }
    throw error;
  }
  if (deletedId !== placeId) {
    throw new Error("The location deletion could not be confirmed. Refresh the directory before retrying.");
  }
}


// ---- Faculty directory ------------------------------------------------------------------
interface FacultyRow {
  id: string;
  full_name: string;
  position_title: string | null;
  college_id: string | null;
  office_id: string | null;
  official_email: string | null;
  office_hours: string | null;
  status: AdminFaculty["status"];
  source: string | null;
  verified_by: string | null;
  verified_at: string | null;
  college_name: string | null;
  college_short_name: string | null;
  office_name: string | null;
  office_floor: number | null;
  office_building_name: string | null;
}

const FACULTY_SELECT =
  "id,full_name,position_title,college_id,office_id,official_email,office_hours,status,source,verified_by,verified_at," +
  "college_name,college_short_name,office_name,office_floor,office_building_name";

function toAdminFaculty(row: FacultyRow): AdminFaculty {
  return {
    id: row.id,
    fullName: row.full_name,
    positionTitle: row.position_title ?? undefined,
    collegeId: row.college_id ?? undefined,
    collegeName: row.college_name ?? undefined,
    collegeShortName: row.college_short_name ?? undefined,
    officeId: row.office_id ?? undefined,
    officeName: row.office_name ?? undefined,
    officeFloor: row.office_floor ?? undefined,
    officeBuildingName: row.office_building_name ?? undefined,
    officialEmail: row.official_email ?? undefined,
    officeHours: row.office_hours ?? undefined,
    status: row.status,
    source: row.source ?? undefined,
    verifiedBy: row.verified_by ?? undefined,
    verifiedAt: row.verified_at ?? undefined,
  };
}

export async function fetchAdminFaculty(session: AdminSession): Promise<AdminFaculty[]> {
  const all: FacultyRow[] = [];
  for (let offset = 0; ; offset += PAGE_SIZE) {
    const page = await adminRequest<FacultyRow[]>(
      session,
      `wayfinder_admin_faculty?select=${FACULTY_SELECT}&order=full_name.asc,id.asc&limit=${PAGE_SIZE}&offset=${offset}`,
    );
    all.push(...page);
    if (page.length < PAGE_SIZE) break;
  }
  return all.map(toAdminFaculty);
}

export async function saveAdminFaculty(
  session: AdminSession,
  faculty: AdminFacultyInput,
  isEditing: boolean,
): Promise<void> {
  if (!faculty.fullName.trim()) throw new Error("Enter the faculty member's full name.");
  if (!isEditing && faculty.status === "verified" && !faculty.source?.trim()) {
    throw new Error("Add an information source before verifying this faculty record.");
  }
  if (isEditing && !faculty.id) throw new Error("The faculty record ID is missing.");

  const savedId = await adminRequest<string>(session, "rpc/save_wayfinder_faculty", {
    method: "POST",
    body: JSON.stringify({
      p_id: isEditing ? faculty.id : null,
      p_full_name: faculty.fullName,
      p_position_title: faculty.positionTitle ?? null,
      p_college_id: faculty.collegeId ?? null,
      p_office_id: faculty.officeId ?? null,
      p_official_email: faculty.officialEmail ?? null,
      p_office_hours: faculty.officeHours ?? null,
      p_status: faculty.status,
      p_source: faculty.source ?? null,
    }),
  });
  if (typeof savedId !== "string" || !savedId || (isEditing && savedId !== faculty.id)) {
    throw new Error("The faculty save could not be confirmed. Refresh the directory before retrying.");
  }
}

export async function deleteAdminFaculty(session: AdminSession, facultyId: string): Promise<void> {
  if (!facultyId) throw new Error("The faculty record ID is missing.");
  let deletedId: string;
  try {
    deletedId = await adminRequest<string>(session, "rpc/delete_wayfinder_faculty", {
      method: "POST",
      body: JSON.stringify({ p_id: facultyId }),
    });
  } catch (error) {
    if (isMissingRpcError(error)) {
      throw new Error("Faculty deletion needs migration 0019 applied. Ask the database administrator to run supabase/migrations/0019_wayfinder_faculty_delete.sql and refresh the API schema cache.");
    }
    throw error;
  }
  if (deletedId !== facultyId) {
    throw new Error("The faculty deletion could not be confirmed. Refresh the directory before retrying.");
  }
}

interface AdminProcessRow {
  revision?: number; archived?: boolean; updated_by?: string; updated_at?: string; verified_by?: string; verified_at?: string; published_once?: boolean;
  id: string;
  name: string;
  summary: string | null;
  before_you_start: string | null;
  source: string | null;
  status: AdminProcess["status"];
  is_published: boolean;
  requirements: (Omit<AdminProcess["requirements"][number], "documentId"> & { document_id?: string | null })[];
  steps: (Omit<AdminProcess["steps"][number], "officePlaceId"> & { office_place_id: string | null })[];
}

export async function fetchAdminProcesses(session: AdminSession): Promise<AdminProcess[]> {
  const processes: AdminProcess[] = [];
  let after: string | null = null;
  for (;;) {
    let rows: AdminProcessRow[];
    try {
      rows = await adminRequest<AdminProcessRow[]>(session, "rpc/wayfinder_admin_list_processes", {
        method: "POST",
        body: JSON.stringify({ p_limit: PAGE_SIZE, p_after_id: after }),
      });
    } catch (error) {
      if (isMissingRpcError(error)) {
        throw new Error("The Processes page needs migration 0020 applied. Ask the database administrator to apply 0020_wayfinder_admin_processes.sql.");
      }
      throw error;
    }

    for (const row of rows) {
      processes.push({
        id: row.id,
        name: row.name,
        summary: row.summary ?? undefined,
        beforeYouStart: row.before_you_start ?? undefined,
        source: row.source ?? undefined,
        status: row.status,
        isPublished: row.is_published,
        revision: row.revision, archived: row.archived, updatedBy: row.updated_by, updatedAt: row.updated_at, verifiedBy: row.verified_by, verifiedAt: row.verified_at, publishedOnce: row.published_once,
        requirements: row.requirements.map(({ document_id, ...requirement }) => ({ ...requirement, documentId: document_id ?? undefined })),
        steps: row.steps.map(({ office_place_id, ...step }) => ({ ...step, officePlaceId: office_place_id ?? undefined })),
      });
    }
    if (rows.length < PAGE_SIZE) {
      const documents = await fetchAdminDocumentsByProcess(session);
      return processes
        .sort((a, b) => a.name.localeCompare(b.name))
        .map((guide) => ({ ...guide, documents: documents.get(guide.id) ?? [] }));
    }
    after = rows[rows.length - 1].id;
  }
}

interface UserRow {
  id: string;
  email: string;
  created_at: string | null;
  last_sign_in_at: string | null;
  email_confirmed_at: string | null;
  provider: string;
  is_admin: boolean;
  is_active: boolean;
}

function toAdminUser(row: UserRow): AdminUser {
  return {
    id: row.id,
    email: row.email ?? "",
    createdAt: row.created_at,
    lastSignInAt: row.last_sign_in_at,
    emailConfirmedAt: row.email_confirmed_at,
    provider: row.provider,
    isAdmin: row.is_admin,
    isActive: row.is_active,
  };
}

/** Read-only account list. Pages by ID through the guarded database function. */
export async function fetchAdminUsers(session: AdminSession): Promise<AdminUser[]> {
  const all: UserRow[] = [];
  let after: string | null = null;
  for (;;) {
    let page: UserRow[];
    try {
      page = await adminRequest<UserRow[]>(session, "rpc/wayfinder_admin_list_users", {
        method: "POST",
        body: JSON.stringify({ p_search: null, p_limit: PAGE_SIZE, p_after_id: after }),
      });
    } catch (error) {
      if (isMissingRpcError(error)) {
        throw new Error("The user list needs migration 0015 applied. Ask the database administrator to run supabase/migrations/0015_wayfinder_admin_users.sql and refresh the API schema cache.");
      }
      throw error;
    }
    all.push(...page);
    if (page.length < PAGE_SIZE) break;
    after = page[page.length - 1].id;
  }
  return all.map(toAdminUser);
}

export async function deleteAdminUser(session: AdminSession, userId: string): Promise<void> {
  if (userId === session.user.id) {
    throw new Error("You cannot delete the administrator account you are currently signed in with.");
  }
  try {
    await adminRequest<string>(session, "rpc/wayfinder_admin_delete_user", {
      method: "POST",
      body: JSON.stringify({ p_user_id: userId }),
    });
  } catch (error) {
    if (isMissingRpcError(error)) {
      throw new Error("Account deletion needs migration 0018 applied. Ask the database administrator to run supabase/migrations/0018_wayfinder_admin_delete_user.sql and refresh the API schema cache.");
    }
    throw error;
  }
}

/** Grants or revokes active administrator membership for a registered account. */
export async function setAdminUserRole(session: AdminSession, userId: string, isAdmin: boolean): Promise<boolean> {
  if (!isAdmin && userId === session.user.id) {
    throw new Error("You cannot remove administrator access from the account you are currently signed in with.");
  }
  try {
    return await adminRequest<boolean>(session, "rpc/wayfinder_admin_set_user_role", {
      method: "POST",
      body: JSON.stringify({ p_user_id: userId, p_is_admin: isAdmin }),
    });
  } catch (error) {
    if (isMissingRpcError(error)) {
      throw new Error("Role management needs migration 0023 applied. Ask the database administrator to run supabase/migrations/0023_wayfinder_admin_crud_and_hardening.sql and refresh the API schema cache.");
    }
    throw error;
  }
}

const BUILDING_PHOTOS = "building-photos";
export const BUILDING_PHOTO_TYPES = ["image/png", "image/jpeg", "image/webp"];
export const BUILDING_PHOTO_MAX_BYTES = 4 * 1024 * 1024;

/**
 * Uploads a building photo to the public bucket and returns its public URL.
 * Each upload gets a new random name inside the place's folder, so originals are never reused or overwritten.
 */
export async function uploadBuildingPhoto(_session: AdminSession, placeId: string, file: File): Promise<string> {
  requireConfig();
  if (!BUILDING_PHOTO_TYPES.includes(file.type)) throw new Error("Choose a PNG, JPG or WEBP image.");
  if (file.size > BUILDING_PHOTO_MAX_BYTES) throw new Error("Choose an image smaller than 4 MB.");
  const extension = file.type === "image/png" ? "png" : file.type === "image/webp" ? "webp" : "jpg";
  const path = `${encodeURIComponent(placeId)}/${crypto.randomUUID()}.${extension}`;
  await proxyRequest(`storage/${BUILDING_PHOTOS}/${path}`, {method:"POST",headers:{"Content-Type":file.type},body:file});
  return `${supabaseUrl}/storage/v1/object/public/${BUILDING_PHOTOS}/${path}`;
}

/** Deletes an uploaded building photo previously created via uploadBuildingPhoto, ignoring missing files. */
export async function deleteBuildingPhoto(_session: AdminSession, publicUrl: string): Promise<void> {
  if (!supabaseUrl || !anonKey) return;
  const prefix = `${supabaseUrl}/storage/v1/object/public/${BUILDING_PHOTOS}/`;
  if (!publicUrl.startsWith(prefix)) return;
  const path = publicUrl.slice(prefix.length);
  if (!path) return;
  await proxyRequest(`storage/object/${BUILDING_PHOTOS}/${path}`, { method: "DELETE" }).catch(() => undefined);
}

/** Documents are stored separately from the guide and are never part of a save. */
function withoutDocuments(guide: AdminProcess): Omit<AdminProcess, "documents"> {
  const { documents: _documents, ...values } = guide;
  return values;
}

export async function saveAdminProcess(session: AdminSession, guide: AdminProcess, mode: "draft" | "publish" | "archive") {
 try {
  await adminRequest(session, "rpc/wayfinder_admin_save_process", { method:"POST", body:JSON.stringify({p_id:guide.id,p_revision:guide.revision ?? null,p_mode:mode,p_values:withoutDocuments(guide)}) });
 } catch (error) {
  if (isMissingRpcError(error)) throw new Error("Process editing requires database migration 0021_wayfinder_process_editor.sql.");
  throw error;
 }
}

/** Permanently deletes an unpublished draft process guide, then removes the files its documents were stored as. */
export async function deleteAdminProcess(session: AdminSession, processId: string, documentPaths: string[] = []): Promise<void> {
  if (!processId) throw new Error("The process guide ID is missing.");
  try {
    const deletedId = await adminRequest<string>(session, "rpc/wayfinder_admin_delete_process", {
      method: "POST",
      body: JSON.stringify({ p_id: processId }),
    });
    if (deletedId !== processId) {
      throw new Error("The draft deletion could not be confirmed. Refresh and try again.");
    }
  } catch (error) {
    if (isMissingRpcError(error)) {
      throw new Error("Draft deletion requires migration 0023_wayfinder_admin_crud_and_hardening.sql.");
    }
    throw error;
  }
  await removeProcessObjects(session, documentPaths);
}

// ---- Sample and template documents (0024_process_documents.sql) ----------------------------

interface AdminProcessDocumentRow {
  id: string; process_id: string; label: string; file_name: string; mime_type: string; size_bytes: number; storage_path: string;
}

/**
 * Loads the attached documents of every guide, keyed by guide ID. Documents are supplementary: if migration 0024 is
 * missing or the request fails, the guides still load without them, and the upload reports the missing migration.
 */
async function fetchAdminDocumentsByProcess(session: AdminSession): Promise<Map<string, ProcessDocument[]>> {
  const byProcess = new Map<string, ProcessDocument[]>();
  try {
    const rows = await adminRequest<AdminProcessDocumentRow[]>(
      session,
      "process_documents?select=id,process_id,label,file_name,mime_type,size_bytes,storage_path&order=position.asc&limit=5000",
    );
    for (const row of rows) {
      const list = byProcess.get(row.process_id) ?? [];
      list.push({
        id: row.id, label: row.label, fileName: row.file_name, mimeType: row.mime_type, sizeBytes: row.size_bytes,
        storagePath: row.storage_path, url: processDocumentUrl(supabaseUrl!, row.storage_path, row.file_name),
      });
      byProcess.set(row.process_id, list);
    }
  } catch {
    // Leave the guides without documents.
  }
  return byProcess;
}

/** Best-effort removal of stored files. A missing file is not an error. */
async function removeProcessObjects(_session: AdminSession, paths: string[]): Promise<void> {
  if (!supabaseUrl || !anonKey) return;
  await Promise.all(paths.map((path) => proxyRequest(`storage/object/${PROCESS_DOCUMENT_BUCKET}/${path}`, {
    method: "DELETE",
  }).catch(() => undefined)));
}

/**
 * Uploads a sample or template file for a saved guide and records it. The file is stored under the guide's folder with
 * a random name, so the original is never overwritten. If recording fails, the file is removed again.
 */
export async function uploadProcessDocument(session: AdminSession, processId: string, file: File, label = ""): Promise<ProcessDocument> {
  requireConfig();
  if (!/^[a-zA-Z0-9_-]+$/.test(processId)) throw new Error("This guide has an invalid ID. Refresh the list and try again.");
  const resolved = resolveProcessDocument(file);
  if (!resolved) throw new Error("Choose a PDF, Word, Excel, PowerPoint or image file.");
  if (file.size <= 0) throw new Error("The selected file is empty.");
  if (file.size > PROCESS_DOCUMENT_MAX_BYTES) throw new Error("Choose a document smaller than 10 MB.");

  const storagePath = `${processId}/${crypto.randomUUID()}.${resolved.extension}`;
  await proxyRequest(`storage/object/${PROCESS_DOCUMENT_BUCKET}/${storagePath}`, {
    method: "POST",
    headers: new Headers({ "Content-Type": resolved.mime }),
    body: file,
  });

  const fileName = file.name.trim();
  const cleanLabel = label.trim() || fileName;
  try {
    const id = await adminRequest<string>(session, "rpc/wayfinder_admin_add_process_document", {
      method: "POST",
      body: JSON.stringify({
        p_process_id: processId, p_storage_path: storagePath, p_file_name: fileName,
        p_mime_type: resolved.mime, p_size_bytes: file.size, p_label: cleanLabel,
      }),
    });
    return {
      id, label: cleanLabel, fileName, mimeType: resolved.mime, sizeBytes: file.size,
      storagePath, url: processDocumentUrl(supabaseUrl!, storagePath, fileName),
    };
  } catch (error) {
    await removeProcessObjects(session, [storagePath]);
    if (isMissingRpcError(error)) {
      throw new Error("Sample documents need migration 0024_process_documents.sql. Ask the database administrator to apply it.");
    }
    throw error;
  }
}

/** Removes an attached document: the record first, then its stored file. */
export async function deleteProcessDocument(session: AdminSession, document: ProcessDocument): Promise<void> {
  try {
    const removedPath = await adminRequest<string>(session, "rpc/wayfinder_admin_delete_process_document", {
      method: "POST",
      body: JSON.stringify({ p_id: document.id }),
    });
    await removeProcessObjects(session, [removedPath || document.storagePath]);
  } catch (error) {
    if (isMissingRpcError(error)) {
      throw new Error("Removing documents needs migration 0024_process_documents.sql.");
    }
    throw error;
  }
}

export async function fetchAdminAudit(session: AdminSession, filter: AuditFilter): Promise<AuditEntry[]> {
 try { return await adminRequest<AuditEntry[]>(session,"rpc/wayfinder_admin_audit",{method:"POST",body:JSON.stringify({p_before:filter.before ?? null,p_query:filter.query ?? "",p_entity:filter.entity ?? "",p_action:filter.action ?? ""})}); }
 catch(error) {
  if (isMissingRpcError(error)) throw new Error("Audit history requires database migration 0022_wayfinder_audit_log.sql. History starts when that migration is applied.");
  throw error;
 }
}

export async function setAdminRole(session: AdminSession, id:string, active:boolean) {
 await adminRequest(session,"rpc/wayfinder_admin_set_role",{method:"POST",body:JSON.stringify({p_user_id:id,p_active:active})});
}
export async function fetchMapRecords(session:AdminSession,table:string):Promise<Record<string,any>[]> {
 const all:Record<string,any>[]=[]; let after:string|null=null;
 for (;;) { const rows:Record<string,any>[]=await adminRequest<Record<string,any>[]>(session,"rpc/wayfinder_admin_map_list",{method:"POST",body:JSON.stringify({p_table:table,p_after:after})}); all.push(...rows); if(rows.length<500)return all; const row:Record<string,any>=rows.at(-1)!;after=String(row.id ?? row.feature_id ?? row.prefix); }
}
export async function saveMapRecord(session:AdminSession,table:string,key:string,before:Record<string,any>|null,values:Record<string,any>,remove=false) {
 await adminRequest(session,"rpc/wayfinder_admin_map_save",{method:"POST",body:JSON.stringify({p_table:table,p_key:key,p_before:before,p_values:values,p_delete:remove})});
}

// ---- University officials (public.people) ---------------------------------
export async function fetchAdminOfficials(session: AdminSession): Promise<AdminOfficial[]> {
  const all: AdminOfficial[] = [];
  let after: string | null = null;
  for (;;) {
    const page: AdminOfficial[] = await adminRequest<AdminOfficial[]>(session, "rpc/wayfinder_admin_list_people", {
      method: "POST",
      body: JSON.stringify({ p_limit: PAGE_SIZE, p_after_id: after }),
    });
    all.push(...page);
    if (page.length < PAGE_SIZE) break;
    after = page[page.length - 1].id;
  }
  return all;
}

export async function saveAdminOfficial(session: AdminSession, official: AdminOfficialInput): Promise<string> {
  const { id, ...values } = official;
  if (!values.name.trim() || !values.role.trim() || !values.unit.trim()) {
    throw new Error("Name, role and unit are required.");
  }
  const savedId = await adminRequest<string>(session, "rpc/save_wayfinder_person", {
    method: "POST",
    body: JSON.stringify({ p_id: id ?? null, p_values: values }),
  });
  if (typeof savedId !== "string" || !savedId || (id && savedId !== id)) {
    throw new Error("The official save could not be confirmed. Refresh before retrying.");
  }
  return savedId;
}

export async function deleteAdminOfficial(session: AdminSession, id: string): Promise<void> {
  if (!id) throw new Error("The official record ID is missing.");
  const deletedId = await adminRequest<string>(session, "rpc/delete_wayfinder_person", {
    method: "POST",
    body: JSON.stringify({ p_id: id }),
  });
  if (deletedId !== id) throw new Error("The deletion could not be confirmed. Refresh before retrying.");
}