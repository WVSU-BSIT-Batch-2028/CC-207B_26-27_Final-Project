// @vitest-environment node
import { keywords, noEvidence, pickContext, renderAnswer, type Evidence } from "./logic";

function record(type: Evidence["type"], id: string, label: string, en: string, roomCode?: string): Evidence {
  return { type, id, label, roomCode, publicText: { en, tl: en, hil: en } };
}

const records = [
  record("place", "registrar", "Office of the Registrar", "Location: Administration Building"),
  record("place", "cb203", "CB 203", "Location: College Building", "CB203"),
  record("place", "cb101", "CB 101", "Location: College Building", "CB101"),
  record("process", "proc-enrollment", "Enrollment", "1. Submit the approved form at the Registrar"),
  record("faculty", "faculty-1", "Kris Muñoz", "Position: Instructor"),
];

describe("ai-guide grounding", () => {
  it("matches language keywords and accented names", () => {
    expect(keywords("Where is the Registrar?")).toEqual(["registrar"]);
    expect(keywords("Saan ang Registrar?")).toEqual(["registrar"]);
    expect(keywords("Diin ang Registrar?")).toEqual(["registrar"]);
    expect(pickContext(records, "Where is Kris Munoz?")[0].id).toBe("faculty-1");
    expect(pickContext(records, "Where is enrollment?")[0].id).toBe("proc-enrollment");
  });

  it("uses exact room codes inside a question and excludes similar and unknown rooms", () => {
    expect(pickContext(records, "Diin ang cb-203?").map((record) => record.id)).toEqual(["cb203"]);
    expect(pickContext(records, "On which floor is CB 203?").map((record) => record.id)).toEqual(["cb203"]);
    expect(pickContext(records, "Where are CB101 and CB999?")).toEqual([]);
    expect(pickContext(records, "Is CB 999 on floor 1?")).toEqual([]);
    expect(pickContext(records, "Where is CB 999?")).toEqual([]);
    expect(pickContext(records, "Where is the cafeteria menu?")).toEqual([]);
  });

  it("renders only supplied facts and discards model-authored claims and invalid references", () => {
    const out = renderAnswer({ refs: ["1", "1"], answer: "Invented hours", citations: [{ id: "bogus" }] }, records, "en");
    expect(out.answer).toContain("Location: Administration Building");
    expect(out.answer).not.toContain("Invented");
    expect(out.citations).toEqual([{ type: "place", id: "registrar", label: "Office of the Registrar" }]);
    expect(renderAnswer({ refs: ["1", "99"] }, records, "hil")).toEqual({
      answer: noEvidence.hil, lang: "hil", citations: [], grounded: false,
    });
    expect(renderAnswer({ refs: [] }, records, "tl").answer).toBe(noEvidence.tl);
  });
});
