import { cleanup, render, screen, within, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router-dom";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { AppMode } from "../config/mode";

const verifiedRoute = "/map/route?from=cict-building&to=quezon-hall";

beforeEach(() => localStorage.clear());
afterEach(() => {
  cleanup();
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
  vi.resetModules();
});

async function open(path: string, mode?: AppMode) {
  const { default: App } = await import("../App");
  return render(<MemoryRouter initialEntries={[path]}><App mode={mode} /></MemoryRouter>);
}

describe("redesigned mode isolation", () => {
  it("defaults to Live and ignores old prototype state and sample URL flags", async () => {
    localStorage.setItem("wf-state-v1", JSON.stringify({ signed: true, profile: { first: "Old demo user" } }));
    await open("/home?returning=1");
    expect(screen.queryByText("Demo Mode")).not.toBeInTheDocument();
    expect(screen.queryByText(/Juan|CIT 213|Old demo user/)).not.toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Add a class by hand" })).toBeInTheDocument();
    expect(JSON.parse(localStorage.getItem("wf-live-state-v1")!)).toMatchObject({ signed: false, saved: null, profile: null });
  });

  it("isolates sessions, a manually entered class, and saved schedule preferences in both directions", async () => {
    (await open("/home?returning=1", "demo")).unmount();
    await open("/manual", "live");
    const user = userEvent.setup();
    await user.click(screen.getByRole("button", { name: "Save class" }));
    expect(screen.getByRole("alert")).toHaveTextContent("Enter a subject and room");
    await user.type(screen.getByLabelText("Subject"), "BIO 210 Ecology");
    await user.type(screen.getByLabelText("Starts"), "7:00 AM");
    await user.type(screen.getByLabelText("Ends"), "8:00 AM");
    await user.type(screen.getByLabelText("Room"), "QH 1");
    await user.click(screen.getByRole("button", { name: "Save class" }));
    expect(await screen.findByText("BIO 210")).toBeInTheDocument();
    expect(screen.queryByText("CIT 213")).not.toBeInTheDocument();
    await waitFor(() => expect(JSON.parse(localStorage.getItem("wf-live-state-v1")!).view).toBe("week"));
    const live = JSON.parse(localStorage.getItem("wf-live-state-v1")!);
    const demo = JSON.parse(localStorage.getItem("wf-demo-state-v1")!);
    expect(live).toMatchObject({ signed: false, view: "week", weekDay: 3, saved: [{ code: "BIO 210" }] });
    expect(demo).toMatchObject({ signed: true, view: "today" });
    expect(demo.saved).toHaveLength(7);
    expect(localStorage.getItem("wf-demo-state-v1")).not.toContain("Ecology");
  });

  it("finishes a new demo profile with an empty schedule and an upload prompt", async () => {
    await open("/profile?step=3&fill=1", "demo");
    const user = userEvent.setup();
    const consent = screen.getByRole("checkbox");
    if (!(consent as HTMLInputElement).checked) await user.click(consent);
    await user.click(screen.getByRole("button", { name: "Finish setup" }));
    expect(await screen.findByText("Your schedule is empty")).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Upload timetable" })).toHaveAttribute("href", "/scan");
    expect(JSON.parse(localStorage.getItem("wf-demo-state-v1")!)).toMatchObject({ saved: null });
  });

  it("reviews a selected demo timetable and saves only after confirmation", async () => {
    const importTimetable = vi.fn().mockResolvedValue({
      subjects: [{ code: "CHEM 272", title: "Biochemistry II", m: [[2, "10 AM", "12 PM", "RH 203"]] }],
      warnings: ["Verify the room."],
    });
    vi.doMock("./demo/timetableImport", () => ({ importTimetable }));
    try {
      await open("/schedule", "demo");
      const user = userEvent.setup();
      await user.click(screen.getByRole("link", { name: "Upload timetable" }));
      const file = new File(["test timetable"], "schedule.pdf", { type: "application/pdf" });
      await user.upload(screen.getByLabelText("Timetable file"), file);
      expect(await screen.findByText("1 subject, 1 meeting")).toBeInTheDocument();
      expect(importTimetable).toHaveBeenCalledWith(file);
      expect(screen.getByText("Verify the room.")).toBeInTheDocument();
      expect(JSON.parse(localStorage.getItem("wf-demo-state-v1")!)).toMatchObject({ saved: null });
      await user.click(screen.getByRole("button", { name: "Save schedule" }));
      expect(await screen.findByText("Schedule saved.")).toBeInTheDocument();
      expect(screen.getByText("CHEM 272")).toBeInTheDocument();
      expect(JSON.parse(localStorage.getItem("wf-demo-state-v1")!)).toMatchObject({
        saved: [{ code: "CHEM 272" }], draft: null,
      });
    } finally {
      vi.doUnmock("./demo/timetableImport");
    }
  });

  it.each([
    ["/signing-in", "Student sign-in is not available yet."],
    ["/profile", "Go to sign-in"],
    ["/scan/review", "Upload your timetable"],
    ["/lock", "Class reminders are not available yet."],
    ["/ask/answer", "Public campus answers require a Supabase connection."],
    ["/class/CIT%20213/1", "This class meeting is not in your saved schedule."],
    ["/directory?tab=faculty", "Faculty directory requires a Supabase connection."],
    ["/directory/process/unknown-process", "This process guide is unavailable."],
    ["/map/stops?pid=unknown-process", "This process guide is unavailable."],
  ])("keeps Live %s off simulated data", async (path, message) => {
    await open(path, "live");
    expect(await screen.findByText(message)).toBeInTheDocument();
    expect(screen.queryByText("Sample faculty records")).not.toBeInTheDocument();
  });

  it("keeps the Demo walking graph separate from the Live estimated preview", async () => {
    const page = await open(verifiedRoute, "demo");
    expect(screen.getByText("Walking route along verified walkways")).toBeInTheDocument();
    page.unmount();
    await open(verifiedRoute, "live");
    expect(screen.getByText(/Follows the red-line map/)).toBeInTheDocument();
  });

  it("shows the mapped Main Gate walk in Live without a verified connection", async () => {
    await open("/map/route?from=main-gate&to=quezon-hall", "live");
    expect(screen.getByText(/Follows the red-line map/)).toBeInTheDocument();
    await userEvent.click(screen.getByText("Walking steps"));
    expect(screen.getByText("Arrive at Quezon Hall")).toBeVisible();
  });

  it("uses Live walking data and offers Retry if the request fails", async () => {
    vi.stubEnv("VITE_SUPABASE_URL", "https://wayfinder.example.test");
    vi.stubEnv("VITE_SUPABASE_ANON_KEY", "test-public-key");
    let fail = true;
    const fetchMock = vi.fn(async (_url: string) => new Response("[]", { status: fail ? 503 : 200 }));
    vi.stubGlobal("fetch", fetchMock);
    await open(verifiedRoute);
    expect(await screen.findByText("Couldn’t load verified walkways.")).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Preview walk" })).not.toBeInTheDocument();
    fail = false;
    await userEvent.click(screen.getByRole("button", { name: "Retry" }));
    expect(await screen.findByText(/Follows the red-line map/)).toBeInTheDocument();
    for (const table of ["entrances", "walk_nodes", "walk_edges"]) {
      expect(fetchMock.mock.calls.some(([url]) => String(url).includes(`/rest/v1/${table}?`))).toBe(true);
    }
  });

  it.each(["blocked", "reverse", "disconnected", "forward"])("honors Live %s evidence even at a preview URL", async (access) => {
    vi.stubEnv("VITE_SUPABASE_URL", "https://wayfinder.example.test");
    vi.stubEnv("VITE_SUPABASE_ANON_KEY", "test-public-key");
    const entrances = [
      { id: "cict", name: "Surveyed CICT door", building_id: "bldg-cict-building", node_id: "a", lng: 122.561, lat: 10.713 },
      { id: "qh", name: "Surveyed Quezon Hall door", building_id: "bldg-quezon-hall", node_id: "b", lng: 122.562, lat: 10.713 },
    ];
    const nodes = [
      { id: "a", lng: 122.561, lat: 10.713 }, { id: "b", lng: 122.562, lat: 10.713 },
      { id: "isolated", lng: 122.562, lat: 10.714 },
    ];
    const edges = [{ id: "edge", from_node: "a", to_node: access === "disconnected" ? "isolated" : "b", length_m: 70,
      pedestrian_access: access === "disconnected" ? "both" : access }];
    vi.stubGlobal("fetch", vi.fn(async (url: string) => Response.json(
      url.includes("entrances?") ? entrances : url.includes("walk_nodes?") ? nodes : edges)));
    await open(`${verifiedRoute}&preview=1`);
    if (access === "forward") {
      expect(await screen.findByText("Walking route along verified walkways")).toBeInTheDocument();
      expect(screen.getByText(/Walkway distance · 70 m/)).toBeVisible();
    } else {
      expect(await screen.findByText(access === "disconnected" ? /verified walkways are disconnected/ : /known walkway restrictions/)).toBeVisible();
      expect(screen.queryByRole("button", { name: "Preview walk" })).not.toBeInTheDocument();
    }
  });

  it("blocks backend access in a Demo build even with Supabase and MapTiler settings present", async () => {
    vi.stubEnv("VITE_DEMO_MODE", "true");
    vi.stubEnv("VITE_SUPABASE_URL", "https://wayfinder.example.test");
    vi.stubEnv("VITE_SUPABASE_ANON_KEY", "test-public-key");
    vi.stubEnv("VITE_MAPTILER_KEY", "test-map-key");
    const fetchMock = vi.fn();
    vi.stubGlobal("fetch", fetchMock);
    const paths = [
      ["/directory?tab=faculty", "Sample faculty records"],
      ["/admin/faculty", "Administration requires Live Mode."],
      ["/directory/process/transcript", /Open WVSU Ticketon is available in Live Mode/],
      [verifiedRoute, "Walking route along verified walkways"],
    ] as const;
    for (const [path, message] of paths) {
      const page = await open(path);
      expect(screen.getByText("Demo Mode")).toBeInTheDocument();
    expect(await within(page.container).findByText(message)).toBeInTheDocument();
      page.unmount();
    }
    const { liveWalkGraph } = await import("../lib/data/live");
    const { campusDatasetOnce } = await import("../features/map/buildings");
    await expect(liveWalkGraph()).rejects.toThrow("Live Supabase access is unavailable.");
    await expect(campusDatasetOnce()).resolves.toBeNull();
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("validates manual schedule input in Demo mode (including Sunday) and opens the sample activity guide in Live", async () => {
    const page = await open("/manual", "demo");
    const user = userEvent.setup();
    await user.click(screen.getByRole("button", { name: "Save class" }));
    expect(screen.getByRole("alert")).toHaveTextContent("Enter a subject and room");
    expect(screen.getByRole("button", { name: "Sun" })).toBeInTheDocument();
    page.unmount();

    await open("/directory/process/activity", "live");
    expect(await screen.findByText("Get an Activity Design approved")).toBeInTheDocument();
  });

  it("features the Activity Design guide at the top of the Live Processes tab", async () => {
    await open("/directory?tab=processes", "live");
    const card = await screen.findByRole("link", { name: /Get an Activity Design approved, step-by-step campus route/ });
    expect(card).toHaveAttribute("href", "/directory/process/activity");
    expect(card).toHaveTextContent("6 steps");
  });
});
