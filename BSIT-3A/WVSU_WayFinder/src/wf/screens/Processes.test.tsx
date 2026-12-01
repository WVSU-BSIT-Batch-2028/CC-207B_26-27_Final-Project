import { cleanup, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter, Route, Routes } from "react-router-dom";
import { afterEach, beforeEach, expect, it, vi } from "vitest";
import { liveProcess, liveProcesses } from "../../lib/data/live";
import type { ProcessGuide } from "../../lib/types";
import { progressStore } from "../../lib/progress";
import { StoreProvider } from "../core";
import { Directory, DirectoryProcess } from "./Directory";

vi.mock("../../lib/data/live", async original => ({
  ...await original<object>(), isLiveConfigured: true, liveProcesses: vi.fn(), liveProcess: vi.fn(),
}));

const guide: ProcessGuide = {
  id: "leave_of_absence", name: "Leave of Absence", summary: "Request leave.",
  requirements: [{ position: 1, kind: "document", text: "Signed petition" }],
  steps: [{ position: 1, title: "Submit to Registrar", action: "Visit the Registrar." }],
  isDemo: false,
};

beforeEach(() => {
  localStorage.clear();
  progressStore._reset();
  vi.mocked(liveProcesses).mockClear().mockResolvedValue([guide]);
  vi.mocked(liveProcess).mockResolvedValue(guide);
});
afterEach(cleanup);

it("uses bundled Demo processes without a Live query", async () => {
  render(<MemoryRouter initialEntries={["/directory?tab=processes&q=transcript"]}>
    <StoreProvider mode="demo"><Directory /></StoreProvider>
  </MemoryRouter>);
  expect(await screen.findByRole("link", { name: /Request a Transcript of Records/ })).toBeInTheDocument();
  expect(liveProcesses).not.toHaveBeenCalled();
});

it("shows verified detail, preserves completion, and leaves unmapped offices unconfirmed", async () => {
  render(<MemoryRouter initialEntries={["/directory/process/leave_of_absence?verified=1"]}>
    <StoreProvider mode="live"><Routes>
      <Route path="/directory/process/:id" element={<DirectoryProcess />} />
    </Routes></StoreProvider>
  </MemoryRouter>);
  expect(await screen.findByRole("heading", { name: "Leave of Absence" })).toBeInTheDocument();
  expect(screen.getByText("Signed petition")).toBeInTheDocument();
  expect(screen.getByText("Office location unconfirmed")).toBeInTheDocument();
  expect(screen.queryByRole("link", { name: "Show office on map" })).not.toBeInTheDocument();
  expect(screen.queryByRole("link", { name: /REG-SOI-02-F07/ })).not.toBeInTheDocument();
  await userEvent.click(screen.getByRole("button", { name: "Mark step complete" }));
  expect(progressStore.get(guide.id)).toEqual([1]);
});
