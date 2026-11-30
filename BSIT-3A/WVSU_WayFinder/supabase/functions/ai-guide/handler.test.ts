// @vitest-environment node
import { createGuideHandler, MODEL } from "./handler";
import { clarificationContext, readClarification, readNavigation } from "./logic";

const config = { supabaseUrl: "https://wayfinder.example.test", publicKeys: ["legacy-public", "sb_publishable_new"], geminiKey: "fake-server-key" };
const headers = { apikey: "sb_publishable_new", "Content-Type": "application/json" };
const json = (value: unknown, status = 200, headers?: HeadersInit) => Response.json(value, { status, headers });
const reply = (value: unknown) => json({ candidates: [{ finishReason: "STOP", content: { parts: [{ text: JSON.stringify(value) }] } }] });
const post = (q: string, lang?: string, context?: unknown) => new Request("https://app.example.test", {
  method: "POST", headers, body: JSON.stringify({ q, lang, context }),
});

const places = [
  { id: "admin", name: "Administration Building", kind: "building", status: "verified" },
  { id: "registrar", name: "Registrar", kind: "office", parent_id: "admin", floor: 1, status: "verified" },
  { id: "records-a", name: "Records Office", kind: "office", parent_id: "admin", floor: 2, status: "verified" },
  { id: "records-b", name: "Records Office", kind: "office", floor: 3, status: "verified" },
  { id: "room-no", name: "Private draft room", kind: "room", room_code: "CB999", status: "unverified" },
];
function groundedReply(init?: RequestInit) {
  const payload = JSON.parse(String(init?.body));
  const { sources } = JSON.parse(payload.contents[0].parts[0].text);
  return reply({ refs: ["1"], answer: [sources[0].answerOptions.at(-1)] });
}

function fixture(model: (init?: RequestInit) => Response | Promise<Response> = groundedReply, campus: Record<string, unknown>[] = places) {
  return vi.fn(async (input: RequestInfo | URL, init?: RequestInit): Promise<Response> => {
    const url = String(input);
    if (url.includes("/places?")) return json(campus);
    if (url.includes("/faculty_directory?")) return json([
      { id: "faculty-1", full_name: "Ada Dela Cruz", position_title: "Instructor", office_id: "registrar", status: "verified", verified_by: "REDACT_ME" },
      { id: "faculty-2", full_name: "Hidden Dela Cruz", status: "demo" },
    ]);
    if (url.includes("/processes?")) return json([
      { id: "proc-transcript", name: "Transcript request", status: "verified", is_published: true,
        process_steps: [{ position: 2, title: "Claim", action: "Bring the receipt." }, { position: 1, title: "Apply", action: "Visit the Registrar." }],
        process_requirements: [{ position: 1, text: "Official receipt" }] },
      { id: "draft", name: "Private draft process", status: "verified", is_published: false },
    ]);
    return model(init);
  });
}

function useProviderClock() {
  vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout", "performance"] });
  // Native AbortSignal timeout timers are not driven by Vitest's fake clock.
  vi.spyOn(AbortSignal, "timeout").mockImplementation((ms) => {
    const controller = new AbortController();
    setTimeout(() => controller.abort(new DOMException("Timeout", "TimeoutError")), ms);
    return controller.signal;
  });
}

const lastTiming = () => JSON.parse(vi.mocked(console.info).mock.calls.at(-1)![0]);

describe("AI Guide Edge handler", () => {
  beforeEach(() => { vi.spyOn(console, "info").mockImplementation(() => {}); });
  afterEach(() => { vi.useRealTimers(); vi.restoreAllMocks(); });

  it.each([true, false])("handles the Hometel follow-up without Gemini (same building: %s)", async (sameBuilding) => {
    const campus = [...places,
      { id: "cict", kind: "building", name: "CICT Building", status: "verified" },
      { id: "ict-301", kind: "room", name: "LABORATORY ROOM 301", room_code: "ICT301", floor: 3, parent_id: "cict", status: "verified" },
      { id: "hometel", kind: "building", name: "Hometel (Student Center)", short_name: "Hometel", status: "verified" },
      { id: "hometel-office", kind: "office", name: "Hometel Office", short_name: "Hometel", parent_id: sameBuilding ? "hometel" : "admin", status: "verified" },
    ];
    const provider = vi.fn(() => json({}, 503));
    let time = 0;
    const handle = createGuideHandler(config, fixture(provider, campus), () => time);
    const ask = async (q: string, previous?: { clarification?: unknown; navigation?: unknown; context?: object }) => {
      const choice = readClarification(previous?.clarification);
      const nav = readNavigation(previous?.navigation);
      const context = previous && { ...previous.context,
        ...(choice && { clarification: clarificationContext(choice) }),
        ...(nav && { navigation: { destination: nav.destination, origin: nav.origin } }),
      };
      return (await handle(post(q, undefined, context))).json();
    };
    const found = await ask("Where is ICT301?");
    expect(found.answer).toContain("Laboratory Room 301");
    expect(found.citations[0].label).toBe("LABORATORY ROOM 301");
    const start = await ask("How do I get there?", found);
    const gate = await ask("From Main Gate.", start);
    const hometel = await ask("What about from Hometel?", gate);
    if (sameBuilding) {
      expect(hometel.clarification).toBeUndefined();
      expect(hometel.navigation.origin.id).toBe("hometel");
    } else {
      expect(hometel.answer).toContain("Which starting location did you mean?");
      expect(hometel.clarification).toMatchObject({ target: "origin", destination: { id: "ict-301" },
        options: [{ ref: { id: "hometel" } }, { ref: { id: "hometel-office" } }] });
      expect(hometel.context).toEqual({ intent: "location", choices: false, refs: [{ type: "place", id: "ict-301" }] });
      expect((await ask("Take me to Registrar from Main Gate", hometel)).navigation).toMatchObject({
        destination: { id: "registrar" }, origin: { id: "main-gate" },
      });
      expect((await ask("1", hometel)).navigation.origin.id).toBe("hometel");
    }
    const selected = await ask("The Hometel (Student Center)", hometel);
    expect(selected).toMatchObject({ answerMode: "records", navigation: {
      destination: { id: "ict-301" }, origin: { id: "hometel" },
    } });
    expect(selected.fallbackReason).toBeUndefined();
    if (!sameBuilding) {
      campus.splice(campus.findIndex(({ id }) => id === "hometel"), 1);
      time += 31000;
      const expired = await ask("1", hometel);
      expect(expired.answer).toContain("records for those choices changed");
      expect(expired.navigation).toMatchObject({ destination: { id: "ict-301" }, actions: expect.arrayContaining(["choose_start"]) });
      expect(expired.navigation.origin).toBeUndefined();
    }
    expect(provider).not.toHaveBeenCalled();
  });

  it("retains an explicit origin through a destination choice", async () => {
    const handle = createGuideHandler(config, fixture());
    const answer = await (await handle(post("Walk to Records Office from Main Gate"))).json();
    const pending = readClarification(answer.clarification)!;
    expect(pending).toMatchObject({ target: "destination", origin: { kind: "map", id: "main-gate" } });
    const chosen = await (await handle(post("The Records Office (Administration Building)", undefined,
      { ...answer.context, clarification: clarificationContext(pending) }))).json();
    expect(chosen.navigation).toMatchObject({ destination: { id: "records-a" }, origin: { id: "main-gate" } });
    const forged = readClarification({ ...answer.clarification, options: [
      answer.clarification.options[0], { ref: { kind: "map", id: "invented" }, label: "Invented gate" },
    ] });
    expect(forged).toBeUndefined();
  });

  it("resolves multilingual directions, keeps the exact destination through origin changes, and works during a provider outage", async () => {
    const provider = vi.fn(() => json({}, 503));
    const campus = [...places,
      { id: "bldg-cict-building", kind: "building", name: "CICT Building", short_name: "CICT", status: "verified" },
      { id: "bldg-hometel", kind: "building", name: "Hometel", status: "verified" },
      { id: "college-cict", kind: "college", name: "College of Information and Communications Technology", short_name: "CICT", status: "verified" },
      { id: "room-cict-building-f3-ict301", kind: "room", name: "ICT 301", room_code: "ICT301", floor: 3,
        parent_id: "bldg-cict-building", status: "verified" },
    ];
    const handle = createGuideHandler(config, fixture(provider, campus));
    const ask = async (q: string, context?: unknown) => (await handle(post(q, undefined, context))).json();
    const next = (answer: { context: object; navigation: { destination: unknown; origin?: unknown } }) => ({
      ...answer.context, navigation: { destination: answer.navigation.destination, origin: answer.navigation.origin },
    });
    const location = await ask("Where is ICT301?");
    const destination = { kind: "place", id: "room-cict-building-f3-ict301" };
    expect(location.navigation).toMatchObject({ destination, buildingId: "bldg-cict-building", roomCode: "ICT301", floor: 3 });
    expect(Object.keys(location.context).sort()).toEqual(["choices", "intent", "refs"]);
    const walk = await ask("How do I get there?", next(location));
    expect(walk.navigation.actions).toEqual(["details", "choose_start", "current_location", "floor_plan"]);
    const gate = await ask("From Main Gate.", next(walk));
    expect(gate.navigation).toMatchObject({ destination, origin: { kind: "map", id: "main-gate" }, originLabel: "Main Gate" });
    expect(gate.citations).toHaveLength(1);
    const hometel = await ask("What about from Hometel?", next(gate));
    expect(hometel.navigation).toMatchObject({ destination, origin: { kind: "place", id: "bldg-hometel" } });
    expect(hometel.navigation.actions).toContain("change_start");
    const metrics = await ask("How far is it?", next(hometel));
    expect(metrics.navigation.origin.id).toBe("bldg-hometel");
    expect(metrics.answer).toContain("The map calculates distance");
    expect(metrics.answer).not.toMatch(/\d+ (m|min)/);
    const current = await ask("How do I get there from my current location?", next(gate));
    expect(current.navigation.origin).toEqual({ kind: "current" });
    expect(current.navigation.actions).not.toContain("directions");
    expect((await ask("From my chosen starting point", next(current))).navigation.origin).toEqual({ kind: "selected" });
    expect(await ask("How do I get from Main Gate to ICT301?")).toMatchObject({ navigation: gate.navigation });
    expect(await ask("Paano pumunta sa Registrar mula sa Main Gate?", next(hometel))).toMatchObject({
      lang: "tl", navigation: { destination: { id: "registrar" }, buildingId: "admin", indoorKind: "office", origin: { id: "main-gate" } },
    });
    expect(await ask("Paano magkadto sa Registrar halin sa CICT?")).toMatchObject({ lang: "hil",
      navigation: { destination: { id: "registrar" }, origin: { id: "bldg-cict-building" } } });
    expect(await ask("Diin dampi ang ICT301?")).toMatchObject({ lang: "hil", navigation: { destination } });
    const college = await ask("Take me to the College of Information and Communications Technology");
    expect(college.citations).toMatchObject([{ id: "college-cict" }]);
    expect(college.navigation).toBeUndefined();
    expect(await ask("Take me to ICT302")).toMatchObject({ grounded: false, citations: [] });
    expect((await ask("Take me there", { ...location.context, navigation: { destination: { kind: "map", id: "fake-gate" } } })).navigation).toBeUndefined();
    expect((await ask("Take me to Records Office")).context.choices).toBe(true);
    expect((await ask("Take me to ICT301 from Nowhere")).answer).toMatch(/couldn’t confirm that starting location/);
    const mapOnly = await ask("Where is Main Gate?");
    expect(mapOnly).toMatchObject({ grounded: false, citations: [], context: { refs: [] }, navigation: { destination: { kind: "map", id: "main-gate" } } });
    expect((await ask("Take me there", next(mapOnly))).navigation.destination.id).toBe("main-gate");
    expect(provider).not.toHaveBeenCalled();
    expect(await ask("How do I request a transcript?")).toMatchObject({ fallbackReason: "provider_unavailable", grounded: true });
    expect(provider).toHaveBeenCalledOnce();
  });

  it("rejects unapproved navigation values and never forwards model actions", async () => {
    const valid = { version: 1, destination: { kind: "map", id: "main-gate" }, destinationLabel: "Main Gate", actions: ["details"] };
    expect(readNavigation(valid)).toEqual(valid);
    for (const invalid of [
      { ...valid, destination: { kind: "map", id: "invented" } },
      { ...valid, destination: { kind: "place", id: "https://elsewhere.example/" } },
      { ...valid, actions: ["directions"] },
      { ...valid, actions: ["execute"] },
      { ...valid, url: "https://elsewhere.example/" },
      { ...valid, origin: { kind: "current", lng: 122.56 } },
    ]) expect(readNavigation(invalid)).toBeUndefined();
    const handle = createGuideHandler(config, fixture(() => reply({
      refs: ["987"], answer: ["An invented source"], navigation: valid,
    })));
    expect(await (await handle(post("How do I request a transcript?"))).json()).toMatchObject({ fallbackReason: "invalid_output" });
    expect((await (await handle(post("How do I request a transcript?"))).json()).navigation).toBeUndefined();
    expect(await (await handle(post("Directions from 10.713, 122.56 to Registrar"))).json()).toEqual({ error: "private_question" });
  });

  it("distinguishes academic colleges from their mapped buildings and scopes duplicate room numbers by verified parent IDs", async () => {
    const campus = [
      ...places,
      { id: "cict", kind: "college", name: "College of Information and Communications Technology", short_name: "CICT", status: "verified" },
      { id: "bldg-cict-building", kind: "building", name: "CICT Building", short_name: "CICT",
        aka: ["College of Information and Communications Technology"], lat: 10.7, lng: 122.5, status: "verified" },
      { id: "bldg-nab", kind: "building", name: "New Academic Building", short_name: "NAB", lat: 10.8, lng: 122.6, status: "verified" },
      { id: "bldg-nursing", kind: "building", name: "College of Nursing Building", short_name: "Nursing", status: "verified" },
      { id: "ict-lab", kind: "room", name: "LABORATORY ROOM 301", room_code: "ICT301", room_label: "ICT 301", floor: 3,
        parent_id: "bldg-cict-building", status: "verified" },
      { id: "nab-301", kind: "room", name: "Seminar Room", room_code: "NAB301", room_label: "NAB 301", floor: 3, parent_id: "bldg-nab", status: "verified" },
      { id: "nab-777", kind: "room", name: "Study Room", room_label: "NAB 777", floor: 7, parent_id: "bldg-nab", status: "verified" },
      { id: "nursing-301", kind: "room", name: "Room 301", floor: 3, parent_id: "bldg-nursing", status: "verified" },
      { id: "nursing-302", kind: "room", name: "Room 302", floor: 3, parent_id: "bldg-nursing", status: "verified" },
      { id: "draft-lab", kind: "room", name: "Room 301", parent_id: "bldg-cict-building", status: "unverified" },
      { id: "office-cict", kind: "office", name: "Records Office", parent_id: "bldg-cict-building", status: "verified" },
      { id: "office-nab", kind: "office", name: "Records Office", parent_id: "bldg-nab", status: "verified" },
    ];
    const fetcher = fixture(undefined, campus);
    const handle = createGuideHandler(config, fetcher);
    const ask = async (q: string, context?: unknown) => (await handle(post(q, undefined, context))).json();
    const building = await ask("Where is the CICT building?");
    expect(building).toMatchObject({ citations: [{ id: "bldg-cict-building" }], context: { choices: false }, answerMode: "records" });
    expect(await ask("Diin ang CICT nga bilding?")).toMatchObject({ lang: "hil", citations: [{ id: "bldg-cict-building" }] });
    expect(await ask("Where is the CICT college?", building.context)).toMatchObject({ citations: [{ id: "cict" }] });
    const room = await ask("Where is room 301?", building.context);
    expect(room).toMatchObject({ answer: expect.stringContaining("floor 3"),
      citations: [{ id: "ict-lab", location: "CICT Building", floor: 3 }], context: { choices: false } });
    expect(await ask("Room 301", { ...building.context, lang: "hil" })).toMatchObject({ lang: "hil", citations: [{ id: "ict-lab" }] });
    expect(await ask("Where is 301?", building.context)).toMatchObject({ citations: [{ id: "ict-lab" }] });
    const ambiguous = await ask("Where is room 301?");
    expect(ambiguous.context.choices).toBe(true);
    expect(ambiguous.citations.map(({ id }: { id: string }) => id).sort()).toEqual(["ict-lab", "nab-301", "nursing-301"]);
    expect(await ask("Where is NAB301?", room.context)).toMatchObject({ citations: [{ id: "nab-301" }] });
    expect(await ask("Where is room 777?", room.context)).toMatchObject({ citations: [{ id: "nab-777" }] });
    expect(await ask("Where is ICT301 in CICT Building?")).toMatchObject({ citations: [{ id: "ict-lab" }] });
    expect(await ask("Where is ICT302?", room.context)).toMatchObject({ grounded: false, citations: [] });
    expect(await ask("Where is room 301 in NAB?", room.context)).toMatchObject({ citations: [{ id: "nab-301" }] });
    expect(await ask("Where in NAB is room 301?", room.context)).toMatchObject({ citations: [{ id: "nab-301" }] });
    expect(await ask("Saan ang silid na 301?", room.context)).toMatchObject({ lang: "tl", citations: [{ id: "ict-lab" }] });
    expect(await ask("Where is room 302?", room.context)).toMatchObject({ citations: [{ id: "nursing-302" }] });
    expect(await ask("Where is the New Academic Building?", room.context)).toMatchObject({ citations: [{ id: "bldg-nab" }] });
    expect(await ask("Where is the Records Office?", room.context)).toMatchObject({ citations: [{ id: "office-cict" }] });
    expect(await ask("Where is the Records Office in NAB?", room.context)).toMatchObject({ citations: [{ id: "office-nab" }] });
    expect(await ask("Who is the dean of CICT?", building.context)).toMatchObject({ grounded: false, citations: [] });
  });

  it("keeps academic affiliation separate from a missing physical office and respects empty process data", async () => {
    const campus = [{ id: "cict", kind: "college", name: "College of ICT", short_name: "CICT", status: "verified" }];
    const campusFetch = fixture(undefined, campus);
    const fetcher: typeof fetch = async (input, init) => {
      if (String(input).includes("/faculty_directory?")) return json([
        { id: "person", full_name: "Alex Santos", position_title: "Professor", college_id: "cict", office_id: null, status: "verified" },
      ]);
      if (String(input).includes("/processes?")) return json([]);
      return campusFetch(input, init);
    };
    const handle = createGuideHandler(config, fetcher);
    const identity = await (await handle(post("Who is Alex Santos from CICT?"))).json();
    expect(identity).toMatchObject({ citations: [{ id: "person" }], answer: expect.stringContaining("Professor") });
    for (const question of ["Where is their office?", "Where is Alex Santos?", "How do I request a transcript?"]) {
      expect(await (await handle(post(question, undefined, identity.context))).json()).toMatchObject({ grounded: false, citations: [] });
    }
  });

  it.each([
    ["Sa diin ang registrar?", "ang sa admin building", "ano nga floor?", "hil", "andana nga 1"],
    ["Where is the Registrar?", "the one in Admin Building", "Which floor is it on?", "en", "floor 1"],
    ["Nasaan ang Registrar?", "yung nasa Admin Building", "Anong palapag po?", "tl", "palapag na 1"],
  ])("keeps the office and language across clarification after %s", async (first, choice, floor, lang, floorText) => {
    const campus = [
      ...places,
      { id: "medicine", name: "College of Medicine", short_name: "COM", kind: "college", status: "verified" },
      { id: "medicine-registrar", name: "College of Medicine Registrar", short_name: "Registrar", kind: "office",
        parent_id: "medicine", floor: 3, status: "verified" },
    ];
    const handle = createGuideHandler(config, fixture(undefined, campus));
    const ask = async (q: string, context?: unknown, manual?: string) => (await handle(post(q, manual, context))).json();
    const firstAnswer = await ask(first);
    expect(firstAnswer).toMatchObject({ lang, context: { choices: true }, evidenceVersion: 1 });
    expect(Object.keys(firstAnswer.context).sort()).toEqual(["choices", "intent", "refs"]);
    expect(firstAnswer.citations.map(({id}: {id: string}) => id)).toEqual(expect.arrayContaining(["registrar", "medicine-registrar"]));
    const selected = await ask(choice, { ...firstAnswer.context, lang });
    expect(selected).toMatchObject({ lang, citations: [{ id: "registrar" }], context: { choices: false, refs: [{ id: "registrar" }] } });
    const selectedContext = { ...selected.context, lang };
    expect(await ask(floor, selectedContext)).toMatchObject({ lang, answer: expect.stringContaining(floorText), citations: [{ id: "registrar" }] });
    expect(await ask("the one in COM", firstAnswer.context)).toMatchObject({ citations: [{ id: "medicine-registrar" }] });
    expect(await ask("Where is the Administration Building?", firstAnswer.context)).toMatchObject({ lang: "en", citations: [{ id: "admin" }] });
    expect(await ask("Sa diin ang Administration Building?", firstAnswer.context)).toMatchObject({ lang: "hil", citations: [{ id: "admin" }] });
    expect(await ask("Administration Building", firstAnswer.context)).toMatchObject({ citations: [{ id: "admin" }] });
    expect(await ask("the one in an unknown building", { ...firstAnswer.context, lang })).toMatchObject({ lang, context: { choices: true } });
    expect(await ask("Saan ito?", selectedContext)).toMatchObject({ lang: "tl", citations: [{ id: "registrar" }] });
    expect(await ask("Answer in English please", selectedContext)).toMatchObject({ lang: "en", citations: [{ id: "registrar" }] });
    expect(await ask("ano nga floor, in English", selectedContext, "hil")).toMatchObject({ lang: "hil", citations: [{ id: "registrar" }] });
  });

  it("grounds location follow-ups and ordinal clarification against current records", async () => {
    const fetcher = fixture();
    const handle = createGuideHandler(config, fetcher);
    const ask = async (q: string, ctx?: unknown) => (await handle(post(q, undefined, ctx))).json();
    const start = await ask("Where is the Registrar?");
    const followup = await ask("What floor is it on?", start.context);
    expect(followup).toMatchObject({ answer: expect.stringContaining("floor 1"), citations: [{ id: "registrar" }], evidenceVersion: 1 });
    const choices = await ask("Where is the Records Office?");
    expect(choices.context).toMatchObject({ choices: true, refs: [{ id: "records-a" }, { id: "records-b" }] });
    expect(await ask("the one in Administration Building", choices.context)).toMatchObject({
      citations: [{ id: "records-a" }], context: { choices: false },
    });
    expect(await ask("the second one", choices.context)).toMatchObject({ citations: [{ id: "records-b" }] });
    expect(await ask("the one on floor 2", choices.context)).toMatchObject({ citations: [{ id: "records-a" }] });
    for (const id of ["made-up", "room-no"]) {
      const invalid = { ...choices.context, refs: [{ type: "place", id }, { type: "place", id: "records-b" }] };
      expect(await ask("the first one", invalid)).toMatchObject({ grounded: false, citations: [] });
    }
    expect(await ask("Where is it?", { ...start.context, previousAnswer: "Open at midnight" })).toMatchObject({ grounded: false });
    expect(await ask("Where is CB 999?", start.context)).toMatchObject({ grounded: false });
    expect(fetcher).toHaveBeenCalledTimes(3);
  });

  it("applies provider fallback on a contextual process question without sending chat history", async () => {
    const fetcher = fixture((init) => {
      const body = JSON.parse(String(init?.body));
      const context = JSON.parse(body.contents[0].parts[0].text);
      if (context.question === "What do I need?") {
        return json({}, 503);
      }
      return groundedReply(init);
    });
    const handle = createGuideHandler(config, fetcher);
    const first = await (await handle(post("How do I request a transcript?", "en"))).json();
    const next = await (await handle(post("What do I need?", "en", first.context))).json();
    expect(next).toMatchObject({ answer: expect.stringContaining("Official receipt"), answerMode: "records",
      fallbackReason: "provider_unavailable", evidenceVersion: 1, citations: [{ id: "proc-transcript" }] });
    expect(fetcher.mock.calls.filter(([url]) => String(url).includes("generateContent"))).toHaveLength(2);
    const request = String(fetcher.mock.calls.at(-1)?.[1]?.body);
    expect(request).not.toContain("How do I request a transcript?");
    expect(JSON.parse(JSON.parse(request).contents[0].parts[0].text)).toMatchObject({
      question: "What do I need?", language: "en", sources: [{ label: "Transcript request" }],
    });
  });

  it("reads public fields using the public role and selects grounded evidence in the requested language", async () => {
    const fetcher = fixture();
    const handle = createGuideHandler({ ...config, edgeRegion: "ap-southeast-1", denoVersion: "2.1.4" }, fetcher);
    const response = await handle(post("Diin ang Registrer?", "hil"));
    const answer = await response.json();
    expect(response.status).toBe(200);
    expect(answer).toMatchObject({ evidenceVersion: 1, grounded: true, lang: "hil", answerMode: "ai",
      citations: [{ id: "registrar", label: "Registrar" }] });
    expect(answer.answer).toBe("Makita mo ang Registrar sa Administration Building, sa andana nga 1.");
    const calls = fetcher.mock.calls;
    const sourceCalls = calls.slice(0, 3);
    expect(sourceCalls.every(([url, init]) => String(url).includes("status=eq.verified") &&
      new Headers(init?.headers).get("apikey") === "legacy-public")).toBe(true);
    expect(sourceCalls.some(([url]) => String(url).includes("is_published=eq.true"))).toBe(true);
    expect(sourceCalls.some(([url]) => /verified_by|official_email|service_role/.test(String(url)))).toBe(false);
    const [url, init] = calls[3];
    expect(url).toBe(`https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`);
    expect(url).not.toContain(config.geminiKey);
    expect(init).toMatchObject({ method: "POST", redirect: "error" });
    expect(new Headers(init?.headers).get("x-goog-api-key")).toBe(config.geminiKey);
    expect(String(init?.body)).not.toMatch(/REDACT_ME|Private draft|Hidden Dela Cruz/);
    const payload = JSON.parse(String(init?.body));
    const context = JSON.parse(payload.contents[0].parts[0].text);
    expect(payload.generationConfig).toEqual({
      thinkingConfig: { thinkingLevel: "MINIMAL" }, maxOutputTokens: 384, responseMimeType: "application/json",
      responseJsonSchema: {
        type: "object", required: ["refs", "answer"], additionalProperties: false,
        properties: {
          refs: { type: "array", maxItems: 3, items: { type: "string", enum: context.sources.map((source: { ref: string }) => source.ref) } },
          answer: { type: "array", maxItems: 3, items: { type: "string" } },
        },
      },
    });
    expect(lastTiming()).toMatchObject({
      diagnostics_revision: "gemini-phases-v1", edge_region: "ap-southeast-1", deno_version: "2.1.4",
      gemini_stage: "complete", upstream_http_status: 200, finish_reason: "STOP", provider_error_code: null,
      gemini_request_bytes: new TextEncoder().encode(String(init?.body)).byteLength,
      candidate_record_count: context.sources.length, gemini_deadline_expired: false,
      gemini_config: { endpoint: url, model: MODEL, method: "POST", redirect: "error", timeout_ms: 30_000,
        thinking_level: "MINIMAL", max_output_tokens: 384, response_mime_type: "application/json",
        output_schema: "refs_and_answer", max_refs: 3 },
    });
    expect(JSON.stringify(lastTiming())).not.toMatch(/fake-server-key|sb_publishable_new|Diin ang Registrer|Administration Building/);
  });

  it("joins public faculty office records and renders published requirements and ordered steps", async () => {
    const fetcher = fixture();
    const handle = createGuideHandler(config, fetcher);
    const faculty = await (await handle(post("Saan ang opisina ni Ada Dela Cruz?", "tl"))).json();
    expect(faculty.answer).toContain("opisina ni Ada Dela Cruz ay Registrar, sa Administration Building");
    expect(faculty.answerMode).toBe("records");
    expect(faculty.citations[0].type).toBe("faculty");
    const process = await (await handle(post("How do I request a transcript?"))).json();
    expect(process.citations[0].type).toBe("process");
    expect(process.answer.indexOf("1. Apply")).toBeLessThan(process.answer.indexOf("2. Claim"));
    const requirements = await (await handle(post("What are the transcript requirements?"))).json();
    expect(requirements.answer).toContain("Official receipt");
    expect(fetcher.mock.calls.filter(([url]) => String(url).includes("/rest/v1/"))).toHaveLength(3);
  });

  it("does not call Gemini for missing evidence and fails closed on bad refs", async () => {
    const fetcher = fixture(() => reply({ refs: ["99"], answer: ["Invented hours"] }));
    const handle = createGuideHandler(config, fetcher);
    const unknown = await (await handle(post("Where is CB 999?"))).json();
    expect(unknown.grounded).toBe(false);
    expect(fetcher).toHaveBeenCalledTimes(3);
    expect(JSON.parse(vi.mocked(console.info).mock.calls[0][0])).toEqual({
      event: "ai_guide_timing", outcome: "insufficient_evidence",
      source_retrieval_ms: expect.any(Number), gemini_ms: null, answer_mode: "records",
    });
    const untrusted = await (await handle(post("Registrar"))).json();
    expect(untrusted).toMatchObject({ grounded: true, evidenceVersion: 1, answerMode: "records", fallbackReason: "invalid_output" });
    expect(untrusted.answer).not.toContain("Invented hours");
  });

  it("detects code switching without Gemini on exact locations and preserves Phase 1 language overrides", async () => {
    const fetcher = fixture();
    const handle = createGuideHandler(config, fetcher);
    const automatic = await (await handle(post("Can you tell me diin ang Registrar?"))).json();
    expect(automatic).toMatchObject({ lang: "hil", evidenceVersion: 1, grounded: true, answerMode: "records" });
    const manual = await (await handle(post("Can you tell me diin ang Registrar?", "en"))).json();
    expect(manual).toMatchObject({ lang: "en", evidenceVersion: 1, grounded: true, answerMode: "records",
      answer: "Registrar is in Administration Building, on floor 1.", citations: [{ type: "place", id: "registrar", label: "Registrar" }],
    });
    expect(fetcher).toHaveBeenCalledTimes(3);
  });

  it("uses only the database when the provider key is missing", async () => {
    const fetcher = fixture();
    const response = await createGuideHandler({ ...config, geminiKey: "" }, fetcher)(post("Registrar", "en"));
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ fallbackReason: "provider_unavailable", grounded: true });
    expect(fetcher).toHaveBeenCalledTimes(3);
  });

  it("rejects bad requests and exposes retry headers without disclosing provider details", async () => {
    const fetcher = fixture(() => json({ error: { status: "RESOURCE_EXHAUSTED", message: config.geminiKey,
      details: [{ answer: "secret-provider-details" }] } }, 429, { "Retry-After": "15" }));
    const handle = createGuideHandler(config, fetcher);
    expect((await handle(new Request("https://app.example.test", { method: "OPTIONS" }))).status).toBe(204);
    expect((await handle(new Request("https://app.example.test", { method: "POST" }))).status).toBe(401);
    expect((await handle(post("who", "es"))).status).toBe(400);
    expect((await handle(post("x".repeat(501)))).status).toBe(400);
    expect(await (await handle(post("Look up student@example.test"))).json()).toEqual({ error: "private_question" });
    expect((await handle(post("x".repeat(4100)))).status).toBe(413);
    expect(fetcher).not.toHaveBeenCalled();
    const limited = await handle(post("Registrar"));
    expect(limited.status).toBe(200);
    expect(limited.headers.get("Retry-After")).toBe("15");
    expect(limited.headers.get("Access-Control-Expose-Headers")).toBe("Retry-After");
    expect(await limited.json()).toMatchObject({ fallbackReason: "rate_limited", answerMode: "records", grounded: true });
    expect(lastTiming()).toMatchObject({
      outcome: "rate_limited", gemini_stage: "error_body", upstream_http_status: 429,
      provider_error_code: "RESOURCE_EXHAUSTED", gemini_body_ms: expect.any(Number), finish_reason: null,
    });
    expect(JSON.stringify(lastTiming())).not.toMatch(/fake-server-key|secret-provider-details/);
    expect((await handle(post("Registrar"))).status).toBe(200);
    expect(fetcher.mock.calls.filter(([url]) => String(url).includes(":generateContent"))).toHaveLength(1);
  });

  it("limits concurrency, releases provider slots, and caps requests per minute", async () => {
    let complete!: (response: Response) => void;
    const pending = new Promise<Response>((resolve) => { complete = resolve; });
    let calls = 0;
    const fetcher = fixture((init) => ++calls <= 2 ? pending.then((r) => r.clone()) : groundedReply(init));
    const handle = createGuideHandler(config, fetcher, () => 1_000_000);
    const first = handle(post("Registrar")), second = handle(post("Registrar"));
    await vi.waitFor(() => expect(calls).toBe(2));
    expect(await (await handle(post("Registrar"))).json()).toMatchObject({ fallbackReason: "rate_limited" });
    complete(reply({ refs: ["1"], answer: ["You’ll find Registrar in Administration Building, on floor 1."] }));
    expect((await first).status).toBe(200);
    expect((await second).status).toBe(200);
    for (let i = 0; i < 4; i++) expect((await handle(post("Registrar"))).status).toBe(200);
    expect((await handle(post("Registrar"))).headers.get("Retry-After")).toBe("60");
    for (let i = 0; i < 12; i++) expect((await handle(post("Registrar"))).status).toBe(200);
    expect((await handle(post("Registrar"))).status).toBe(429);
    expect(calls).toBe(6);
  });

  it("distinguishes unavailable source data and provider timeouts from insufficient evidence", async () => {
    const failingSources = vi.fn<typeof fetch>(async () => json({}, 503));
    const sourceFailure = await createGuideHandler(config, failingSources)(post("Registrar"));
    expect(sourceFailure.status).toBe(503);
    expect(await sourceFailure.json()).toEqual({ error: "sources_unavailable" });
    const timeout = fixture(() => { throw new DOMException("test timeout", "TimeoutError"); });
    const providerFailure = await createGuideHandler(config, timeout)(post("Registrar"));
    expect(providerFailure.status).toBe(200);
    expect(await providerFailure.json()).toMatchObject({ fallbackReason: "provider_timeout", grounded: true });
  });

  it("accepts a slow Gemini response, aborts at 30 seconds, and logs only safe timings", async () => {
    useProviderClock();
    let calls = 0;
    const fetcher = fixture((init) => new Promise((resolve, reject) => {
      init!.signal!.addEventListener("abort", () => reject(init!.signal!.reason), { once: true });
      if (++calls === 1) setTimeout(() => {
        const body = new ReadableStream({
          start(controller) {
            setTimeout(async () => {
              controller.enqueue(new Uint8Array(await groundedReply(init).arrayBuffer()));
              controller.close();
            }, 40);
          },
        });
        resolve(new Response(body));
      }, 11_300);
    }));
    const handle = createGuideHandler(config, fetcher);
    const slow = handle(post("Registrar"));
    await vi.advanceTimersByTimeAsync(11_340);
    expect(await (await slow).json()).toMatchObject({ grounded: true, citations: [{ id: "registrar" }] });
    const timing = vi.mocked(console.info);
    expect(JSON.parse(timing.mock.calls[0][0])).toMatchObject({
      event: "ai_guide_timing", outcome: "answered", source_retrieval_ms: expect.any(Number), gemini_ms: 11_340,
      gemini_headers_ms: 11_300, gemini_body_ms: 40, upstream_http_status: 200, gemini_stage: "complete",
    });

    const stalled = handle(post("Registrar"));
    await vi.advanceTimersByTimeAsync(29_999);
    expect(fetcher.mock.calls.at(-1)?.[1]?.signal?.aborted).toBe(false);
    await vi.advanceTimersByTimeAsync(1);
    const timedOut = await stalled;
    expect(timedOut.status).toBe(200);
    expect(await timedOut.json()).toMatchObject({ fallbackReason: "provider_timeout", answerMode: "records" });
    expect(JSON.parse(timing.mock.calls[1][0])).toMatchObject({
      event: "ai_guide_timing", outcome: "provider_timeout", source_retrieval_ms: expect.any(Number), gemini_ms: 30_000,
      gemini_headers_ms: null, gemini_body_ms: null, upstream_http_status: null,
      gemini_stage: "headers", gemini_deadline_expired: true, gemini_transport_error: "TimeoutError",
    });
  });

  it("identifies a body read that stalls after Gemini sends headers", async () => {
    useProviderClock();
    const fetcher = fixture((init) => new Promise((resolve) => setTimeout(() => {
      const body = new ReadableStream({
        start(controller) {
          controller.enqueue(new TextEncoder().encode('{"candidates":'));
          init!.signal!.addEventListener("abort", () => controller.error(init!.signal!.reason), { once: true });
        },
      });
      resolve(new Response(body));
    }, 20)));
    const pending = createGuideHandler(config, fetcher)(post("Registrar"));
    await vi.advanceTimersByTimeAsync(30_000);
    const response = await pending;
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ fallbackReason: "provider_timeout", grounded: true });
    expect(lastTiming()).toMatchObject({
      outcome: "provider_timeout", gemini_stage: "body", gemini_ms: 30_000,
      gemini_headers_ms: 20, gemini_body_ms: 29_980, upstream_http_status: 200,
      gemini_deadline_expired: true, gemini_transport_error: "TimeoutError", finish_reason: null,
    });
  });

  it("starts cooldown at the upstream 429 headers and bounds a stalled error body", async () => {
    useProviderClock();
    const cancel = vi.fn();
    const fetcher = fixture(() => new Response(new ReadableStream({ cancel }), {
      status: 429, headers: { "Retry-After": "15" },
    }));
    const handle = createGuideHandler(config, fetcher);
    const pending = handle(post("Registrar"));
    await vi.advanceTimersByTimeAsync(0);
    expect(await (await handle(post("Registrar"))).json()).toMatchObject({ fallbackReason: "rate_limited" });
    expect(fetcher.mock.calls.filter(([url]) => String(url).includes(":generateContent"))).toHaveLength(1);
    await vi.advanceTimersByTimeAsync(250);
    const response = await pending;
    expect(response.status).toBe(200);
    expect(response.headers.get("Retry-After")).toBe("15");
    expect(cancel).toHaveBeenCalledOnce();
    expect(lastTiming()).toMatchObject({
      gemini_stage: "error_body", upstream_http_status: 429, provider_error_code: null,
      gemini_body_ms: 250, gemini_deadline_expired: false,
    });
  });

  it.each([
    [() => json({ error: { status: "SECRET_UNRECOGNIZED_CODE" } }, 403), 403, "error_body", null],
    [() => new Response("secret-invalid-json"), 200, "response_json", null],
    [() => json({ candidates: [{ finishReason: "MAX_TOKENS" }] }), 200, "response_json", "MAX_TOKENS"],
    [() => json({ candidates: [{ finishReason: "STOP", content: { parts: [{ text: "secret-invalid-json" }] } }] }),
      200, "selection_json", "STOP"],
  ])("keeps provider errors generic and identifies the phase in the log", async (model, upstreamStatus, stage, finishReason) => {
    const response = await createGuideHandler(config, fixture(model))(post("Registrar"));
    expect(response.status).toBe(200);
    const fallbackReason = stage === "error_body" ? "provider_unavailable" : "invalid_output";
    const answer = await response.json();
    expect(answer).toMatchObject({ fallbackReason, grounded: true, answerMode: "records" });
    expect(answer.answer).not.toMatch(/SECRET_UNRECOGNIZED_CODE|secret-invalid-json/);
    expect(lastTiming()).toMatchObject({
      outcome: fallbackReason, upstream_http_status: upstreamStatus,
      gemini_stage: stage, finish_reason: finishReason, provider_error_code: null,
    });
    expect(JSON.stringify(lastTiming())).not.toMatch(/SECRET_UNRECOGNIZED_CODE|secret-invalid-json/);
  });
});
