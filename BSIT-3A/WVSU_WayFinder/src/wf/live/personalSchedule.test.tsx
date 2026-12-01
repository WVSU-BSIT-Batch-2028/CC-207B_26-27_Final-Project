import { act, cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { campusScheduleClock, StoreProvider, type Subject } from "../core";
import { LiveAskSheet } from "./AskSheet";
import { classroomDestinations, personalIntent, recordedValue, scheduleAnswer } from "./personalSchedule";

const mocks = vi.hoisted(() => ({
  auth: { user: null as { id: string } | null, pending: false, accountVersion: 0 },
  load: vi.fn<(owner: string) => Promise<Subject[]>>(),
  publicGuide: vi.fn(),
}));
vi.mock("./studentAuth", () => ({ useStudentAuth: () => mocks.auth }));
vi.mock("./account", async (load) => ({ ...await load<typeof import("./account")>(), loadTimetable: mocks.load }));
vi.mock("./services", () => ({ liveServices: { askGuide: mocks.publicGuide } }));

const networks: Subject = {
  code: "CIT 213", title: "Private Networks",
  m: [[1, "8 AM", "9 AM", "ICT 301", "Prof. Reyes", "networks"],
      [7, "8 AM", "9 AM", "Unknown 99", null, "sunday"]],
};
const design: Subject = {
  code: "CIT 225", title: "Design",
  m: [[1, "8:15 AM", "9:30 AM", "", null, "design"], [1, "10 AM", "11 AM", "QH 1", null, "later"]],
};
const monday = new Date("2026-12-07T00:30:00Z");
const sunday = new Date("2026-12-06T15:59:00Z");
const answer = (question: string, date: Date, saved = [design, networks]) =>
  scheduleAnswer(personalIntent(question)!, "ready", saved, campusScheduleClock(date));

afterEach(() => {
  cleanup();
  localStorage.clear();
  mocks.auth.user = null;
  mocks.auth.accountVersion = 0;
  mocks.load.mockReset();
  mocks.publicGuide.mockReset();
});

it("recognizes personal phrasing without routing public questions to the timetable", () => {
  for (const [question, period] of [
    ["What's my schedule today?", "today"], ["May klase ba ako bukas?", "tomorrow"],
    ["Ano klase ko subong?", "current"], ["Diin ang next class ko?", "next"],
    ["Who is my next professor?", "next"], ["Take me to my next class", "next"],
    ["Guide me to my classroom", "classroom"], ["Do I have classes tomorrow?", "tomorrow"],
  ]) expect(personalIntent(question)?.period).toBe(period);
  for (const question of ["Where is ICT301?", "Find Professor Reyes", "How do I apply for LOA?", "Permit B", "Do I have to attend class to get a permit?"]) {
    expect(personalIntent(question)).toBeUndefined();
  }
  expect(personalIntent("Who teaches it?", true)).toEqual({ period: "previous", detail: "professor" });
});

it("uses Philippine time for overlaps, countdown, ordered days and weekly rollover", () => {
  expect(campusScheduleClock(sunday)).toEqual({ today: 7, now: 1439 });
  const current = answer("What class do I have right now?", monday);
  expect(current.message).toContain("overlapping");
  expect(current.meetings?.map(({ m }) => m[5])).toEqual(["networks", "design"]);
  expect(answer("What class do I have right now?", new Date("2026-12-07T01:00:00Z")).meetingId).toBe("design");
  expect(answer("How long until my next class?", monday).message).toContain("1 hr 30 min");
  expect(answer("What's my schedule today?", monday).meetings?.map(({ m }) => m[5])).toEqual(["networks", "design", "later"]);
  expect(answer("Do I have classes tomorrow?", sunday).meetings?.map(({ m }) => m[5])).toEqual(["networks", "design", "later"]);
  expect(answer("What is my next class?", sunday).meetingId).toBe("networks");
  expect(answer("What is my next class?", monday, [{ ...networks, m: [networks.m[0]] }]).message).toContain("next Monday");
  expect(classroomDestinations("CR").length).toBeGreaterThan(1);
  expect(classroomDestinations("ICT 999")).toEqual([]);
  expect(classroomDestinations("Unknown room", "room-cict-building-f3-ict301")[0]?.roomCode).toBe("ICT301");
  expect(classroomDestinations("ICT 301", "unknown-id")).toEqual([]);
  expect(recordedValue("TBA")).toBeNull();
});

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>(complete => { resolve = complete; });
  return { promise, resolve };
}

const sheet = () => <MemoryRouter><StoreProvider mode="live"><LiveAskSheet open back="/home" /></StoreProvider></MemoryRouter>;
function ask(question: string) {
  const dialog = within(screen.getByRole("dialog"));
  fireEvent.change(dialog.getByRole("textbox"), { target: { value: question } });
  fireEvent.submit(dialog.getByRole("textbox").closest("form")!);
}

it("keeps guest, loading, failed and empty personal reads local", async () => {
  const view = render(sheet());
  ask("What is my next class?");
  expect(screen.getByText(/Sign in with a student account/)).toBeVisible();

  const failed = deferred<Subject[]>();
  mocks.load.mockReturnValueOnce(failed.promise.then(() => { throw new Error("offline"); }))
    .mockResolvedValueOnce([]);
  mocks.auth.user = { id: "student" };
  view.rerender(sheet());
  ask("May klase ba ako bukas?");
  expect(screen.getByText(/Your timetable is loading/)).toBeVisible();
  await act(async () => failed.resolve([]));
  ask("Take me to my next class");
  expect(screen.getByText(/Your timetable is unavailable/)).toBeVisible();
  await act(async () => fireEvent.click(screen.getByRole("button", { name: "Refresh timetable" })));
  ask("What is my next class?");
  expect(screen.getByRole("link", { name: "Open My Schedule" })).toHaveAttribute("href", "/schedule");
  expect(mocks.publicGuide).not.toHaveBeenCalled();
});

it("uses local navigation and refreshed context, isolates account switches and preserves public Guide calls", async () => {
  const oldRead = deferred<Subject[]>();
  const publicRead = deferred<unknown>();
  mocks.auth.user = { id: "first" };
  const original = { ...networks, m: [networks.m[0]] };
  const updated: Subject = { ...original, m: [[1, "8 AM", "9 AM", "Unknown 99", null, "networks"]] };
  mocks.load.mockResolvedValueOnce([original]).mockResolvedValueOnce([updated])
    .mockReturnValueOnce(oldRead.promise).mockResolvedValue([]);
  mocks.publicGuide.mockReturnValueOnce(publicRead.promise)
    .mockResolvedValueOnce({ answer: "Public campus answer.", lang: "en", grounded: false, citations: [] });
  const view = render(sheet());
  await act(async () => {});
  ask("Diin ang next class ko?");
  expect(screen.getByText("Professor: Prof. Reyes")).toBeVisible();
  expect(screen.getByRole("link", { name: "Choose Starting Location" })).toHaveAttribute("href", expect.stringContaining("room-cict-building-f3-ict301"));
  expect(screen.getByRole("link", { name: "Use My Location" })).toBeVisible();
  expect(screen.getByRole("link", { name: "View Floor Plan" })).toBeVisible();
  expect(screen.getByRole("link", { name: "View class details" })).toHaveAttribute("href", "/class/CIT%20213/0");
  await act(async () => fireEvent(window, new Event("focus")));
  ask("Who teaches it?");
  expect(screen.getByText("Professor not assigned or recorded.")).toBeVisible();
  expect(screen.getByText(/could not be resolved to a verified map destination/)).toBeVisible();
  expect(mocks.publicGuide).not.toHaveBeenCalled();

  ask("Where is the Registrar?");
  expect(mocks.publicGuide).toHaveBeenCalledWith("Where is the Registrar?", "auto", expect.any(AbortSignal), undefined);
  fireEvent(window, new Event("focus"));
  mocks.auth.user = { id: "second" };
  view.rerender(sheet());
  await act(async () => {
    oldRead.resolve([original]);
    publicRead.resolve({ answer: "Stale public answer.", lang: "en", grounded: false, citations: [] });
  });
  expect(screen.queryByText(/Private Networks|Prof\. Reyes|Stale public answer/)).not.toBeInTheDocument();
  ask("What is my next class?");
  expect(screen.getByText(/You have no saved timetable/)).toBeVisible();
  ask("Permit B");
  expect(await screen.findByText("Public campus answer.")).toBeVisible();
  expect(mocks.publicGuide).toHaveBeenLastCalledWith("Permit B", "auto", expect.any(AbortSignal), undefined);
  expect(mocks.publicGuide).toHaveBeenCalledTimes(2);

  // Signing out and back into the same account can land in a single React batch.
  mocks.auth.accountVersion += 2;
  view.rerender(sheet());
  await act(async () => {});
  expect(screen.queryByText("Public campus answer.")).not.toBeInTheDocument();
  expect(screen.queryByText(/You have no saved timetable/)).not.toBeInTheDocument();
});

it("clears personal follow-up context when the student starts a new conversation", async () => {
  mocks.auth.user = { id: "student" };
  mocks.load.mockResolvedValue([{ ...networks, m: [networks.m[0]] }]);
  mocks.publicGuide.mockResolvedValue({ answer: "Public campus answer.", lang: "en", grounded: false, citations: [] });
  render(sheet());
  await act(async () => {});
  ask("What is my next class?");
  ask("Where is that?");
  expect(screen.getByText(/Here is the classroom from your timetable/)).toBeVisible();
  expect(mocks.publicGuide).not.toHaveBeenCalled();
  fireEvent.click(screen.getByRole("button", { name: "New conversation" }));
  expect(screen.queryByText(/Private Networks/)).not.toBeInTheDocument();
  ask("Where is that?");
  expect(await screen.findByText("Public campus answer.")).toBeVisible();
  expect(mocks.publicGuide).toHaveBeenCalledWith("Where is that?", "auto", expect.any(AbortSignal), undefined);
});

it("resolves personal origin changes locally and drops the destination across public topics and accounts", async () => {
  mocks.auth.user = { id: "first" };
  mocks.load.mockResolvedValueOnce([{ ...networks, m: [networks.m[0]] }]).mockResolvedValue([]);
  mocks.publicGuide.mockResolvedValue({ answer: "Public campus answer.", lang: "en", grounded: false, citations: [] });
  const view = render(sheet());
  await act(async () => {});

  const latest = () => within(screen.getAllByRole("article", { name: "Personal timetable answer" }).at(-1)!);
  ask("What is my next class?");
  ask("Take me there.");
  for (const [question, start] of [
    ["From the Main Gate.", "outline-entrancemaingate"],
    ["How about from Hometel?", "hometel"],
    ["What about from the Library?", "library"],
    ["Take me there from Main Gate.", "outline-entrancemaingate"],
  ]) {
    ask(question);
    expect(latest().getByRole("link", { name: "Open Navigation" })).toHaveAttribute(
      "href", "/map/route?from=" + start + "&to=cict-building&room=room-cict-building-f3-ict301");
  }
  ask("From my current location.");
  expect(latest().getByRole("link", { name: "Use My Location" })).toHaveAttribute(
    "href", "/map/start?for=cict-building&room=room-cict-building-f3-ict301");
  expect(latest().queryByRole("link", { name: "Open Navigation" })).toBeNull();

  ask("From Gate.");
  expect(latest().getByText("Which starting location did you mean?")).toBeVisible();
  expect(latest().getAllByRole("link", { name: "Open Navigation" }).length).toBeGreaterThan(1);
  ask("From Imaginary Station.");
  expect(latest().getByText(/couldn’t confirm that starting location/)).toBeVisible();
  expect(latest().queryByRole("link", { name: "Open Navigation" })).toBeNull();
  expect(latest().getByRole("link", { name: "Choose Starting Location" })).toBeVisible();
  expect(mocks.publicGuide).not.toHaveBeenCalled();

  ask("From Main Gate, how do I get to Hometel?");
  expect(await screen.findByText("Public campus answer.")).toBeVisible();
  ask("From the Library.");
  await act(async () => {});
  ask("What is my next class?");
  ask("From the Main Gate.");
  mocks.auth.user = { id: "second" };
  view.rerender(sheet());
  await act(async () => {});
  expect(screen.queryByText(/Private Networks/)).not.toBeInTheDocument();
  ask("From the Main Gate.");
  await act(async () => {});
  expect(mocks.publicGuide.mock.calls.map(([question, , , context]) => [question, context])).toEqual([
    ["From Main Gate, how do I get to Hometel?", undefined],
    ["From the Library.", undefined],
    ["From the Main Gate.", undefined],
  ]);
});
