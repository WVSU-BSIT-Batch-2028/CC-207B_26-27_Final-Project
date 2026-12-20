// @vitest-environment node
import { databaseAnswer, generatedAnswer, requestContext } from "./answers";
import { detectLanguage, keywords, type Evidence } from "./logic";
import { retrieve, retrieveTurn } from "./retrieval";

const records: Evidence[] = [
  { type: "place", id: "registrar", label: "Office of the Registrar", kind: "office", parent: "Administration Building", floor: 1 },
  { type: "place", id: "cb203", label: "CB 203", kind: "room", roomCode: "CB203", floor: 2 },
  { type: "place", id: "qh1", label: "QH 1", kind: "room", roomCode: "QH1", floor: 1 },
  { type: "place", id: "law-library", label: "Library", kind: "room", parent: "College of Law", floor: 4 },
  { type: "place", id: "medicine-library", label: "Medicine Library", kind: "room", parent: "Roxas Hall", floor: 2 },
  { type: "place", id: "main-library", label: "University Library", kind: "building" },
  { type: "place", id: "cict", label: "College of Information and Communications Technology", kind: "college", shortName: "CICT" },
  { type: "process", id: "proc-transcript", label: "Transcript of Records", requirements: ["Official receipt"], steps: ["1. Apply — Visit the Registrar."] },
  { type: "faculty", id: "faculty-1", label: "Kris Muñoz", position: "Instructor", college: "College of Law", office: "Faculty Office" },
  { type: "faculty", id: "faculty-2", label: "Kris Muñoz", position: "Professor", college: "College of Medicine", office: "Faculty Office" },
  { type: "place", id: "law-office", label: "Faculty Office", kind: "office", parent: "College of Law", floor: 4 },
  { type: "place", id: "medicine-office", label: "Faculty Office", kind: "office", parent: "Roxas Hall", floor: 2 },
];

describe("Stage A retrieval and grounding", () => {
  it("resolves room, faculty, and process choices using the same verified-context rules", () => {
    expect(retrieveTurn(records, "the one on floor 4", {
      intent: "location", choices: true, refs: [{ type: "place", id: "law-library" }, { type: "place", id: "medicine-library" }],
    }).records.map(({ id }) => id)).toEqual(["law-library"]);
    expect(retrieveTurn(records, "ang sa college of med", {
      intent: "identity", choices: true, refs: [{ type: "faculty", id: "faculty-1" }, { type: "faculty", id: "faculty-2" }],
    }).records.map(({ id }) => id)).toEqual(["faculty-2"]);
    const processes: Evidence[] = [...records,
      { type: "process", id: "proc-clearance", label: "Clearance", requirements: [], steps: ["Apply"] }];
    expect(retrieveTurn(processes, "ang ikaduha", {
      intent: "procedure", choices: true, refs: [{ type: "process", id: "proc-clearance" }, { type: "process", id: "proc-transcript" }],
    }).records.map(({ id }) => id)).toEqual(["proc-transcript"]);
  });

  it.each([
    ["Where is the Registrar?", "en"], ["Saan ang Registrar?", "tl"], ["Diin ang Registrar?", "hil"],
    ["Can you tell me diin ang Registrar?", "hil"], ["Where po is the Registrar?", "tl"],
    ["Paano ako makapangayo sang transcript?", "hil"], ["Where is Dr. Ng?", "en"],
  ])("detects the language in %s", (q, lang) => {
    expect(detectLanguage(q)).toBe(lang);
  });

  it("uses verified names, multilingual aliases, abbreviations and one-edit spelling variants", () => {
    expect(keywords("Where is the Registrar?")).toEqual(["registrar"]);
    for (const question of ["Diin ang Registrar?", "Saan po ang Registrer?", "Paano ako makadto sa Registrar?"]) {
      expect(retrieve(records, question).records[0]?.id).toBe("registrar");
    }
    expect(retrieve(records, "Where is CICT?").records[0]?.id).toBe("cict");
    expect(retrieve(records, "Where is URO?").records[0]?.id).toBe("registrar");
    expect(retrieve(records, "How do I apply for TOR?").records[0]?.id).toBe("proc-transcript");
    expect(retrieve(records, "Who is Kris Munoz from College of Law?").records[0]?.id).toBe("faculty-1");
  });

  it("prefers a verified central library and identifies when that record is missing", () => {
    for (const q of ["Where is the library?", "Saan po ang aklatan?", "Diin ang libary?"]) {
      expect(retrieve(records, q)).toMatchObject({ disposition: "direct", records: [{ id: "main-library" }] });
    }
    expect(retrieve(records, "Where is the College of Law library?").records[0]?.id).toBe("law-library");
    const specialized = records.filter(({ id }) => id !== "main-library");
    const result = retrieve(specialized, "Where is the main library?");
    expect(result.disposition).toBe("library_clarification");
    expect(databaseAnswer(result, "en").answer).toContain("couldn’t verify a main library location");
    expect(databaseAnswer(result, "en").answer).toContain("College of Law");
  });

  it("asks for clarification with verified distinctions for duplicated names", () => {
    for (const [q, distinction] of [["Where is the Faculty Office?", "Roxas Hall"], ["Who is Kris Munoz?", "College of Medicine"]]) {
      const result = retrieve(records, q);
      expect(result.disposition).toBe("clarify");
      expect(databaseAnswer(result, "en").answer).toContain(distinction);
      expect(databaseAnswer(result, "en").citations).toHaveLength(2);
    }
    const missingOffice = records.map((record) => record.id === "faculty-2" && record.type === "faculty"
      ? { ...record, office: undefined } : record);
    expect(retrieve(missingOffice, "Where is Kris Munoz?").disposition).toBe("clarify");
  });

  it("matches exact rooms, rejects partial multi-room queries and does not guess unverified attributes", () => {
    expect(retrieve(records, "Diin ang cb-203?")).toMatchObject({ disposition: "direct", records: [{ id: "cb203" }] });
    expect(retrieve(records, "Where are CB203 and QH 1?").records.map(({ id }) => id)).toEqual(["cb203", "qh1"]);
    for (const q of ["Where is CB 999?", "Where are CB 203 and CB 999?", "Where is CB 203 in Roxas Hall?",
      "Where is the cafeteria menu?", "What’s the weather?", "What time does the Registrar close?", "What is the transcript fee?",
      "Where is my Wednesday QH 1 class?"]) {
      expect(retrieve(records, q).records, q).toEqual([]);
    }
  });

  it("accepts localized conversational passages only for their own refs and rejects additional claims", () => {
    const result = retrieve(records, "Where are CB 203 and QH 1?");
    const { sources } = requestContext(result, "Diin ang CB 203 kag QH 1?", "hil");
    const line = sources[0].answerOptions[1];
    expect(generatedAnswer({ refs: ["1"], answer: [line] }, result, "hil")).toMatchObject({
      answer: "Makita mo ang CB 203 sa andana nga 2.", answerMode: "ai", citations: [{ id: "cb203" }],
    });
    for (const output of [
      { refs: ["99"], answer: [line] }, { refs: ["2"], answer: [line] },
      { refs: ["1"], answer: [line + " Use the east entrance."] },
      { refs: ["1", "1"], answer: [line, line] }, { refs: [], answer: [] },
      { refs: ["1"], answer: [line], citations: [{ id: "made-up" }] },
    ]) expect(generatedAnswer(output, result, "hil")).toBeUndefined();
  });

  it("allows Gemini to compose an answer with a verified supplement", () => {
    const question = "How do I request a transcript?";
    const result = retrieve(records, question);
    const [source] = requestContext(result, question, "en").sources;
    const answer = `${source.answerOptions[1]}\n\n${source.supplementalPassage}`;
    expect(generatedAnswer({ refs: ["1"], answer: [answer] }, result, "en")).toMatchObject({
      answer, answerMode: "ai", citations: [{ id: "proc-transcript" }],
    });
    expect(generatedAnswer({ refs: ["1"], answer: [answer + " Bring two ID photos."] }, result, "en")).toBeUndefined();
  });
});
