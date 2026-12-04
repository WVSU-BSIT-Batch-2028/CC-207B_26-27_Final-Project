import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router-dom";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { Subject } from "../core";

const STORE_KEY = "wf-live-state-v1";
const course: Subject = {
  code: "CIT 213", title: "Programming",
  m: [[1, "9 AM", "10 AM", "ICT 306"], [3, "1 PM", "2:30 PM", "ICT 306"]],
};

beforeEach(() => {
  localStorage.clear();
  vi.stubEnv("VITE_SUPABASE_URL", "");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "");
});
afterEach(() => {
  cleanup();
  vi.unstubAllEnvs();
});

async function openClass(path: string) {
  localStorage.setItem(STORE_KEY, JSON.stringify({ saved: [structuredClone(course)] }));
  const { default: App } = await import("../../App");
  render(<MemoryRouter initialEntries={[path]}><App mode="live" /></MemoryRouter>);
}
const savedCourses = (): Subject[] => JSON.parse(localStorage.getItem(STORE_KEY) ?? "{}").saved ?? [];

describe("class day, time and delete actions", () => {
  it("moves one meeting to another day and time", async () => {
    await openClass("/class/CIT%20213/0");
    const user = userEvent.setup();
    await user.click(screen.getByRole("button", { name: "Change day or time of this meeting" }));
    const dialog = screen.getByRole("dialog", { name: "Day and time for CIT 213" });
    fireEvent.change(within(dialog).getByLabelText(/Starts/), { target: { value: "10:30" } });
    fireEvent.change(within(dialog).getByLabelText(/Ends/), { target: { value: "11:30" } });
    fireEvent.change(within(dialog).getByRole("combobox"), { target: { value: "5" } });
    await user.click(within(dialog).getByRole("button", { name: "Save changes" }));

    await waitFor(() => expect(savedCourses()[0].m[0]).toEqual([5, "10:30 AM", "11:30 AM", "ICT 306"]));
    expect(savedCourses()[0].m[1]).toEqual(course.m[1]);
  });

  it("rejects an end time that is not after the start time", async () => {
    await openClass("/class/CIT%20213/0");
    const user = userEvent.setup();
    await user.click(screen.getByRole("button", { name: "Change day or time of this meeting" }));
    const dialog = screen.getByRole("dialog", { name: "Day and time for CIT 213" });
    fireEvent.change(within(dialog).getByLabelText(/Ends/), { target: { value: "08:00" } });
    await user.click(within(dialog).getByRole("button", { name: "Save changes" }));
    expect(within(dialog).getByRole("alert")).toHaveTextContent("End time must be after the start time.");
    expect(savedCourses()[0].m[0]).toEqual(course.m[0]);
  });

  it("deletes only the selected meeting and keeps the rest of the subject", async () => {
    await openClass("/class/CIT%20213/0");
    const user = userEvent.setup();
    await user.click(screen.getByRole("button", { name: "Delete CIT 213" }));
    const dialog = screen.getByRole("dialog", { name: "Delete CIT 213?" });
    await user.click(within(dialog).getByRole("button", { name: "Delete this meeting" }));

    await waitFor(() => expect(savedCourses()[0].m).toEqual([course.m[1]]));
  });

  it("deletes the whole subject when every meeting is chosen", async () => {
    await openClass("/class/CIT%20213/0");
    const user = userEvent.setup();
    await user.click(screen.getByRole("button", { name: "Delete CIT 213" }));
    const dialog = screen.getByRole("dialog", { name: "Delete CIT 213?" });
    await user.click(within(dialog).getByRole("button", { name: "Delete all 2" }));

    await waitFor(() => expect(savedCourses()).toEqual([]));
  });

  it("deletes a single-meeting class with one confirmation", async () => {
    localStorage.setItem(STORE_KEY, JSON.stringify({ saved: [{ ...course, m: [course.m[0]] }] }));
    const { default: App } = await import("../../App");
    render(<MemoryRouter initialEntries={["/class/CIT%20213/0"]}><App mode="live" /></MemoryRouter>);
    const user = userEvent.setup();
    await user.click(screen.getByRole("button", { name: "Delete CIT 213" }));
    const dialog = screen.getByRole("dialog", { name: "Delete CIT 213?" });
    await user.click(within(dialog).getByRole("button", { name: "Delete class" }));

    await waitFor(() => expect(savedCourses()).toEqual([]));
  });
});
