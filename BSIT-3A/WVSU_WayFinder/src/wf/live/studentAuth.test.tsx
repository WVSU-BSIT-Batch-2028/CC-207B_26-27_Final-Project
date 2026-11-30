import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { BrowserRouter } from "react-router-dom";
import { afterEach, expect, it, vi } from "vitest";
import type { User } from "@supabase/supabase-js";

const auth = vi.hoisted(() => ({
  onAuthStateChange: vi.fn(),
  getSession: vi.fn(),
  signInWithOAuth: vi.fn(),
  exchangeCodeForSession: vi.fn(),
  signOut: vi.fn(),
}));
vi.mock("@supabase/supabase-js", () => ({ createClient: () => ({ auth }) }));

const user = (email: string) => ({ email, email_confirmed_at: "2026-11-30", app_metadata: { provider: "google" } } as User);

afterEach(() => {
  vi.resetAllMocks();
  vi.resetModules();
  vi.unstubAllEnvs();
  window.history.replaceState(null, "", "/");
});

async function open(path: string, account?: User) {
  vi.stubEnv("VITE_SUPABASE_URL", "https://wayfinder.example.test");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "public-test-key");
  window.history.replaceState(null, "", path);
  auth.getSession.mockResolvedValue({ data: { session: null } });
  auth.onAuthStateChange.mockImplementation((notify) => {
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
}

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
  await userEvent.click(await screen.findByRole("link", { name: "Profile" }));
  expect(screen.getByText("Signed in as student@wvsu.edu.ph")).toBeInTheDocument();
  expect(auth.exchangeCodeForSession).toHaveBeenCalledOnce();
  await userEvent.click(screen.getByRole("button", { name: "Log out" }));
  expect(await screen.findByText("You’re logged out.")).toBeInTheDocument();
});

it("rejects a personal Google account after the callback", async () => {
  await open("/login?code=example", user("student@gmail.com"));
  expect(await screen.findByRole("alert")).toHaveTextContent("Sign in with your @wvsu.edu.ph Google account.");
  expect(auth.signOut).toHaveBeenCalledWith({ scope: "local" });
  expect(window.location.search).toBe("");
});
