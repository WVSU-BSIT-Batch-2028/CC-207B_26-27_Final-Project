import { isObject, type Evidence, type Lang } from "./logic.ts";

const PAGE_SIZE = 250;
const CACHE_MS = 30_000;
const fields = {
  en: { kind: "Category", room: "Room code", floor: "Floor", parent: "Location", title: "Position", college: "College", office: "Office", steps: "Steps", requirements: "Requirements", before: "Before you start" },
  tl: { kind: "Uri", room: "Code ng silid", floor: "Palapag", parent: "Lokasyon", title: "Posisyon", college: "Kolehiyo", office: "Opisina", steps: "Mga hakbang", requirements: "Mga kailangan", before: "Bago magsimula" },
  hil: { kind: "Klase", room: "Code sang kuwarto", floor: "Andana", parent: "Lugar", title: "Posisyon", college: "Kolehiyo", office: "Opisina", steps: "Mga tikang", requirements: "Mga kinahanglanon", before: "Antes magsugod" },
};
const kinds: Record<string, readonly [string, string, string]> = {
  building: ["Building", "Gusali", "Bilding"],
  room: ["Room", "Silid", "Kuwarto"],
  office: ["Office", "Opisina", "Opisina"],
  college: ["College", "Kolehiyo", "Kolehiyo"],
  landmark: ["Landmark", "Palatandaan", "Palatandaan"],
};
const langCodes = ["en", "tl", "hil"] as const;
type Row = Record<string, unknown>;
const text = (value: unknown, max = 250) =>
  typeof value === "string" && value.trim().length <= max ? value.trim().replace(/\s+/g, " ") : "";
const labelFor = (label: string, value: string) => value ? `${label}: ${value}` : "";
const floor = (value: unknown) => Number.isInteger(value) ? String(value) : "";
const rows = (value: unknown) => Array.isArray(value) ? value.filter(isObject) : [];
const ordered = (value: unknown) => rows(value).filter((row) => Number.isInteger(row.position))
  .sort((a, b) => Number(a.position) - Number(b.position));

function localized(render: (lang: Lang, i: number) => string[]): Record<Lang, string> {
  const [en, tl, hil] = langCodes.map((lang, i) => {
    const lines = render(lang, i).filter(Boolean);
    const selected: string[] = [];
    let length = 0;
    for (const line of lines) {
      if (length + line.length > 1450) break;
      selected.push(line);
      length += line.length + 1;
    }
    return selected.join("\n");
  });
  return { en, tl, hil };
}

function buildEvidence(places: Row[], faculty: Row[], processes: Row[]): Evidence[] {
  const verifiedPlaces = new Map(places.filter((p) => p.status === "verified" && text(p.id) && text(p.name))
    .map((p) => [text(p.id), p]));
  const placeLabel = (id: unknown) => text(verifiedPlaces.get(text(id))?.name);
  const placeRecords: Evidence[] = [...verifiedPlaces].flatMap(([id, p]) => {
    const kind = text(p.kind);
    if (!Object.hasOwn(kinds, kind)) return [];
    return [{
      type: "place", id, label: text(p.name), roomCode: text(p.room_code),
      terms: [text(p.short_name), text(p.room_code)],
      publicText: localized((lang, i) => [
        labelFor(fields[lang].kind, kinds[kind][i]),
        labelFor(fields[lang].room, text(p.room_code)),
        labelFor(fields[lang].parent, placeLabel(p.parent_id)),
        labelFor(fields[lang].floor, floor(p.floor)),
      ]),
    }];
  });
  const facultyRecords: Evidence[] = faculty.filter((f) => f.status === "verified" && text(f.id) && text(f.full_name)).map((f) => {
    const office = verifiedPlaces.get(text(f.office_id));
    const officeLocation = office && (office.kind === "office" || office.kind === "room")
      ? [text(office.name), placeLabel(office.parent_id)].filter(Boolean).join(" · ")
      : "";
    return {
      type: "faculty", id: text(f.id), label: text(f.full_name), terms: [text(f.position_title)],
      publicText: localized((lang) => [
        labelFor(fields[lang].title, text(f.position_title)),
        labelFor(fields[lang].college, placeLabel(f.college_id)),
        labelFor(fields[lang].office, officeLocation),
        labelFor(fields[lang].floor, officeLocation ? floor(office?.floor) : ""),
      ]),
    };
  });
  const processRecords: Evidence[] = processes
    .filter((p) => p.status === "verified" && p.is_published === true && text(p.id) && text(p.name))
    .map((p) => {
      const requirements = ordered(p.process_requirements).map((r) => text(r.text, 400)).filter(Boolean);
      const steps = ordered(p.process_steps).flatMap((s) => {
        const title = text(s.title);
        const action = text(s.action, 400);
        return title && action ? [`${s.position}. ${title} — ${action}`] : [];
      });
      return {
        type: "process", id: text(p.id), label: text(p.name),
        publicText: localized((lang) => [
          text(p.summary, 400),
          labelFor(fields[lang].before, text(p.before_you_start, 400)),
          ...requirements.slice(0, 6).map((requirement) => labelFor(fields[lang].requirements, requirement)),
          ...steps.slice(0, 8).map((step) => labelFor(fields[lang].steps, step)),
        ]),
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
      read("places?select=id,kind,name,short_name,room_code,floor,parent_id,status&status=eq.verified", 2000),
      read("faculty_directory?select=id,full_name,position_title,college_id,office_id,status&status=eq.verified", 2000),
      read("processes?select=id,name,summary,before_you_start,status,is_published,process_requirements(position,text),process_steps(position,title,action)&status=eq.verified&is_published=eq.true", 250),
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
