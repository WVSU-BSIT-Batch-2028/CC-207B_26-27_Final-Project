import { W, enc, range, type State } from "../core";
import { resolveRoom } from "../data/mapCatalog";

export const Q1 = "Where is my Wednesday CIT 213 class?";
export function answerFor(S: State, q: string) {
  const s = S.saved;
  if (!s) return { text: "I can answer that once your timetable is saved.", actions: [["Scan timetable", "/scan", "primary"]], src: "", rich: false };
  if (/registrar/i.test(q)) return { text: "The Registrar’s Office is on Floor 1 of the Administration Building.", actions: [["Show on map", "/map/place/administration?office=registrar&from=ask", "primary"], ["Open in Directory", "/directory/office/registrar", "outline"]], src: "From the campus directory", rich: false };
  if (/monday/i.test(q)) { const items: string[] = []; s.forEach((x) => x.m.forEach((m) => { if (m[0] === 1) items.push(`${x.code} · ${range(m[1], m[2])} · ${m[3]}`); })); const rooms = [...new Set(s.flatMap((x) => x.m.filter((m) => m[0] === 1).map((m) => m[3])))];
    return { text: `On Monday you’re in ${rooms.slice(0, -1).join(", ")}${rooms.length > 1 ? " and " : ""}${rooms[rooms.length - 1]}:\n${items.join("\n")}`, actions: [["Open Monday", "/schedule?view=week&day=1", "primary"]], src: "From your saved schedule", rich: false }; }
  const cit = s.find((x) => x.code === "CIT 213") || s[1], m = cit.m[1] || cit.m[0];
  const rr = resolveRoom(W.places["cict-building"], m[3]), fl = rr?.floor ?? null;
  return { text: `Your Wednesday CIT 213 class is ${range(m[1], m[2])} in ${m[3]}, CICT Building.\n${fl ? `${m[3]} is on Floor ${fl}. The map opens Floor ${fl} with the room outlined.` : `The building is confirmed, but ${m[3]}’s exact spot isn’t mapped yet, so the map opens on the CICT Building.`}`, rich: true,
    actions: [["Open CICT Building on map", `/map/place/cict-building?room=${enc(m[3])}&from=ask`, "primary"], ["View Wednesday meeting", "/class/CIT%20213/1", "outline"]], src: "From your saved schedule · CIT 213, Wednesday", time: range(m[1], m[2]), room: m[3] };
}
