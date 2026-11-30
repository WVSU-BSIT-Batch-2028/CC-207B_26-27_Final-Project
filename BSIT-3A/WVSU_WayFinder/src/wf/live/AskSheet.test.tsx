import { cleanup, render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router-dom";

const response = (body: unknown, init?: ResponseInit) => new Response(JSON.stringify(body), init);
const example = {
  evidenceVersion: 1, answer: "Andana: 1", grounded: true, lang: "hil",
  citations: [
    { type: "place", id: "room-quezon-hall-f1-qh1", label: "QH 1", location: "Quezon Hall", floor: 1 },
    { type: "faculty", id: "faculty-123", label: "Test instructor" },
    { type: "process", id: "proc-transcript", label: "Transcript request" },
  ],
};

beforeEach(() => {
  localStorage.clear();
  vi.stubEnv("VITE_SUPABASE_URL", "https://wayfinder.example.test");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "test-public-key");
});
afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
  vi.resetModules();
});

async function open(fetcher: typeof fetch, path = "/ask") {
  vi.stubGlobal("fetch", fetcher);
  const { default: App } = await import("../../App");
  render(<MemoryRouter initialEntries={[path]}><App /></MemoryRouter>);
  return within(screen.getByRole("dialog", { name: "Ask WayFinder" }));
}

describe("Live Ask WayFinder", () => {
  it("taps the Permit B choice, carries the step cursor, and opens the exact verified procedure", async () => {
    const choices = [
      { id: "off_campus_activity_permit", label: "Off-Campus Activity Permit (Permit B)" },
      { id: "within_campus_activity_permit", label: "Within-Campus Activity Permit (Permit B)" },
    ];
    const cites = choices.map((choice) => ({ type: "process", ...choice }));
    const context = (items: typeof choices, pending: boolean) =>
      ({ intent: "procedure", choices: pending, refs: items.map(({ id }) => ({ type: "process", id })) });
    const fetcher = vi.fn<typeof fetch>(async (url, args) => {
      const path = String(url);
      if (path.includes("/rest/v1/processes")) {
        expect(path).toContain("id=eq.within_campus_activity_permit");
        expect(path).toContain("status=eq.verified");
        return response([{ id: choices[1].id, name: choices[1].label, summary: "Live-only procedure details.",
          process_steps: [{ position: 1, title: "Prepare Form F01", action: "Read the application.", office_place_id: navigation.destination.id }] }]);
      }
      if (path.includes("/rest/v1/places?")) {
        expect(path).toContain("select=id,kind,name,status,parent:parent_id(id,kind,name,status)");
        expect(path).toContain("status=eq.verified");
        return response([{ id: navigation.destination.id, kind: "room", name: "QH 1", status: "verified",
          parent: { id: navigation.buildingId, kind: "building", name: "Quezon Hall", status: "verified" } }]);
      }
      if (!path.includes("/ai-guide")) return response([]);
      const request = JSON.parse(String(args?.body));
      const base = { evidenceVersion: 1, grounded: true, lang: "en", answerMode: "records" };
      if (request.q === "Permit B") return response({ ...base, citations: cites, context: context(choices, true),
        answer: "Which procedure do you mean?\n1. Off campus\n2. Within campus", processChoices: choices });
      if (request.q === "2") expect(request.context).toMatchObject(context(choices, true));
      else expect(request.context).toMatchObject({ ...context([choices[1]], false), processStep: 1 });
      return response({ ...base, citations: [cites[1]], context: context([choices[1]], false),
        answer: request.q === "2" ? "1. Prepare Form F01" : "2. Submit the application",
        process: { version: 1, id: choices[1].id, source: "OSA source poster", step: request.q === "2" ? 1 : 2 } });
    });
    const sheet = await open(fetcher);
    const user = userEvent.setup();
    const textbox = sheet.getByRole("textbox", { name: "Campus question" });
    await user.type(textbox, "Permit B{Enter}");
    await user.click(await sheet.findByRole("button", { name: choices[1].label }));
    expect(await sheet.findByText("Source · OSA source poster")).toBeVisible();
    await user.type(textbox, "Next step{Enter}");
    expect(await sheet.findByText("2. Submit the application")).toBeVisible();
    const link = sheet.getAllByRole("link", { name: "View Full Procedure" }).at(-1)!;
    expect(link).toHaveAttribute("href", "/directory/process/within_campus_activity_permit?verified=1");
    await user.click(link);
    expect(await screen.findByText("Live-only procedure details.")).toBeVisible();
    expect(screen.getByText("0 of 1")).toBeVisible();
    expect(screen.getByRole("button", { name: "Mark step complete" })).toHaveAttribute("aria-pressed", "false");
    expect(await screen.findByRole("link", { name: "Show office on map" })).toHaveAttribute(
      "href", `/map/place/quezon-hall?settled=1&room=${navigation.destination.id}`);
  });

  it("drops malformed optional process actions while retaining the answer", async () => {
    const citation = { type: "process", id: "leave_of_absence", label: "Leave of Absence (LOA)" };
    const sheet = await open(vi.fn<typeof fetch>(async (url) => response(String(url).includes("/ai-guide") ? {
      ...example, lang: "en", answer: "Signed form required.", citations: [citation],
      context: { intent: "procedure", choices: false, refs: [{ type: citation.type, id: citation.id }] },
      process: { version: 1, id: citation.id, source: "WVSU", step: -1, route: "/admin" },
    } : [])));
    await userEvent.click(sheet.getByRole("button", { name: "How do I apply for LOA?" }));
    expect(await sheet.findByText("Signed form required.")).toBeVisible();
    expect(sheet.queryByRole("link", { name: "View Full Procedure" })).not.toBeInTheDocument();
  });

  const navigation = {
    version: 1, destination: { kind: "place", id: example.citations[0].id }, destinationLabel: "QH 1",
    buildingId: "bldg-quezon-hall", buildingLabel: "Quezon Hall", indoorKind: "room", roomCode: "QH1", floor: 1,
    origin: { kind: "map", id: "main-gate" }, originLabel: "Main Gate",
    actions: ["details", "directions", "change_start", "current_location", "floor_plan"],
  };
  const navigationFetch = (payload: unknown = navigation) => vi.fn<typeof fetch>(async (url) =>
    response(String(url).includes("/ai-guide") ? { ...example, lang: "en", answer: "Check the route on the map.", navigation: payload,
      context: { intent: "location", choices: false, refs: [{ type: "place", id: example.citations[0].id }] },
    } : []));

  it.each([
    ["Open Navigation", /Follows the red-line map/],
    ["Change Starting Location", "Choose a starting point"],
    ["View Floor Plan", /is outlined in gold/],
  ])("opens %s with the exact Guide room", async (action, result) => {
    const sheet = await open(navigationFetch());
    const user = userEvent.setup();
    await user.click(sheet.getByRole("button", { name: "Where is QH 1?" }));
    expect(await sheet.findByText("From Main Gate")).toBeVisible();
    await user.click(sheet.getByRole("link", { name: action }));
    expect(await screen.findByText(result)).toBeVisible();
    expect(screen.getAllByText(/QH 1/).some((element) => element.textContent?.includes("QH 1"))).toBe(true);
    expect(screen.queryByRole("dialog", { name: "Ask WayFinder" })).not.toBeInTheDocument();
  });

  it("requests location only after the GPS action and keeps manual selection available on denial", async () => {
    const locate = vi.fn((_ok: unknown, fail: (error: { code: number }) => void) => fail({ code: 1 }));
    vi.stubGlobal("isSecureContext", true);
    const prior = Object.getOwnPropertyDescriptor(navigator, "geolocation");
    Object.defineProperty(navigator, "geolocation", { configurable: true, value: { getCurrentPosition: locate } });
    try {
      const fetcher = navigationFetch();
      const sheet = await open(fetcher);
      const user = userEvent.setup();
      await user.click(sheet.getByRole("button", { name: "Where is QH 1?" }));
      const gps = await sheet.findByRole("link", { name: "Use My Location" });
      expect(locate).not.toHaveBeenCalled();
      await user.click(gps);
      expect(await screen.findByText("You didn’t allow location access.")).toBeVisible();
      expect(locate).toHaveBeenCalledTimes(1);
      expect(screen.getByRole("button", { name: /Choose a campus place/ })).toBeVisible();
      expect(fetcher).toHaveBeenCalledTimes(1);
    } finally {
      if (prior) Object.defineProperty(navigator, "geolocation", prior);
      else Reflect.deleteProperty(navigator, "geolocation");
    }
  });

  it("drops an action whose approved destination cannot be matched to the app catalog", async () => {
    const sheet = await open(navigationFetch({ ...navigation, buildingId: "invented-building" }));
    await userEvent.click(sheet.getByRole("button", { name: "Where is QH 1?" }));
    expect(await sheet.findByText("Check the route on the map.")).toBeVisible();
    expect(sheet.queryByRole("link", { name: "Open Navigation" })).not.toBeInTheDocument();
  });

  it("carries public navigation refs on the next request with a legacy-shaped response context", async () => {
    const fetcher = navigationFetch();
    const sheet = await open(fetcher);
    const user = userEvent.setup();
    await user.click(sheet.getByRole("button", { name: "Where is QH 1?" }));
    await sheet.findByText("From Main Gate");
    await user.type(sheet.getByRole("textbox", { name: "Campus question" }), "How far is it?{Enter}");
    expect(JSON.parse(String(fetcher.mock.calls[1][1]?.body))).toMatchObject({
      q: "How far is it?", context: { navigation: { destination: navigation.destination, origin: navigation.origin } },
    });
  });

  it("submits a clarification choice and keeps the resulting navigation card compact", async () => {
    const context = { intent: "location", choices: false, refs: [{ type: "place", id: navigation.destination.id }] };
    const hometel = { kind: "place", id: "bldg-hometel" };
    const fetcher = vi.fn<typeof fetch>(async (url, args) => {
      if (!String(url).includes("/ai-guide")) return response([]);
      const request = JSON.parse(String(args?.body));
      if (request.q === "1") {
        expect(request.context.clarification).toMatchObject({ target: "origin", destination: navigation.destination,
          candidates: [hometel, { kind: "place", id: "office-hometel" }] });
        return response({ ...example, lang: "en", context, answer: "You can check the walk on the map.",
          citations: [example.citations[0]], navigation: { ...navigation, origin: hometel, originLabel: "Hometel (Student Center)" } });
      }
      return response({ ...example, lang: "en", citations: [example.citations[0]], context,
        answer: "Which starting location did you mean?\nHometel (Student Center) · Hometel Office",
        clarification: { version: 1, target: "origin", destination: navigation.destination, options: [
          { ref: hometel, label: "Hometel (Student Center)" },
          { ref: { kind: "place", id: "office-hometel" }, label: "Hometel Office" },
        ] },
      });
    });
    const sheet = await open(fetcher);
    const user = userEvent.setup();
    await user.click(sheet.getByRole("button", { name: "Where is QH 1?" }));
    const choice = await sheet.findByRole("button", { name: "Hometel (Student Center)" });
    await user.click(choice);
    const primary = await sheet.findByRole("link", { name: "Open Navigation" });
    expect(primary).toHaveClass("primary");
    expect(primary).toHaveAttribute("href", "/map/route?from=hometel&to=quezon-hall&room=room-quezon-hall-f1-qh1");
    const latest = within(primary.closest("article")!);
    expect(latest.getByText("Verified campus record")).toBeVisible();
    expect(latest.queryByRole("link", { name: "QH 1" })).not.toBeInTheDocument();
    expect(latest.getByRole("link", { name: "View Floor Plan" })).toHaveClass("live-chat-nav-secondary");
    expect(choice).toBeDisabled();
    expect(sheet.getByRole("textbox", { name: "Campus question" })).toBeVisible();
  });

  it("loads the Edge answer in the chosen language and links matching citations", async () => {
    const timeout = vi.spyOn(AbortSignal, "timeout");
    let finish!: (value: Response) => void;
    const fetcher = vi.fn<typeof fetch>(() => new Promise((resolve) => { finish = resolve; }));
    const sheet = await open(fetcher);
    const user = userEvent.setup();
    await user.selectOptions(sheet.getByLabelText("Answer language"), "hil");
    await user.click(sheet.getByRole("button", { name: "Diin ang QH 1?" }));
    expect(timeout).toHaveBeenCalledWith(45_000);
    expect(sheet.getByText("Checking verified campus records…")).toBeInTheDocument();
    const [url, request] = fetcher.mock.calls[0];
    expect(url).toBe("https://wayfinder.example.test/functions/v1/ai-guide");
    expect(new Headers(request?.headers).get("apikey")).toBe("test-public-key");
    expect(new Headers(request?.headers).has("authorization")).toBe(false);
    expect(JSON.parse(String(request?.body))).toEqual({ q: "Diin ang QH 1?", lang: "hil" });
    finish(response(example));
    expect(await sheet.findByText("Andana: 1")).toHaveAttribute("lang", "hil");
    expect(sheet.getByRole("link", { name: "QH 1" })).toHaveAttribute("href", "/map/place/quezon-hall?room=room-quezon-hall-f1-qh1");
    expect(sheet.getByRole("link", { name: "QH 1" })).toHaveAccessibleDescription("Quezon Hall · Andana 1");
    expect(sheet.getByRole("link", { name: "Test instructor" })).toHaveAttribute("href", "/directory/faculty/faculty-123");
    expect(sheet.getByRole("link", { name: "Transcript request" })).toHaveAttribute("href", "/directory/process/transcript");
  });

  it("shows failure and an explicit retry without substituting demo answers", async () => {
    const fetcher = vi.fn<typeof fetch>()
      .mockResolvedValueOnce(response({ error: "provider_timeout" }, { status: 504 }))
      .mockResolvedValueOnce(response({ evidenceVersion: 1, lang: "en", grounded: false, answer: "No verified record.", citations: [] }));
    const sheet = await open(fetcher);
    const user = userEvent.setup();
    await user.click(sheet.getByRole("button", { name: "Where is the Registrar?" }));
    expect(await sheet.findByRole("alert")).toHaveTextContent("took too long");
    expect(sheet.queryByText(/Floor 1 of the Administration Building/)).not.toBeInTheDocument();
    await user.click(sheet.getByRole("button", { name: "Retry" }));
    expect(await sheet.findByText("No verified record.")).toBeInTheDocument();
    expect(sheet.getByText("Insufficient evidence")).toBeInTheDocument();
    expect(sheet.getByRole("link", { name: "Browse the directory" })).toHaveAttribute("href", "/directory");
    expect(fetcher).toHaveBeenCalledTimes(2);
  });

  it("keeps the composer outside history, supports line breaks and exposes source cards without inventing links", async () => {
    const fetcher = vi.fn<typeof fetch>().mockResolvedValue(response({
      ...example, lang: "en", answerMode: "ai", answer: "A verified answer.\n\nA second paragraph.",
      citations: [{ type: "place", id: "unmapped-place", label: "Unmapped verified place", location: "Verified parent", floor: 0 }],
    }));
    const sheet = await open(fetcher);
    const user = userEvent.setup();
    expect(sheet.getByRole("heading", { name: "Ask WayFinder" })).toHaveFocus();
    const log = sheet.getByRole("log", { name: "Conversation history" });
    const input = sheet.getByRole("textbox", { name: "Campus question" });
    expect(log).not.toContainElement(input);
    expect(sheet.getByRole("button", { name: "Where is CICT Building?" })).toBeInTheDocument();
    await user.type(input, "First line{Shift>}{Enter}{/Shift}Second line{Enter}");
    expect(await sheet.findByText("AI-assisted answer")).toBeInTheDocument();
    expect(JSON.parse(String(fetcher.mock.calls[0][1]?.body)).q).toBe("First line\nSecond line");
    expect(within(log).getByText("Verified parent · Floor 0")).toBeInTheDocument();
    expect(within(log).getByText("Unmapped verified place")).toBeInTheDocument();
    expect(within(log).queryByRole("link", { name: "Unmapped verified place" })).not.toBeInTheDocument();
    await user.keyboard("{Escape}");
    expect(screen.queryByRole("dialog", { name: "Ask WayFinder" })).not.toBeInTheDocument();
  });

  it("sends automatic language selection and displays a quota fallback with verified links", async () => {
    const fetcher = vi.fn<typeof fetch>().mockResolvedValue(response({
      ...example, answer: "Ara ang QH 1 sa andana nga 1.", answerMode: "records", fallbackReason: "rate_limited",
    }, { headers: { "Retry-After": "15" } }));
    const sheet = await open(fetcher);
    const user = userEvent.setup();
    expect(sheet.getByLabelText("Answer language")).toHaveValue("auto");
    await user.type(sheet.getByLabelText("Campus question"), "Diin ang QH 1?");
    await user.click(sheet.getByRole("button", { name: "Send" }));
    expect(JSON.parse(String(fetcher.mock.calls[0][1]?.body))).toEqual({ q: "Diin ang QH 1?" });
    expect(await sheet.findByText("Ara ang QH 1 sa andana nga 1.")).toHaveAttribute("lang", "hil");
    expect(sheet.getByText("AI unavailable · Verified records only")).toBeInTheDocument();
    expect(sheet.getByRole("link", { name: "QH 1" })).toBeInTheDocument();
    expect(sheet.getByRole("button", { name: "Retry after the cooldown" })).toBeDisabled();
    await user.type(sheet.getByLabelText("Campus question"), " Where is the Registrar?");
    expect(sheet.getByRole("button", { name: "Send" })).toBeEnabled();
  });

  it("keeps history, retries the same turn with its original context, and starts over", async () => {
    const context = { intent: "location", choices: false, refs: [{ type: "place", id: example.citations[0].id }] };
    const fetcher = vi.fn<typeof fetch>()
      .mockResolvedValueOnce(response({ ...example, answer: "Room answer", context }))
      .mockResolvedValueOnce(response({}, { status: 504 }))
      .mockResolvedValueOnce(response({ ...example, answer: "Floor answer", context }))
      .mockResolvedValueOnce(response({ ...example, answer: "New answer", context }));
    const sheet = await open(fetcher);
    const user = userEvent.setup();
    await user.click(sheet.getByRole("button", { name: "Where is QH 1?" }));
    expect(await sheet.findByText("Room answer")).toBeInTheDocument();
    const input = sheet.getByLabelText("Campus question");
    await user.type(input, "What floor is it on?{Enter}");
    expect(input).toHaveValue("");
    await sheet.findByRole("alert");
    await user.click(sheet.getByRole("button", { name: /^Retry$/ }));
    expect(await sheet.findByText("Floor answer")).toBeInTheDocument();
    expect(sheet.getAllByText("What floor is it on?")).toHaveLength(1);
    expect(sheet.getByText("Room answer")).toBeInTheDocument();
    const body = (index: number) => JSON.parse(String(fetcher.mock.calls[index][1]?.body));
    expect(body(2)).toEqual(body(1));
    expect(body(1)).toEqual({ q: "What floor is it on?", context: { ...context, lang: "hil" } });
    await user.click(sheet.getByRole("button", { name: "New conversation" }));
    expect(sheet.queryByText("Room answer")).not.toBeInTheDocument();
    await user.click(sheet.getByRole("button", { name: "Where is the Registrar?" }));
    expect(await sheet.findByText("New answer")).toBeInTheDocument();
    expect(body(3)).toEqual({ q: "Where is the Registrar?" });
  });

  it("enforces the cooldown and rejects the old unversioned Edge response", async () => {
    const fetcher = vi.fn<typeof fetch>()
      .mockResolvedValueOnce(response({ answer: "Old unchecked prose", grounded: false, citations: [] }))
      .mockResolvedValueOnce(response({ error: "rate_limited" }, { status: 429, headers: { "Retry-After": "15" } }));
    const sheet = await open(fetcher);
    const user = userEvent.setup();
    await user.click(sheet.getByRole("button", { name: "Where is the Registrar?" }));
    expect(await sheet.findByRole("alert")).toHaveTextContent("couldn’t be verified");
    expect(sheet.queryByText("Old unchecked prose")).not.toBeInTheDocument();
    await user.click(sheet.getByRole("button", { name: "Retry" }));
    expect(await sheet.findByRole("alert")).toHaveTextContent("usage limit");
    expect(sheet.getByRole("button", { name: "Retry after the cooldown" })).toBeDisabled();
  });

  it("does not call the Edge Function in a Demo build with backend settings present", async () => {
    vi.stubEnv("VITE_DEMO_MODE", "true");
    const fetcher = vi.fn<typeof fetch>();
    const sheet = await open(fetcher);
    expect(screen.getByText("Demo Mode")).toBeInTheDocument();
    await userEvent.click(sheet.getByRole("button", { name: "Where is my Wednesday CIT 213 class?" }));
    expect(await screen.findByText("I can answer that once your timetable is saved.")).toBeInTheDocument();
    expect(fetcher).not.toHaveBeenCalled();
  });
});
