import { cleanup, render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router-dom";

const response = (body: unknown, init?: ResponseInit) => new Response(JSON.stringify(body), init);
const example = {
  evidenceVersion: 1, answer: "Andana: 1", grounded: true, lang: "hil",
  citations: [
    { type: "place", id: "room-quezon-hall-f1-qh1", label: "QH 1" },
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
    expect(sheet.getByRole("link", { name: "Browse the directory" })).toHaveAttribute("href", "/directory");
    expect(fetcher).toHaveBeenCalledTimes(2);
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
