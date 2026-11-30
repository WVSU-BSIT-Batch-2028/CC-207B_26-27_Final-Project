import { W, buildingOf, enc, fmtMin, range, type Meeting, type Note, type State, type Subject } from "../core";

export const copySchedule = (): Subject[] => W.schedule.map((s: Subject) => ({ ...s, m: s.m.map((m) => m.slice() as Meeting) }));
export function draftOf(d: State) { if (!d.draft) d.draft = copySchedule(); return d.draft; }

/** The sample same-day room change carried by the class reminder: today's CIT 251 meets in QH 1. Mutates the draft state. */
export function applyRoomChange(d: State) {
  const r = W.reminderDemo, x = d.saved?.find((c) => c.code === r.code && c.row !== undefined); if (!x) return null;
  const m = x.m[r.meeting]; if (!m) return null; if (!d.moved) d.moved = { code: r.code, mi: r.meeting, from: m[3], to: r.room }; m[3] = d.moved.to; return x;
}
export function reminderNote(d: State): Note | null {
  const r = W.reminderDemo, x = applyRoomChange(d); if (!x) return null; const m = x.m[r.meeting], b = W.places[buildingOf(m[3]) || ""];
  return { id: "remind", kind: "class", at: fmtMin(r.at), title: `${x.code} in 15 min`, body: `Moved to ${m[3]}, ${b ? b.name : ""}.`,
    map: `/map/route?from=${r.from}&to=${buildingOf(m[3])}&room=${enc(m[3])}`, cls: `/class/${enc(x.code)}/${r.meeting}`, room: m[3], code: x.code, time: range(m[1], m[2]), read: false };
}
