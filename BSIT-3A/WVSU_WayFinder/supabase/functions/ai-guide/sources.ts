import { isCampusId, isObject, type Evidence, type ProcessDetails } from "./logic.ts";

const PAGE_SIZE = 250;
const CACHE_MS = 30_000;
const kinds = new Set(["building", "room", "office", "college", "landmark"]);
type Row = Record<string, unknown>;
const text = (value: unknown, max = 250) =>
  typeof value === "string" && value.trim().length <= max ? value.trim().replace(/\s+/g, " ") : "";
const floor = (value: unknown) => typeof value === "number" && Number.isInteger(value) ? value : undefined;
const rows = (value: unknown) => Array.isArray(value) ? value.filter(isObject) : [];
const ordered = (value: unknown) => rows(value).filter((row) => Number.isInteger(row.position))
  .sort((a, b) => Number(a.position) - Number(b.position));

function buildEvidence(places: Row[], faculty: Row[], processes: Row[]): Evidence[] {
  const verifiedPlaces = new Map(places.filter((p) => p.status === "verified" && text(p.id) && text(p.name))
    .map((p) => [text(p.id), p]));
  const placeLabel = (id: unknown) => text(verifiedPlaces.get(text(id))?.name);
  const aliases = (value: unknown) => Array.isArray(value) ? value.slice(0, 30).map((name) => text(name)).filter(Boolean) : [];
  const relatedNames = (...ids: unknown[]) => ids.flatMap((id) => {
    const record = verifiedPlaces.get(text(id));
    return [text(record?.short_name), ...aliases(record?.aka)].filter(Boolean);
  });
  const placeRecords: Evidence[] = [...verifiedPlaces].flatMap(([id, p]) => {
    const kind = text(p.kind);
    if (!kinds.has(kind)) return [];
    return [{
      type: "place", id, label: text(p.name), roomCode: text(p.room_code), roomLabel: text(p.room_label),
      kind, shortName: text(p.short_name), parent: placeLabel(p.parent_id), floor: floor(p.floor),
      aliases: aliases(p.aka), parentId: verifiedPlaces.has(text(p.parent_id)) ? text(p.parent_id) : undefined,
      hasMapLocation: typeof p.lat === "number" && typeof p.lng === "number" && Math.abs(p.lat) <= 90 && Math.abs(p.lng) <= 180,
      qualifierAliases: relatedNames(p.parent_id),
    }];
  });
  const facultyRecords: Evidence[] = faculty.filter((f) => f.status === "verified" && text(f.id) && text(f.full_name)).map((f) => {
    const office = verifiedPlaces.get(text(f.office_id));
    const location = office && (office.kind === "office" || office.kind === "room") ? office : undefined;
    return {
      type: "faculty", id: text(f.id), label: text(f.full_name), position: text(f.position_title),
      college: placeLabel(f.college_id), office: text(location?.name), parent: placeLabel(location?.parent_id),
      floor: floor(location?.floor),
      parentId: verifiedPlaces.has(text(location?.parent_id)) ? text(location?.parent_id) : undefined,
      qualifierAliases: relatedNames(f.college_id, location?.id, location?.parent_id),
    };
  });
  const processRecords: Evidence[] = processes
    .filter((p) => p.status === "verified" && p.is_published === true && isCampusId(p.id) && text(p.name))
    .map((p) => {
      const requirements = ordered(p.process_requirements).map((r) => text(r.text, 400)).filter(Boolean);
      const steps = ordered(p.process_steps).flatMap((s) => {
        const title = text(s.title);
        const action = text(s.action, 400);
        return title && action ? [`${s.position}. ${title} — ${action}`] : [];
      });
      const source = text(p.source, 1000);
      const details: ProcessDetails | undefined = source ? {
        source,
        requirements: ordered(p.process_requirements).flatMap<ProcessDetails["requirements"][number]>((r) => {
          const entry = text(r.text, 1600);
          return entry && (r.kind === "document" || r.kind === "note") ? [{ kind: r.kind, text: entry }] : [];
        }).slice(0, 6),
        steps: ordered(p.process_steps).flatMap((s) => {
          const title = text(s.title), action = text(s.action, 1600), position = Number(s.position);
          const officeId = text(s.office_place_id);
          return title && action && position > 0 && position <= 2147483647 ? [{
            position, title, action,
            officeId: placeRecords.some((place) => place.type === "place" && place.id === officeId &&
              (place.kind === "office" || place.kind === "room")) ? officeId : undefined,
          }] : [];
        }).slice(0, 8),
      } : undefined;
      return {
        type: "process", id: text(p.id), label: text(p.name),
        summary: text(p.summary, details ? 1200 : 400), before: text(p.before_you_start, details ? 1600 : 400),
        requirements: requirements.slice(0, 6), steps: steps.slice(0, 8), details,
      };
    });
  return [...placeRecords, ...facultyRecords, ...processRecords];
}

export function sourceLoader(base: string, key: string, fetcher: typeof fetch, now: () => number) {
  let cache: { expires: number; evidence: Evidence[] } | undefined;
  let pending: Promise<Evidence[]> | undefined;
  async function load() {
    const signal = AbortSignal.timeout(4500);
    async function read(query: string, max: number) {
      const all: Row[] = [];
      for (let offset = 0; offset < max; offset += PAGE_SIZE) {
        const response = await fetcher(`${base}/rest/v1/${query}&order=id.asc&limit=${PAGE_SIZE}&offset=${offset}`, {
          headers: { apikey: key, Accept: "application/json" }, signal, redirect: "error",
        });
        if (!response.ok) throw new Error("Source API error");
        const body: unknown = await response.json();
        if (!Array.isArray(body) || !body.every(isObject)) throw new Error("Invalid source data");
        all.push(...body);
        if (body.length < PAGE_SIZE) break;
      }
      return all;
    }
    const [places, faculty, processes] = await Promise.all([
      read("places?select=id,kind,name,short_name,aka,room_code,room_label,floor,parent_id,lat,lng,status&status=eq.verified", 2000),
      read("faculty_directory?select=id,full_name,position_title,college_id,office_id,status&status=eq.verified", 2000),
      read("processes?select=id,name,summary,before_you_start,source,status,is_published,process_requirements(position,kind,text),process_steps(position,title,action,office_place_id)&status=eq.verified&is_published=eq.true", 250),
    ]);
    return buildEvidence(places, faculty, processes);
  }
  return () => {
    if (cache && cache.expires > now()) return Promise.resolve(cache.evidence);
    pending ??= load().then((evidence) => {
      cache = { expires: now() + CACHE_MS, evidence };
      return evidence;
    }).finally(() => { pending = undefined; });
    return pending;
  };
}
