import { cleanup, render, screen, within } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { BUNDLED_ROOMS } from "../data/roomDirectory";

beforeEach(() => {
  localStorage.clear();
  vi.stubEnv("VITE_SUPABASE_URL", "");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "");
});
afterEach(() => {
  cleanup();
  vi.unstubAllEnvs();
});

describe("Directory rooms tab", () => {
  it("groups rooms under their building in live mode, as the Flutter app does", async () => {
    const { default: App } = await import("../../App");
    render(<MemoryRouter initialEntries={["/directory?tab=rooms"]}><App mode="live" /></MemoryRouter>);

    const building = BUNDLED_ROOMS[0].building;
    const roomsInBuilding = BUNDLED_ROOMS.filter(r => r.building === building).length;
    const group = (await screen.findByText(building)).closest("details, section") as HTMLElement;
    expect(group).not.toBeNull();
    expect(within(group).getByText(`${roomsInBuilding} room record${roomsInBuilding > 1 ? "s" : ""}`)).toBeInTheDocument();
    expect(screen.queryByText(/published records/)).not.toBeInTheDocument();
  });
});
