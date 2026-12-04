import { cleanup, render, screen, within } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { campusScheduleClock } from "../core";

beforeEach(() => {
  localStorage.clear();
  vi.stubEnv("VITE_SUPABASE_URL", "");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "");
});
afterEach(() => {
  cleanup();
  vi.unstubAllEnvs();
  vi.useRealTimers();
});

describe("home: next class when nothing is left today", () => {
  it("shows the next class on a later day with a countdown in days, not the get-started card", async () => {
    // Pin the clock to 10:00 AM Manila time on a Monday, and keep one class on Wednesday.
    const monday = new Date(Date.UTC(2026, 11, 7, 2, 0, 0)); // 10:00 AM in Manila (UTC+8)
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(monday);
    expect(campusScheduleClock(monday).today).toBe(1);

    localStorage.setItem("wf-live-state-v1", JSON.stringify({
      saved: [{ code: "CIT 213", title: "Programming", m: [[3, "1 PM", "2:30 PM", "ICT 306", null, "m1"]] }],
    }));
    const { default: App } = await import("../../App");
    render(<MemoryRouter initialEntries={["/home"]}><App mode="live" /></MemoryRouter>);

    const card = await screen.findByRole("article", { name: "Next class" });
    expect(within(card).getByText("CIT 213")).toBeInTheDocument();
    expect(within(card).getByText(/Wednesday/)).toBeInTheDocument();
    expect(within(card).getByText("days to start")).toBeInTheDocument();
    expect(screen.queryByText("No upcoming classes today")).not.toBeInTheDocument();
    expect(screen.getByRole("heading", { name: "Next Wednesday" })).toBeInTheDocument();
  });
});
