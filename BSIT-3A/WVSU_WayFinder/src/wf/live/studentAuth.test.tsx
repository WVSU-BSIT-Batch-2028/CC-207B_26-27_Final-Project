import { act, render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { BrowserRouter } from "react-router-dom";
import { afterEach, expect, it, vi } from "vitest";
import type { AuthChangeEvent, Session, User } from "@supabase/supabase-js";

const from = vi.hoisted(() => vi.fn());
const rpc = vi.hoisted(() => vi.fn());
const auth = vi.hoisted(() => ({
  onAuthStateChange: vi.fn(),
  getSession: vi.fn(),
  getUser: vi.fn(),
  signInWithOAuth: vi.fn(),
  exchangeCodeForSession: vi.fn(),
  signOut: vi.fn(),
}));
vi.mock("@supabase/supabase-js", () => ({ createClient: () => ({ auth, from, rpc }) }));

const user = (email: string): User => ({
  id: email, aud: "authenticated", created_at: "2026-11-30", user_metadata: { given_name: "Ana" },
  email, email_confirmed_at: "2026-11-30", app_metadata: { provider: "google" },
});

afterEach(() => {
  vi.resetAllMocks();
  vi.resetModules();
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
  window.history.replaceState(null, "", "/");
});

async function open(path: string, account?: User, restoring = false) {
  vi.stubEnv("VITE_SUPABASE_URL", "https://wayfinder.example.test");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "public-test-key");
  window.history.replaceState(null, "", path);
  auth.getSession.mockResolvedValue({ data: { session: restoring ? { user: account, access_token: "test-token" } : null } });
  let notifyAuth: (event: AuthChangeEvent, session: Session | null) => void;
  auth.onAuthStateChange.mockImplementation((notify) => {
    notifyAuth = notify;
    auth.exchangeCodeForSession.mockImplementation(async () => {
      auth.getSession.mockResolvedValue({ data: { session: { user: account } } });
      notify("SIGNED_IN", { user: account });
      return { data: { user: account }, error: null };
    });
    auth.signOut.mockImplementation(async () => {
      auth.getSession.mockResolvedValue({ data: { session: null } });
      notify("SIGNED_OUT", null);
      return { error: null };
    });
    return { data: { subscription: { unsubscribe: vi.fn() } } };
  });
  const { default: App } = await import("../../App");
  render(<BrowserRouter><App mode="live" /></BrowserRouter>);
  return async (account: User | null) => {
    const session = account ? { user: account } as Session : null;
    auth.getSession.mockResolvedValue({ data: { session } });
    await act(async () => notifyAuth(account ? "SIGNED_IN" : "SIGNED_OUT", session));
  };
}

function completedProfile(account: User) {
  return {
    ...account,
    user_metadata: { wayfinder_profile: {
      role: "student", first: "Ana", last: "Cruz", id: "2023M0482", college: "cict",
      program: "BS Information Technology", year: "3rd", section: "B", campus: "La Paz (main campus)", consent: true,
    } },
  };
}

it.each(["/", "/profile?step=2"])("restores a completed account to Home from %s", async (path) => {
  const cached = user("student@wvsu.edu.ph");
  auth.getUser.mockResolvedValue({ data: { user: completedProfile(cached) } });
  await open(path, cached, true);
  expect(await screen.findByRole("link", { name: "Your profile, Ana Cruz" })).toBeInTheDocument();
  expect(screen.queryByRole("heading", { name: "About you" })).not.toBeInTheDocument();
  expect(auth.getUser).toHaveBeenCalledWith("test-token");
});

it("requires explicit consent on first-time setup", async () => {
  const account = completedProfile(user("student@wvsu.edu.ph"));
  account.user_metadata.wayfinder_profile.consent = false;
  auth.getUser.mockResolvedValue({ data: { user: account } });
  const fetchMock = vi.fn();
  vi.stubGlobal("fetch", fetchMock);
  await open("/profile?step=3", account, true);
  const consent = await screen.findByRole("checkbox", { name: /I agree that WayFinder/ });
  expect(consent).not.toBeChecked();
  await userEvent.click(screen.getByRole("button", { name: "Finish setup" }));
  expect(await screen.findByText("Tick the box to agree before you finish.")).toBeInTheDocument();
  expect(fetchMock).not.toHaveBeenCalled();
});

it("opens a read-only profile, returns Home on Back, and cancels edits through either Back action", async () => {
  const account = completedProfile(user("student@wvsu.edu.ph"));
  auth.getUser.mockResolvedValue({ data: { user: account } });
  const fetchMock = vi.fn();
  vi.stubGlobal("fetch", fetchMock);
  await open("/", account, true);
  const ui = userEvent.setup();
  const avatar = () => screen.findByRole("link", { name: "Your profile, Ana Cruz" });
  await ui.click(await avatar());
  expect(screen.getByRole("heading", { name: "Your profile" })).toBeInTheDocument();
  expect(screen.queryByRole("textbox", { name: "First name" })).not.toBeInTheDocument();
  await ui.click(screen.getByRole("button", { name: "Back" }));
  await ui.click(await avatar());
  const startEdit = async () => ui.click(await screen.findByRole("link", { name: "Edit your information" }));
  await startEdit();
  await ui.clear(screen.getByRole("textbox", { name: "First name" }));
  await ui.type(screen.getByRole("textbox", { name: "First name" }), "Unsaved");
  await ui.click(screen.getByRole("button", { name: "Continue" }));
  await act(async () => window.history.back());
  expect(await screen.findByRole("heading", { name: "Your profile" })).toBeInTheDocument();
  await startEdit();
  expect(screen.getByRole("textbox", { name: "First name" })).toHaveValue("Ana");
  await ui.click(screen.getByRole("button", { name: "Cancel" }));
  expect(await screen.findByRole("heading", { name: "Your profile" })).toBeInTheDocument();
  expect(fetchMock).not.toHaveBeenCalled();
});

it("saves profile edits and returns to the read-only profile", async () => {
  const account = completedProfile(user("student@wvsu.edu.ph"));
  auth.getUser.mockResolvedValue({ data: { user: account } });
  const fetchMock = vi.fn().mockImplementation(async (_url, options) => ({
    ok: true, json: async () => ({ ...account, user_metadata: JSON.parse(options.body).data }),
  }));
  vi.stubGlobal("fetch", fetchMock);
  await open("/", account, true);
  const ui = userEvent.setup();
  await ui.click(await screen.findByRole("link", { name: "Your profile, Ana Cruz" }));
  await ui.click(screen.getByRole("link", { name: "Edit your information" }));
  const first = screen.getByRole("textbox", { name: "First name" });
  await ui.clear(first);
  await ui.type(first, "Maria");
  await ui.click(screen.getByRole("button", { name: "Continue" }));
  await ui.click(screen.getByRole("button", { name: "Continue" }));
  await ui.click(screen.getByRole("button", { name: "Save changes" }));
  expect(await screen.findByRole("heading", { name: "Your profile" })).toBeInTheDocument();
  expect(screen.getByText("Maria Cruz")).toBeInTheDocument();
  expect(JSON.parse(fetchMock.mock.calls[0][1].body).data.wayfinder_profile.consent).toBe(true);
});

it("starts Google OAuth with a same-origin return URL", async () => {
  auth.signInWithOAuth.mockResolvedValue({ error: null });
  await open("/login");
  await userEvent.click(await screen.findByRole("button", { name: "Continue with Google" }));
  expect(auth.signInWithOAuth).toHaveBeenCalledWith({
    provider: "google",
    options: { redirectTo: `${window.location.origin}/login`, queryParams: { hd: "wvsu.edu.ph", prompt: "select_account" } },
  });
});

it("accepts a WVSU Google callback and shows the authenticated account", async () => {
  await open("/login?code=example", user("student@wvsu.edu.ph"));
  expect(await screen.findByRole("heading", { name: "About you" })).toBeInTheDocument();
  expect(screen.getByText("student@wvsu.edu.ph")).toBeInTheDocument();
  expect(auth.exchangeCodeForSession).toHaveBeenCalledOnce();
  await userEvent.click(screen.getByRole("button", { name: "Use another account" }));
  expect(await screen.findByText("You’re logged out.")).toBeInTheDocument();
});

it("rejects a personal Google account after the callback", async () => {
  await open("/login?code=example", user("student@gmail.com"));
  expect(await screen.findByRole("alert")).toHaveTextContent("Sign in with your @wvsu.edu.ph Google account.");
  expect(auth.signOut).toHaveBeenCalledWith({ scope: "local" });
  expect(window.location.search).toBe("");
});

it("scopes timetable reads to the current account and discards a stale response", async () => {
  const first = user("first@wvsu.edu.ph"), second = user("second@wvsu.edu.ph");
  const row = (subject: string) => ({
    id: subject, subject, weekday: 1, start_time: "09:00", end_time: "10:00", room_code_raw: "QH 1",
  });
  type Result = { data: ReturnType<typeof row>[] };
  let completeFirst!: (result: Result) => void;
  const firstRead = new Promise<Result>(resolve => { completeFirst = resolve; });
  const owners: string[] = [];
  from.mockImplementation(() => {
    let owner = "";
    const query = {
      select: () => query,
      eq: (column: string, value: string) => {
        expect(column).toBe("user_id");
        owners.push(value);
        owner = value;
        return query;
      },
      order: () => query,
      range: () => query,
      abortSignal: () => owner === first.id ? firstRead : Promise.resolve({ data: [row("BIO 210 Second class")] }),
    };
    return query;
  });
  const switchAccount = await open("/schedule?view=week&day=1");
  await switchAccount(first);
  await waitFor(() => expect(owners).toEqual([first.id]));
  await switchAccount(second);
  expect(await screen.findByText("Second class")).toBeInTheDocument();
  await act(async () => completeFirst({ data: [row("CHEM 210 First class")] }));
  expect(owners).toEqual([first.id, second.id]);
  expect(screen.queryByText("First class")).not.toBeInTheDocument();
  await switchAccount(null);
  expect(screen.queryByText("Second class")).not.toBeInTheDocument();
  expect(localStorage.getItem("wf-live-state-v1")).not.toContain("Second class");
});

it("refreshes on schedule entry, manual refresh, and foreground without overlapping reads", async () => {
  const account = completedProfile(user("student@wvsu.edu.ph"));
  const titles = ["Original class", "Entry refresh", "Manual refresh", "Foreground refresh"];
  let queued: (() => void) | undefined;
  let loads = 0;
  from.mockImplementation(() => {
    const query = {
      select: () => query, eq: () => query, order: () => query, range: () => query,
      abortSignal: () => {
        const part = loads++;
        const data = { data: titles[part] ? [{ id: "class-1", subject: `BIO 210 ${titles[part]}`, weekday: 1,
          start_time: "09:00", end_time: "10:00", room_code_raw: "QH 1" }] : [] };
        if (part !== 3) return Promise.resolve(data);
        return new Promise(resolve => { queued = () => resolve(data); });
      },
    };
    return query;
  });
  const switchAccount = await open("/home");
  await switchAccount(account);
  await waitFor(() => expect(loads).toBe(1));
  const ui = userEvent.setup();
  await ui.click(screen.getByRole("link", { name: "Schedule" }));
  await ui.click(screen.getByRole("tab", { name: "Week" }));
  await ui.click(screen.getByRole("tab", { name: /Monday/ }));
  expect(await screen.findByText("Entry refresh")).toBeInTheDocument();
  await ui.click(screen.getByRole("button", { name: "Refresh timetable" }));
  expect(await screen.findByText("Manual refresh")).toBeInTheDocument();
  await act(async () => {
    window.dispatchEvent(new Event("focus"));
    document.dispatchEvent(new Event("visibilitychange"));
  });
  await waitFor(() => expect(queued).toBeDefined());
  expect(loads).toBe(4);
  await act(async () => queued?.());
  expect(await screen.findByText("Foreground refresh")).toBeInTheDocument();
  await ui.click(screen.getByRole("link", { name: /BIO 210.*Foreground refresh/ }));
  await ui.click(screen.getByRole("button", { name: "Edit class details" }));
  const description = screen.getByRole("textbox", { name: "Description" });
  await ui.clear(description);
  await ui.type(description, "Unsaved timetable edit");
  await act(async () => window.dispatchEvent(new Event("focus")));
  expect(loads).toBe(5);
  expect(description).toHaveValue("Unsaved timetable edit");
});

it("saves authenticated class details and professor edits through their separate RPCs", async () => {
  const account = completedProfile(user("student@wvsu.edu.ph"));
  const rows = [
    { id: "meeting-1", weekday: 1, room_code_raw: "QH 1", professor_name: "Prof. Cruz" },
    { id: "meeting-2", weekday: 3, room_code_raw: "NAB 201", professor_name: "Prof. Reyes" },
  ].map(row => ({ ...row, subject: "BIO 210 Biology", start_time: "09:00", end_time: "10:00" }));
  from.mockImplementation(() => {
    const query = {
      select: () => query, eq: () => query, order: () => query, range: () => query,
      abortSignal: async () => ({ data: rows }),
    };
    return query;
  });
  rpc.mockResolvedValue({ error: null });
  const switchAccount = await open("/class/BIO%20210/1");
  await switchAccount(account);
  const ui = userEvent.setup();
  await ui.click(await screen.findByRole("button", { name: "Edit class details" }));
  await ui.clear(screen.getByLabelText("Room / classroom code"));
  await ui.type(screen.getByLabelText("Room / classroom code"), "ICT 306");
  await ui.click(screen.getByRole("button", { name: "Save changes" }));
  await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
  expect(rpc).toHaveBeenNthCalledWith(1, "edit_timetable_class", {
    expected_user: account.id, meeting_ids: ["meeting-1", "meeting-2"], target_meeting: "meeting-2",
    new_subject: "BIO 210 Biology", new_room: "ICT 306", change_professor: false,
  });
  await ui.click(screen.getByRole("button", { name: "Edit professor, Prof. Reyes" }));
  await ui.clear(screen.getByLabelText("Professor name"));
  await ui.click(screen.getByRole("button", { name: "Save changes" }));
  await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
  expect(rpc).toHaveBeenNthCalledWith(2, "set_timetable_professor", {
    expected_user: account.id, meeting_ids: ["meeting-1", "meeting-2"], professor: null,
  });
});
