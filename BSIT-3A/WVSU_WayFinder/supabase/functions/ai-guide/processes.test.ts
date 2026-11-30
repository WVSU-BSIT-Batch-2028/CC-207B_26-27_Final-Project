// @vitest-environment node
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { createGuideHandler } from "./handler.ts";

const names = {
  excuse_for_absence: "Excuse for Absence",
  institutional_academic_scholarship: "Institutional Academic Scholarship",
  leave_of_absence: "Leave of Absence (LOA)",
  off_campus_activity_permit: "Off-Campus Activity Permit (Permit B)",
  removal_of_incomplete: "Removal of Incomplete Grade (INC)",
  student_organization_accreditation: "Student Organization Accreditation",
  subject_substitution: "Substitution of Subjects",
  tertiary_education_subsidy: "Tertiary Education Subsidy (TES)",
  university_dormitory_application: "University Dormitory Application",
  within_campus_activity_permit: "Within-Campus Activity Permit (Permit B)",
};
type ProcessId = keyof typeof names;
const step = (position: number, title: string, action: string, office_place_id: string | null = null) =>
  ({ position, title, action, office_place_id });
const req = (position: number, kind: "document" | "note", text: string) => ({ position, kind, text });
const processRows = Object.entries(names).map(([id, name]) => ({
  id, name, status: "verified", is_published: true, source: "WVSU test source",
  summary: "Example of the published procedure.",
  before_you_start: "",
  verified_by: "internal-test-verifier",
  process_requirements: [
    req(2, "note", "This policy note is separate from the document checklist."),
    req(1, "document", "Bring the signed application."),
  ],
  process_steps: [
    step(3, "Submit", id === "subject_substitution" ? "Submit the petition to the Office of the Registrar." : "Submit the completed application to the college."),
    step(1, "Prepare", "Complete the first page."),
    step(2, "Sign", id === "leave_of_absence" ? "Ask a parent or guardian to sign the LOA form." : "Sign the completed application."),
  ],
}));
const places = [
  { id: "admin", name: "Administration Building", kind: "building", status: "verified" },
  { id: "registrar-office", name: "Office of the Registrar", kind: "office", status: "verified", parent_id: "admin" },
  { id: "osa-office", name: "Office of Student Affairs", kind: "office", status: "verified", parent_id: "admin" },
  { id: "hidden-office", name: "Private Office", kind: "office", status: "unverified", parent_id: "admin" },
  { id: "inc-room", name: "INC", kind: "room", status: "verified", parent_id: "admin", floor: 1 },
];
const key = "test-public";
type Row = (typeof processRows)[number];
function scenario(overrides: Partial<Record<ProcessId, Partial<Row>>> = {}) {
  const data = processRows.map((row) => ({ ...row, ...overrides[row.id as ProcessId] }));
  const fetcher = vi.fn<typeof fetch>(async (input) => {
    const url = String(input);
    if (url.includes("/rest/v1/processes")) return Response.json(data);
    if (url.includes("/rest/v1/places")) return Response.json(places);
    if (url.includes("/rest/v1/faculty_directory")) return Response.json([]);
    throw new Error("Gemini unavailable");
  });
  const handle = createGuideHandler({ supabaseUrl: "https://example.test", publicKeys: [key], geminiKey: "unused" }, fetcher);
  async function ask(q: string, context?: unknown) {
    const response = await handle(new Request("https://example.test/functions/v1/ai-guide", {
      method: "POST", headers: { apikey: key, "Content-Type": "application/json" },
      body: JSON.stringify({ q, context }),
    }));
    expect(response.status).toBe(200);
    return response.json();
  }
  return { ask, fetcher };
}
const contextOf = (answer: { context: object; process?: { step?: number } }) =>
  ({ ...answer.context, processStep: answer.process?.step });

beforeEach(() => vi.spyOn(console, "info").mockImplementation(() => {}));
afterEach(() => vi.restoreAllMocks());

describe("Phase 4 verified process assistance", () => {
  it.each(Object.entries(names))("opens the verified identity %s", async (id, name) => {
    const { ask, fetcher } = scenario();
    const result = await ask(name);
    expect(result).toMatchObject({ grounded: true, answerMode: "records", evidenceVersion: 1,
      citations: [{ type: "process", id, label: name }], process: { version: 1, id, source: "WVSU test source" } });
    expect(JSON.stringify(result)).not.toContain("internal-test-verifier");
    expect(fetcher.mock.calls).toHaveLength(3);
  });

  it.each([
    ["How do I apply for LOA?", "en", "leave_of_absence"],
    ["Ano po ang mga dokumentong kailangan sa INC?", "tl", "removal_of_incomplete"],
    ["Ano ang kinahanglanon para sa TES?", "hil", "tertiary_education_subsidy"],
    ["Paano mag-apply sang off-campus Permit B?", "hil", "off_campus_activity_permit"],
    ["What are the scholarship requirements?", "en", "institutional_academic_scholarship"],
    ["What does OSA need for within campus activity permit B?", "en", "within_campus_activity_permit"],
  ])("understands multilingual process wording %s", async (question, lang, id) => {
    expect(await scenario().ask(question)).toMatchObject({ lang, process: { id } });
  });

  it("retains LOA across document, signature, submission, duration and availability follow-ups", async () => {
    const { ask } = scenario({ leave_of_absence: {
      source: "Handbook, January 2022",
      process_requirements: [...processRows[2].process_requirements,
        req(3, "note", "Maximum leave stated in the source: one academic year.")],
    } });
    const first = await ask("How do I apply for LOA?");
    expect(first.answer).toContain("Document checklist\n• Bring the signed application.");
    expect(first.answer).toContain("Conditions and notes\n• This policy note");
    expect(first.answer.indexOf("1. Prepare")).toBeLessThan(first.answer.indexOf("2. Sign"));
    expect(first.answer.indexOf("2. Sign")).toBeLessThan(first.answer.indexOf("3. Submit"));
    const signature = await ask("Does my parent need to sign it?", first.context);
    expect(signature.answer).toContain("Ask a parent or guardian to sign");
    const submission = await ask("Where do I submit it?", signature.context);
    expect(submission.answer).toContain("Submit the completed application to the college");
    expect(submission.navigation).toBeUndefined();
    const duration = await ask("What is the maximum duration?", submission.context);
    expect(duration.answer).toMatch(/one academic year.*historical source/is);
    expect((await ask("Is it available right now?", duration.context)).answer).toContain("does not establish");
  });

  it("tracks the step discussed, checks positions and switches explicitly to a new process", async () => {
    const { ask } = scenario();
    const first = await ask("What is the first step for LOA?");
    expect(first).toMatchObject({ answer: expect.stringContaining("1. Prepare"), process: { step: 1 } });
    const second = await ask("What should I do after that?", contextOf(first));
    expect(second).toMatchObject({ answer: expect.stringContaining("2. Sign"), process: { step: 2 } });
    expect(second.context).toEqual(first.context);
    expect((await ask("What is step two?", contextOf(first))).process.step).toBe(2);
    expect((await ask("Next step", { ...first.context, processStep: 999 })).answer).toContain("Which step");
    expect((await ask("What is step 999?", first.context)).process.step).toBeUndefined();
    const switched = await ask("What are the INC requirements?", contextOf(second));
    expect(switched).toMatchObject({ process: { id: "removal_of_incomplete" } });
    expect(switched.process.step).toBeUndefined();
    const location = await ask("Where is room INC?", contextOf(second));
    expect(location.citations).toEqual([expect.objectContaining({ type: "place", id: "inc-room" })]);
    expect(location.process).toBeUndefined();
  });

  it("clarifies Permit B and accepts either a typed choice or the same ordinal sent by a tap", async () => {
    const { ask } = scenario({ within_campus_activity_permit: {
      before_you_start: "The source lists form WVSU-OSA-SOI-02-F01.",
    } });
    const choice = await ask("How do I apply for Permit B?");
    expect(choice).toMatchObject({ context: { choices: true }, processChoices: [
      { id: "off_campus_activity_permit" }, { id: "within_campus_activity_permit" },
    ] });
    const typed = await ask("within campus po", choice.context);
    expect(typed).toMatchObject({ lang: "tl", process: { id: "within_campus_activity_permit" } });
    expect((await ask("2", choice.context)).process.id).toBe("within_campus_activity_permit");
    expect((await ask("What form do I need?", typed.context)).answer).toContain("F01");
    expect((await ask("1", choice.context)).process.id).toBe("off_campus_activity_permit");
    expect((await ask("Which permit, within campus or off campus?")).processChoices).toHaveLength(2);
  });

  it("preserves historical and conflicting deadlines, forms and conditional policy", async () => {
    const { ask } = scenario({
      within_campus_activity_permit: { process_requirements: [
        req(1, "document", "Parent or guardian consent for overnight, holiday, and weekend activities."),
        req(2, "note", "Deadline conflict: poster says 10 working days; formal procedure says 7 working days. Confirm with OSA."),
      ] },
      off_campus_activity_permit: {
        before_you_start: "Confirm the deadline with OSA and check Form F03.",
        process_requirements: [req(1, "note", "Source deadline: 15 working days before the activity. Confirm with OSA.")],
      },
      student_organization_accreditation: {
        before_you_start: "The checklist calls for three complete sets; new organizations do not need F06 or F07.",
        process_requirements: [
          req(1, "note", "September 3, 2026 was the dated AY 2026–2027 deadline."),
          req(2, "note", "F06 and F07 are not required for new organizations."),
        ],
        process_steps: [step(1, "Submit the checklist", "Submit university-based applications to OSA and college-based applications to the college office.")],
      },
      tertiary_education_subsidy: {
        before_you_start: "Check for an active CHED-UniFAST application call. The school submits through the TES Portal.",
        process_requirements: [req(1, "note", "If ranked, submit requested documents such as Certificate of Enrollment and PWD ID if applicable.")],
      },
      institutional_academic_scholarship: {
        source: "Handbook, January 2022",
        process_requirements: [req(1, "note", "Eligibility: regular student with regular load and GPA 1.50 or better.")],
      },
      university_dormitory_application: {
        source: "Handbook, January 2022",
        before_you_start: "Source eligibility uses 2022 terminology, preferably STFAP brackets 1–4.",
      },
      removal_of_incomplete: {
        source: "Handbook, January 2022",
        process_requirements: [
          req(1, "note", "The source requires removal within one calendar year."),
          req(2, "note", "The source does not establish fee amounts."),
        ],
        process_steps: [step(1, "Complete the requirement", "For out-of-schedule exams, obtain Dean approval and pay applicable fees.")],
      },
    });
    const within = await ask("What is the deadline for within-campus Permit B?");
    expect(within.answer).toMatch(/poster says 10 working days.*formal procedure says 7 working days.*confirm.*OSA/i);
    expect((await ask("What documents do I need?", within.context)).answer).toContain("consent for overnight, holiday, and weekend activities");
    expect((await ask("Off-campus Permit B deadline")).answer).toMatch(/15 working days.*confirm.*OSA/i);
    expect((await ask("Off-campus Permit B form")).answer).toContain("F03");
    expect((await ask("Student organization accreditation deadline")).answer).toMatch(/September 3, 2026 was the dated AY 2026–2027 deadline/);
    const newOrg = await ask("Does a new organization need F06 for student organization accreditation?");
    expect(newOrg.answer).toMatch(/three complete sets.*new organizations do not need F06 or F07/);
    const submit = await ask("Where do I submit student organization accreditation?");
    expect(submit.answer).toMatch(/university-based applications to OSA and college-based applications to the college office/);
    const ambiguousOffice = await ask("Take me there", contextOf(submit));
    expect(ambiguousOffice.answer).toContain("Which documented office would you like to locate?");
    expect(ambiguousOffice.navigation).toBeUndefined();
    const active = await ask("Is TES open right now?");
    expect(active.answer).toMatch(/does not establish.*active CHED-UniFAST application call.*school submits.*TES Portal/is);
    expect((await ask("What are TES requirements after ranking?")).answer).toContain("If ranked");
    const enrollment = await ask("Do I need a Certificate of Enrollment?", active.context);
    expect(enrollment.answer).toContain("PWD ID if applicable");
    expect((await ask("Am I eligible for the institutional academic scholarship?")).answer).toMatch(/GPA 1.50.*individual eligibility.*historical source/is);
    expect((await ask("University dormitory application eligibility")).answer).toMatch(/STFAP brackets 1–4.*confirm current policy/is);
    expect((await ask("How much does INC cost?")).answer).toMatch(/does not confirm a current amount.*out-of-schedule exams.*Dean approval.*applicable fees/is);
    expect((await ask("What is the deadline for INC?")).answer).toMatch(/one calendar year.*confirm current policy/is);
  });

  it.each(["TOR", "general enrollment", "student ID", "Certificate of Enrollment"])("has no unsupported %s procedure", async (topic) => {
    const { ask } = scenario();
    const first = await ask("How to apply for LOA");
    const result = await ask("How do I request " + topic + "?", first.context);
    expect(result).toMatchObject({ grounded: false, citations: [], answer: expect.stringContaining("don’t have a verified procedure") });
    expect(result.process).toBeUndefined();
  });

  it("uses only explicit verified office relationships and keeps context for independent navigation", async () => {
    const { ask, fetcher } = scenario({
      leave_of_absence: { process_steps: [
        step(1, "Submit", "Submit the LOA form at the listed office.", "registrar-office"),
        step(2, "Review", "Meet the adviser.", "hidden-office"),
        step(3, "Close", "Confirm with the adviser.", "made-up-office"),
      ] },
    });
    const first = await ask("Where do I submit my subject substitution petition?");
    expect(first.answer).toContain("Office of the Registrar");
    expect(first.navigation).toBeUndefined();
    expect((await ask("Take me there", first.context)).navigation).toBeUndefined();
    const nav = await ask("Take me to the Registrar from Main Gate", first.context);
    expect(nav).toMatchObject({ navigation: { destination: { id: "registrar-office" }, origin: { id: "main-gate" } },
      process: { id: "subject_substitution" } });
    expect((await ask("What should I bring?", nav.context)).process.id).toBe("subject_substitution");
    const linked = await ask("What is step 1 of LOA?");
    expect(linked).toMatchObject({ navigation: { destination: { id: "registrar-office" } }, process: { step: 1 } });
    expect((await ask("Take me there from Main Gate", contextOf(linked))).navigation.origin.id).toBe("main-gate");
    expect((await ask("What is step 2 of LOA?")).navigation).toBeUndefined();
    expect((await ask("What is step 3 of LOA?")).navigation).toBeUndefined();
    expect(fetcher.mock.calls.every(([url]) => !String(url).includes("generateContent"))).toBe(true);
  });

  it("excludes unpublished and unverified processes, including stale choices", async () => {
    const { ask, fetcher } = scenario({
      off_campus_activity_permit: { is_published: false },
      leave_of_absence: { status: "unverified" },
    });
    expect((await ask("LOA")).grounded).toBe(false);
    expect((await ask("Permit B")).processChoices).toBeUndefined();
    expect((await ask("1", { intent: "procedure", choices: true, refs: [
      { type: "process", id: "off_campus_activity_permit" }, { type: "process", id: "within_campus_activity_permit" },
    ] })).grounded).toBe(false);
    const read = String(fetcher.mock.calls.find(([url]) => String(url).includes("/processes?"))?.[0]);
    expect(read).toContain("process_steps(position,title,action,office_place_id)");
    expect(read).toContain("process_requirements(position,kind,text)");
    expect(read).not.toContain("verified_by");
  });
});
