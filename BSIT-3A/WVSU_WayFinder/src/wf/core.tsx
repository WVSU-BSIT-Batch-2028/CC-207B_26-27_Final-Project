/* WayFinder UI core: data wiring, formatting helpers, icons and the app state store.
   Ported from the clickable prototype (~/Downloads/WayFinder-Prototype/site/app.js), which the
   WayFinder-SVGs design exports were made from. Class names match src/wf/app.css. */
import { createContext, useCallback, useContext, useEffect, useLayoutEffect, useMemo, useRef, useState, type ReactNode } from "react";
import { accountProfile, loadTimetable, mergeTimetables, importClasses, updateClass, updateProfessor, updateMeetingTime, deleteMeetings } from "./live/account";
import { WF } from "./data/data";
import { CAMPUS } from "./data/campus";
import { WF_BUILDINGS } from "./data/buildings";
import { WF_FLOORS } from "./data/floors";
import { catalog, mergeMapCatalog, normalize, resolveRoom } from "./data/mapCatalog";
import { studentStorageKey, type AppMode } from "../config/mode";
import { appMode } from "../config/runtimeMode";
import { servicesFor, type WayFinderServices } from "./services";
import { saveAccountMetadata, useStudentAuth } from "./live/studentAuth";
import { sanitizeHttpsUrl } from "../lib/url";

export const W = WF;
export { CAMPUS };

export function processForMode(id: string, demo: boolean) {
  const process = W.processes[id];
  if (!process) return undefined;
  // Mirrors Flutter's processFor: the Activity Design guide stays visible in Live (it is featured on the Processes tab).
  return !demo && process.sample && id !== "activity" ? undefined : process;
}

/* ---------- data wiring (same merge as the prototype) ---------- */
for (const b of WF_BUILDINGS as any[]) {
  const pl = W.places[b.id] || (W.places[b.id] = { name: b.name, shape: b.shape, kind: "Building", floors: [], about: null, entrance: "none", rooms: {} });
  pl.photo = b.photo; pl.blueprints = b.blueprints; if (b.note) pl.note = b.note; if (!pl.name) pl.name = b.name;
}
mergeMapCatalog(W.places, WF_FLOORS);
for (const shape of CAMPUS.shapes) {
  if (shape.line || Object.values(W.places).some((place: any) => place.shape === shape.name)) continue;
  const id = "outline-" + normalize(shape.name);
  W.places[id] = { name: shape.name === "Parking Lot" ? "Parking Lot 1" : shape.name, shape: shape.name,
    aka: shape.name === "Parking Lot" ? ["Parking Lot"] : [], kind: "Campus place", floors: [], entrance: "none", rooms: {} };
}
W.places["rotc-alumni"].aka = ["Alumni Office"];
for (const gate of ["Main", "Second", "Back"]) {
  for (const direction of ["Entrance", "Exit"]) {
    const place = W.places["outline-" + normalize(`${direction} ${gate} Gate`)];
    place.aka = [`${gate} Gate ${direction.toLowerCase()}`];
  }
}
W.places["outline-entrancemaingate"].dbId = "landmark-entrance-main-gate";
W.places["outline-entrancemaingate"].aka.push("Main Gate");
W.places["outline-entrancemaingate"].photo = { src: "assets/buildings/main-gate.jpg", w: 696, h: 391, credit: null, focus: null };
if (W.places["outline-footballfield"]) {
  W.places["outline-footballfield"].photo = { src: "assets/buildings/football-field.jpg", w: 250, h: 141, credit: null, focus: null };
}
for (const [id, name] of [["research-and-development-center", "Research and Development Center"], ["college-of-law-old", "WVSU COL (Old Building)"]]) {
  W.places[id] = { name, kind: "Campus place", floors: [], entrance: "none", rooms: {}, note: "Location pending confirmation against the outline inventory." };
}
W.places["com-annex1"].aka.push("College of Medicine (Annex 1)");
W.places["com-annex3"].aka.push("College of Medicine (Annex 3)");
for (const [oid, key] of Object.entries(W.officeRooms || {})) {
  const o = W.offices[oid], r = o && resolveRoom(W.places[o.place], key as string);
  if (r) { o.room = r.id; o.floor = r.floor; }
}

/* ---------- types ---------- */
export type Meeting = [day: number, start: string, end: string, room: string, professor?: string | null, id?: string, roomPlaceId?: string];
export interface Subject { code: string; title: string; row?: number; m: Meeting[] }
export interface Note { id: string; kind: "class" | "info"; at: string; title: string; body: string; map?: string; cls?: string; room?: string; code?: string; time?: string; read: boolean }
export interface Profile { role: string; first: string; mi: string; last: string; id: string; college: string; program: string; year: string; section: string; campus: string; dept: string; office: string; position: string; consent?: boolean }
export interface Start { kind: "named" | "gps" | "pin"; id?: string; label: string; shape?: string; pt?: number[] }
export interface State {
  notificationsEnabled?: boolean; signed: boolean; firstTime: boolean; saved: Subject[] | null; draft: Subject[] | null; draftWarnings?: string[];
  lastEdit: { key: string; prev: Meeting; label: string } | null; openSubj: number[];
  start: Start | null; view: "today" | "week"; weekDay: number;
  ask: string[]; profile: Profile | null;
  notes: Note[]; notified: boolean; moved: { code: string; mi: number; from: string; to: string } | null;
  now: number; introPlayed: boolean; procDone: Record<string, number[]>; orgOpen: boolean; toast: string | null; from: string | null;
}
export const copySchedule = (): Subject[] => W.schedule.map((s: Subject) => ({ ...s, m: s.m.map((m) => m.slice() as Meeting) }));
const fresh = (mode: AppMode): State => ({
  signed: false, firstTime: false, saved: null, draft: null, lastEdit: null, openSubj: [], start: null,
  view: "today", weekDay: mode === "demo" ? W.today.day : new Date().getDay() || 7, ask: [], profile: null, notes: [], notified: false, moved: null,
  now: mode === "demo" ? W.today.minutes : 0, introPlayed: false, procDone: {}, orgOpen: false, toast: null, from: null,
});

/* ---------- formatting ---------- */
export const day = (d: number) => W.days[d] as string;
export const DAY3 = (d: number) => day(d).slice(0, 3);
export const range = (a: string, b: string) => { const [x, am] = a.split(" "), [y, bm] = b.split(" "); return am === bm ? `${x}–${y} ${bm}` : `${a}–${b}`; };
export const mins = (t: string) => { const [hm, ap] = t.split(" "); let [h, m] = hm.split(":").map(Number); if (ap === "PM" && h !== 12) h += 12; if (ap === "AM" && h === 12) h = 0; return h * 60 + (m || 0); };
export function campusScheduleClock(date = new Date()) {
  // Shift the instant into Philippine time and read UTC fields to avoid the device time zone.
  const manila = new Date(date.getTime() + 8 * 60 * 60 * 1000);
  return { today: manila.getUTCDay() || 7, now: manila.getUTCHours() * 60 + manila.getUTCMinutes() };
}
export const fmtMin = (m: number) => { let h = Math.floor(m / 60); const mm = m % 60, ap = h >= 12 ? "PM" : "AM"; h = h % 12 || 12; return `${h}${mm ? ":" + String(mm).padStart(2, "0") : ""} ${ap}`; };
export const fmtShort = (m: number) => { let h = Math.floor(m / 60); const mm = m % 60; h = h % 12 || 12; return mm ? `${h}:${String(mm).padStart(2, "0")}` : `${h}`; };
export const buildingOf = (room: string) => {
  const code = normalize(room).toUpperCase();
  const id = catalog.rooms.find((r) => r.room_code === code)?.building_id
    ?? catalog.prefixes.find((r) => r.prefix === /^[A-Z]+/.exec(code)?.[0])?.building_id;
  return catalog.buildings.find((b) => b.id === id)?.app ?? null;
};
export const enc = encodeURIComponent;
/** Wide browser windows get the web layout (sidebar, side panels, centred columns); phones keep the app layout. */
export const WIDE_QUERY = "(min-width: 960px)";
const mm = (q: string) => (typeof window !== "undefined" && typeof window.matchMedia === "function" ? window.matchMedia(q) : null);
export function useWide() {
  const [w, setW] = useState(() => !!mm(WIDE_QUERY)?.matches);
  useEffect(() => { const m = mm(WIDE_QUERY); if (!m) return; const f = () => setW(m.matches); f(); m.addEventListener("change", f); return () => m.removeEventListener("change", f); }, []);
  return w;
}
/** Prototype asset paths ("assets/…") are served from /wf/. */
export const asset = (src: string) => `${(import.meta.env.BASE_URL || "/").replace(/\/$/, "")}/wf/${String(src).replace(/^assets\//, "")}`;

export interface ResolvedBuildingPhoto {
  src: string;
  fallbackSrc?: string;
  w?: number;
  h?: number;
  focus?: string | null;
  credit?: { text: string; url?: string } | null;
}

const buildingPhotoCache = new WeakMap<() => Promise<Record<string, string>>, Promise<Record<string, string>>>();

export function useLiveBuildingPhotos(): Record<string, string> {
  const { demo, services } = useWF();
  const fetcher = !demo ? services.buildingPhotos : undefined;
  const [photos, setPhotos] = useState<Record<string, string>>({});
  useEffect(() => {
    if (!fetcher) return;
    let active = true;
    let pending = buildingPhotoCache.get(fetcher);
    if (!pending) {
      pending = fetcher().catch(() => {
        buildingPhotoCache.delete(fetcher);
        return {};
      });
      buildingPhotoCache.set(fetcher, pending);
    }
    void pending.then((map) => {
      if (active) setPhotos(map);
    });
    return () => { active = false; };
  }, [fetcher]);
  return photos;
}

export function resolveBuildingPhoto(pl: any, livePhotos: Record<string, string>): ResolvedBuildingPhoto | null {
  const bundled = pl?.photo?.src ? asset(pl.photo.src) : undefined;
  const liveUrl = sanitizeHttpsUrl(pl?.dbId ? livePhotos[pl.dbId] : undefined);
  if (liveUrl) return { src: liveUrl, fallbackSrc: bundled };
  if (bundled) return { ...pl.photo, src: bundled };
  return null;
}

export function bundledPlaceKeyByDbId(dbId?: string | null): string | undefined {
  if (!dbId) return undefined;
  return Object.keys(W.places).find((key) => W.places[key].dbId === dbId);
}

export function bundledPhotoForDbId(dbId?: string | null): ResolvedBuildingPhoto | null {
  const key = bundledPlaceKeyByDbId(dbId);
  return key ? resolveBuildingPhoto(W.places[key], {}) : null;
}
export const ROLES: [string, string][] = [["student", "Student"], ["faculty", "Faculty"], ["staff", "Staff"]];
export const YEARS = ["1st", "2nd", "3rd", "4th", "5th"];
export const pfBlank = (): Profile => ({ role: "student", first: W.student.first, mi: "", last: W.student.last, id: "", college: "", program: "", year: "", section: "", campus: W.campuses[0], dept: "", office: "", position: "" });
export const pfSample = (): Profile => ({ ...pfBlank(), mi: "S", id: "2023M0482", college: "cict", program: "BS Information Technology", year: "3rd", section: "B" });
export const pfName = (x: Profile) => [x.first, x.mi ? x.mi.replace(/\.?$/, ".") : "", x.last].filter(Boolean).join(" ");
export const initials = (x: Profile) => (((x.first || "").trim()[0] || "") + ((x.last || "").trim()[0] || "")).toUpperCase() || "?";
export const college = (id: string) => W.colleges.find((c: any) => c.id === id);
export const pfLine = (x: Profile) => x.role === "student" ? [x.program, x.year ? `${x.year} year` : "", x.section ? `Section ${x.section}` : ""].filter(Boolean).join(", ")
  : x.role === "faculty" ? [x.dept, college(x.college) && college(x.college).short].filter(Boolean).join(", ")
  : [x.position, x.office && W.offices[x.office] && (W.offices[x.office].short || W.offices[x.office].name)].filter(Boolean).join(", ");

/* ---------- icons ---------- */
const P: Record<string, ReactNode> = {
  home: <><path d="M4 11l8-7 8 7" /><path d="M6 10v10h12V10" /></>,
  cal: <><rect x="4" y="5" width="16" height="15" rx="2" /><path d="M4 10h16M9 3v4M15 3v4" /></>,
  map: <><path d="M9 4L3 6v14l6-2 6 2 6-2V4l-6 2-6-2z" /><path d="M9 4v14M15 6v14" /></>,
  bldg: <><path d="M5 21V4h9v17M14 9h5v12" /><path d="M8 8h3M8 12h3M8 16h3" /></>,
  ask: <><path d="M5 5h14v10H10l-5 4z" /><path d="M9 10h6" /></>,
  search: <><circle cx="11" cy="11" r="6.5" /><path d="M16 16l4 4" /></>,
  back: <path d="M15 5l-7 7 7 7" />, chev: <path d="M9 6l6 6-6 6" />, arrow: <path d="M5 12h14M13 6l6 6-6 6" />,
  pin: <><path d="M12 21s7-6 7-11a7 7 0 10-14 0c0 5 7 11 7 11z" /><circle cx="12" cy="10" r="2.5" /></>,
  upload: <><path d="M12 16V4M7 9l5-5 5 5" /><path d="M5 20h14" /></>,
  camera: <><path d="M4 8h3l2-3h6l2 3h3v11H4z" /><circle cx="12" cy="13" r="3.5" /></>,
  photo: <><rect x="4" y="5" width="16" height="14" rx="2" /><path d="M4 16l5-5 4 4 3-3 4 4" /></>,
  check: <path d="M5 12l4 4 10-10" />, x: <path d="M6 6l12 12M18 6L6 18" />, edit: <path d="M4 20h4L19 9l-4-4L4 16z" />,
  undo: <><path d="M9 7L4 12l5 5" /><path d="M4 12h10a6 6 0 010 12" /></>,
  gps: <><circle cx="12" cy="12" r="3" /><path d="M12 2v3M12 19v3M2 12h3M19 12h3" /><circle cx="12" cy="12" r="7" /></>,
  flag: <path d="M5 21V4h11l-2 4 2 4H5" />, target: <><circle cx="12" cy="12" r="8" /><circle cx="12" cy="12" r="2" /></>,
  info: <><circle cx="12" cy="12" r="9" /><path d="M12 11v6M12 7.5h.01" /></>, alert: <><path d="M12 4l9 16H3z" /><path d="M12 10v4M12 17h.01" /></>,
  user: <><circle cx="12" cy="8" r="3.5" /><path d="M5 20c1-4 4-6 7-6s6 2 7 6" /></>,
  route: <><circle cx="6" cy="18" r="2.2" /><circle cx="18" cy="6" r="2.2" /><path d="M8 18h5a3.5 3.5 0 000-7h-2a3.5 3.5 0 010-7h5" /></>,
  ext: <><path d="M14 4h6v6" /><path d="M20 4l-9 9" /><path d="M18 14v5a1 1 0 01-1 1H5a1 1 0 01-1-1V7a1 1 0 011-1h5" /></>,
  list: <><path d="M9 6h11M9 12h11M9 18h11" /><circle cx="4.5" cy="6" r="1.2" /><circle cx="4.5" cy="12" r="1.2" /><circle cx="4.5" cy="18" r="1.2" /></>,
  bell: <><path d="M6 16V11a6 6 0 0112 0v5l1.5 2h-15z" /><path d="M10 20a2 2 0 004 0" /></>,
  lock: <><rect x="5" y="11" width="14" height="10" rx="2" /><path d="M8 11V8a4 4 0 018 0v3" /></>,
  minus: <path d="M5 12h14" />, plus: <path d="M12 5v14M5 12h14" />,
  logout: <><path d="M15 4h3a2 2 0 012 2v12a2 2 0 01-2 2h-3" /><path d="M10 16l-4-4 4-4M6 12h10" /></>,
  phone: <path d="M5 4h3.5l1.5 4-2 1.5a11 11 0 006.5 6.5L16 14l4 1.5V19a1.5 1.5 0 01-1.5 1.5C10.5 20.5 3.5 13.5 3.5 5.5A1.5 1.5 0 015 4z" />,
  clock: <><circle cx="12" cy="12" r="8" /><path d="M12 8v4l3 2" /></>,
  door: <><path d="M6 21V4h10v17" /><path d="M3 21h18M13 12h.01" /></>,
  caret: <path d="M6 9l6 6 6-6" />,
  school: <><path d="M2 9l10-5 10 5-10 5L2 9z" /><path d="M6 11v5c0 1.5 2.7 3 6 3s6-1.5 6-3v-5" /></>,
  bank: <><path d="M3 10l9-6 9 6" /><path d="M5 10v8M9.5 10v8M14.5 10v8M19 10v8M3 20h18" /></>,
  close: <path d="M6 6l12 12M18 6L6 18" />,
  groups: <><circle cx="9" cy="8" r="3.2" /><path d="M3 19c0-3.3 2.7-5.5 6-5.5s6 2.2 6 5.5" /><path d="M16 4.8a3.2 3.2 0 0 1 0 6.4M18.5 14.2c1.9.9 2.5 2.9 2.5 4.8" /></>,
  doc: <><path d="M7 3h7l5 5v13H7z" /><path d="M14 3v5h5M10 13h6M10 17h6" /></>,
  support: <><path d="M4 13a8 8 0 0 1 16 0" /><rect x="3" y="13" width="4" height="6" rx="1.5" /><rect x="17" y="13" width="4" height="6" rx="1.5" /><path d="M19 19c0 1.5-2 2-5 2" /></>,
  refresh: <><path d="M20 11a8 8 0 0 0-14.5-4.6L4 8" /><path d="M4 4v4h4M4 13a8 8 0 0 0 14.5 4.6L20 16" /><path d="M20 20v-4h-4" /></>,
};
export function I({ n, cls = "ico" }: { n: string; cls?: string }) {
  return <svg className={cls} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={n === "caret" ? 2.2 : 2} strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{P[n]}</svg>;
}
export const Needle = ({ size = 18 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2L5 21l7-4z" fill="#132D6B" /><path d="M12 2l7 19-7-4z" fill="#3F8FD2" /><circle cx="12" cy="12.5" r="2.6" fill="#F3B53A" stroke="#132D6B" strokeWidth="1" /></svg>
);
export const GoogleG = () => (
  <svg width="22" height="22" viewBox="0 0 48 48" aria-hidden="true">
    <path fill="#EA4335" d="M24 9.5c3.5 0 6.6 1.2 9 3.5l6.7-6.7C35.6 2.4 30.2 0 24 0 14.6 0 6.6 5.4 2.6 13.2l7.8 6.1C12.3 13.6 17.6 9.5 24 9.5z" />
    <path fill="#4285F4" d="M46.1 24.5c0-1.6-.1-3.1-.4-4.5H24v9h12.4c-.5 2.9-2.2 5.3-4.6 6.9l7.5 5.8c4.4-4 6.8-10 6.8-17.2z" />
    <path fill="#FBBC05" d="M10.4 28.7c-.5-1.4-.8-3-.8-4.7s.3-3.3.8-4.7l-7.8-6.1C.9 16.5 0 20.1 0 24s.9 7.5 2.6 10.8l7.8-6.1z" />
    <path fill="#34A853" d="M24 48c6.5 0 11.9-2.1 15.9-5.8l-7.5-5.8c-2.1 1.4-4.9 2.3-8.4 2.3-6.4 0-11.7-4.1-13.6-9.8l-7.8 6.1C6.6 42.6 14.6 48 24 48z" />
  </svg>
);

/* ---------- store ---------- */
type ClassEdit = { code: string; description: string; room: string } | { professor: string | null };
interface Ctx { email: string; loading: boolean; accountError: string; reloadTimetable: () => Promise<void>; stageUpload: (file: File | null) => void; saveTimetable: (subjects: Subject[], replace?: boolean, includeUpload?: boolean) => Promise<void>; editTimetable: (subject: Subject, index: number, edit: ClassEdit) => Promise<void>; editMeetingTime: (subject: Subject, index: number, change: { weekday: number; start: string; end: string }) => Promise<void>; deleteMeetings: (subject: Subject, indexes: number[]) => Promise<void>; saveProfile: (profile: Profile) => Promise<void>; S: State; set: (fn: (d: State) => void) => void; reset: () => void; reduced: boolean; demo: boolean; services: WayFinderServices; auth: ReturnType<typeof useStudentAuth> }
const StoreCtx = createContext<Ctx | null>(null);
function load(mode: AppMode): State {
  try {
    const raw = localStorage.getItem(studentStorageKey(mode));
    if (raw) {
      const stored = JSON.parse(raw);
      delete stored.pinPt;
      delete stored.pf;
      delete stored.pfErr;
      return { ...fresh(mode), ...stored, start: stored.start?.kind === "named" ? stored.start : null, toast: null };
    }
  } catch { /* ignore */ }
  return fresh(mode);
}
export function StoreProvider({ children, mode = appMode }: { children: ReactNode; mode?: AppMode }) {
  const key = studentStorageKey(mode);
  const [S, setS] = useState<State>(() => load(mode));
  const auth = useStudentAuth(mode === "live");
  const ref = useRef(S); ref.current = S;
  const set = useCallback((fn: (d: State) => void) => {
    const d = structuredClone(ref.current); fn(d); ref.current = d; setS(d);
  }, []);
  const reset = useCallback(() => { ref.current = fresh(mode); setS(ref.current); }, [mode]);
  const [loading, setLoading] = useState(false);
  const [accountError, setAccountError] = useState("");
  const owner = useRef<string | null>(null);
  const ownerVersion = useRef(auth.accountVersion);
  const ownerId = auth.user?.id ?? null;
  const reads = useRef(0);
  const currentRead = useRef<Promise<void> | null>(null);
  const upload = useRef<File | null>(null);
  const stageUpload = (file: File | null) => { upload.current = file; };
  useEffect(() => {
    if (mode === "live" && (auth.pending || ownerId || owner.current)) return;
    try {
      const { toast: _t, start, ...keep } = S;
      const guest = mode === "live" ? { profile: null } : {};
      localStorage.setItem(key, JSON.stringify({ ...keep, ...guest, start: start?.kind === "named" ? start : null }));
    } catch { /* Ignore storage errors. */ }
  }, [key, S, mode, ownerId, auth.pending]);
  const reloadTimetable = useCallback(function reload(afterWrite = false): Promise<void> {
    const expected = owner.current;
    if (!expected) return Promise.resolve();
    const pending = currentRead.current;
    if (pending) {
      if (!afterWrite) return pending;
      const previous = reads.current;
      // A read started before the write may still return its old snapshot.
      return pending.then(() => {
        if (owner.current !== expected) return;
        return reload(reads.current === previous);
      });
    }
    const version = ++reads.current;
    setLoading(true);
    setAccountError("");
    const request = loadTimetable(expected).then(rows => {
      if (reads.current === version) set(d => { d.saved = rows; });
    }).catch(() => {
      if (reads.current === version) setAccountError("Could not load your timetable. Try again.");
    }).finally(() => {
      if (reads.current === version) {
        currentRead.current = null;
        setLoading(false);
      }
    });
    currentRead.current = request;
    return request;
  }, [set]);
  useLayoutEffect(() => {
    if (owner.current === ownerId && ownerVersion.current === auth.accountVersion) return;
    owner.current = ownerId;
    ownerVersion.current = auth.accountVersion;
    reads.current++;
    currentRead.current = null;
    upload.current = null;
    setAccountError("");
    setLoading(false);
    ref.current = ownerId ? fresh(mode) : load(mode);
    setS(ref.current);
    if (ownerId) void reloadTimetable();
  }, [ownerId, auth.accountVersion, mode, reloadTimetable]);
  useEffect(() => {
    if (!ownerId || auth.pending) return;
    const refresh = () => { if (document.visibilityState === "visible") void reloadTimetable(); };
    window.addEventListener("focus", refresh);
    document.addEventListener("visibilitychange", refresh);
    return () => {
      window.removeEventListener("focus", refresh);
      document.removeEventListener("visibilitychange", refresh);
    };
  }, [ownerId, auth.pending, reloadTimetable]);
  const saveProfile = async (profile: Profile) => {
    if (mode === "demo") return;
    if (!ownerId || owner.current !== ownerId) throw new Error("Sign in to save your profile.");
    const updated = await saveAccountMetadata(ownerId, profile);
    if (owner.current !== ownerId) throw new Error("Your account changed.");
    auth.refreshProfile(updated);
  };
  const saveTimetable = async (subjects: Subject[], replace = false, includeUpload = false) => {
    if (!subjects.length) throw new Error("Choose at least one meeting.");
    if (mode === "live" && (auth.pending || owner.current !== ownerId)) throw new Error("Your account changed.");
    if (ownerId) {
      await importClasses(ownerId, subjects, replace, includeUpload ? upload.current : null);
      if (owner.current !== ownerId) throw new Error("Your account changed.");
      await reloadTimetable(true);
      if (owner.current !== ownerId) throw new Error("Your account changed.");
    } else {
      set(d => { d.saved = replace ? structuredClone(subjects) : mergeTimetables(d.saved || [], subjects); });
    }
    if (includeUpload) upload.current = null;
  };
  const editTimetable: Ctx["editTimetable"] = async (subject, index, edit) => {
    if (mode === "live" && (auth.pending || owner.current !== ownerId)) throw new Error("Your account changed.");
    if (ownerId) {
      if ("professor" in edit) await updateProfessor(ownerId, subject, edit.professor);
      else await updateClass(ownerId, subject, index, edit.code, edit.description, edit.room);
      if (owner.current !== ownerId) throw new Error("Your account changed.");
      await reloadTimetable(true);
      if (owner.current !== ownerId) throw new Error("Your account changed.");
      return;
    }
    set(d => {
      const current = d.saved?.find(s => s.code === subject.code);
      if (!current?.m[index]) throw new Error("Reload your timetable.");
      if ("professor" in edit) {
        for (const meeting of current.m) meeting[4] = edit.professor;
      } else {
        current.code = edit.code;
        current.title = edit.description;
        current.m[index][3] = edit.room;
      }
    });
  };
  const editMeetingTime: Ctx["editMeetingTime"] = async (subject, index, change) => {
    if (mode === "live" && (auth.pending || owner.current !== ownerId)) throw new Error("Your account changed.");
    if (mins(change.end) <= mins(change.start)) throw new Error("End time must be after start time.");
    if (ownerId) {
      await updateMeetingTime(ownerId, subject, index, change.weekday, change.start, change.end);
      if (owner.current !== ownerId) throw new Error("Your account changed.");
      await reloadTimetable(true);
      if (owner.current !== ownerId) throw new Error("Your account changed.");
      return;
    }
    set(d => {
      const current = d.saved?.find(s => s.code === subject.code);
      if (!current?.m[index]) throw new Error("Reload your timetable.");
      const meeting = current.m[index];
      meeting[0] = change.weekday;
      meeting[1] = change.start;
      meeting[2] = change.end;
      if (d.moved && d.moved.code === subject.code) d.moved = null;
    });
  };
  const deleteSavedMeetings: Ctx["deleteMeetings"] = async (subject, indexes) => {
    if (mode === "live" && (auth.pending || owner.current !== ownerId)) throw new Error("Your account changed.");
    if (!indexes.length) return;
    if (ownerId) {
      await deleteMeetings(ownerId, subject, indexes);
      if (owner.current !== ownerId) throw new Error("Your account changed.");
      await reloadTimetable(true);
      if (owner.current !== ownerId) throw new Error("Your account changed.");
      return;
    }
    set(d => {
      const current = d.saved?.find(s => s.code === subject.code);
      if (!current || indexes.some(i => !current.m[i])) throw new Error("Reload your timetable before deleting.");
      current.m = current.m.filter((_, i) => !indexes.includes(i));
      if (!current.m.length) d.saved = (d.saved ?? []).filter(s => s !== current);
      if (d.moved && d.moved.code === subject.code) d.moved = null;
    });
  };
  useEffect(()=>{
    if(mode==='demo'||!S.notificationsEnabled || auth.pending)return;
    const check=()=>{
      if (owner.current !== ownerId) return;
      const { today, now } = campusScheduleClock();
      const dateKey = new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 10);
      for(const subject of ref.current.saved||[]) subject.m.forEach((m,index)=>{
        const delta=((m[0]-today+7)%7)*1440+mins(m[1])-now;
        const id=`class:${dateKey}:${subject.code}:${index}`;
        if(delta<0||delta>15||ref.current.notes.some(n=>n.id===id))return;
        const title=`${subject.code} in ${delta} minutes`,body=`${subject.title} · ${m[3]||'Room not assigned'}${m[4]?' · '+m[4]:''}`;
        set(d=>{d.notes.unshift({id,kind:'class',at:fmtMin(now),title,body,read:false,room:m[3],cls:`/class/${enc(subject.code)}/${index}`,map:`/map?q=${enc(m[3])}`});});
        if(typeof Notification!=='undefined'&&Notification.permission==='granted')new Notification(title,{body});
      });
    };
    check();const timer=setInterval(check,30000);return()=>clearInterval(timer);
  },[mode,S.saved,S.notificationsEnabled,auth.pending,ownerId,set]);
  const reduced = useMemo(() => typeof matchMedia === "function" && matchMedia("(prefers-reduced-motion: reduce)").matches, []);
  const visibleState = mode === "live"
    ? { ...(auth.pending || owner.current !== ownerId || ownerVersion.current !== auth.accountVersion ? fresh(mode) : S), signed: Boolean(ownerId), profile: auth.user ? accountProfile(auth.user.user_metadata ?? {}) : null }
    : S;
  return <StoreCtx.Provider value={{ S: visibleState, set, reset, reduced, demo: mode === "demo", services: servicesFor(mode), auth, email: auth.email ?? "", loading, accountError, reloadTimetable, stageUpload, saveTimetable, editTimetable, editMeetingTime, deleteMeetings: deleteSavedMeetings, saveProfile }}>{children}</StoreCtx.Provider>;
}
export function useWF() {
  const c = useContext(StoreCtx); if (!c) throw new Error("useWF outside StoreProvider");
  return c;
}

/* ---------- schedule helpers (pure; take the state) ---------- */
export const sched = (S: State) => S.saved;
export function upcoming(S: Pick<State, "saved">, today = W.today.day) {
  const s = S.saved; if (!s) return [] as { x: Subject; si: number; mi: number; m: Meeting }[];
  const out: { x: Subject; si: number; mi: number; m: Meeting }[] = [];
  s.forEach((x, si) => x.m.forEach((m, mi) => { if (m[0] === today) out.push({ x, si, mi, m }); }));
  return out.sort((a, b) => mins(a.m[1]) - mins(b.m[1]));
}
export const movedNote = (S: State, code: string, mi: number) => (S.moved && S.moved.code === code && S.moved.mi === mi ? S.moved : null);
export const unread = (S: State) => S.notes.filter((n) => !n.read).length;
export const me = (S: State) => S.profile || pfBlank();
export function addNote(d: State, n: Note) { d.notes = [n, ...d.notes.filter((x) => x.id !== n.id)]; }
export function draftOf(d: State) { if (!d.draft) d.draft = copySchedule(); return d.draft; }
