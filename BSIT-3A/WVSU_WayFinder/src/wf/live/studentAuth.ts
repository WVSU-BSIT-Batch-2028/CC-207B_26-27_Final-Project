import { createClient, type User } from "@supabase/supabase-js";
import { useEffect, useState } from "react";
import type { StudentDatabase } from "./account";

const domain = "wvsu.edu.ph";
const url = import.meta.env.VITE_SUPABASE_URL;
const key = import.meta.env.VITE_SUPABASE_ANON_KEY;
let client: ReturnType<typeof createClient<StudentDatabase>> | undefined;
let callback: Promise<string | null> | undefined;

export function authClient() {
  return client ??= createClient<StudentDatabase>(url!, key!, {
    auth: { flowType: "pkce", detectSessionInUrl: false, storageKey: "wayfinder-student-auth" },
  });
}

export function studentEmail(user?: User): string | null {
  const email = user?.email;
  return email && user.email_confirmed_at && user.app_metadata.provider === "google"
    && /^[^@]+@wvsu\.edu\.ph$/i.test(email) ? email : null;
}

export async function saveAccountMetadata(owner: string, profile: object) {
  const { data: { session }, error } = await authClient().auth.getSession();
  if (error || session?.user.id !== owner || !studentEmail(session.user)) {
    throw new Error("Your account changed.");
  }
  // Bind the write to this session's token even if another tab switches accounts.
  const response = await fetch(`${url!.replace(/\/$/, "")}/auth/v1/user`, {
    method: "PUT",
    headers: { apikey: key!, Authorization: `Bearer ${session.access_token}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      data: { wayfinder_profile: { ...session.user.user_metadata.wayfinder_profile, ...profile } },
    }),
  });
  if (!response.ok) throw new Error("Could not save your profile.");
  const user: User = await response.json();
  if (user.id !== owner || !studentEmail(user)) throw new Error("Your account changed.");
  return user;
}

function finishCallback() {
  const location = new URL(window.location.href);
  if (location.pathname !== "/login") return Promise.resolve(null);
  const code = location.searchParams.get("code");
  const denied = location.searchParams.has("error");
  if (!code && !denied) return callback ?? Promise.resolve(null);
  if (callback) return callback;

  for (const param of ["code", "error", "error_code", "error_description"]) location.searchParams.delete(param);
  window.history.replaceState(window.history.state, "", location);
  callback = (async () => {
    if (!code || denied) return "Google sign-in couldn’t be completed. Try again.";
    const { data, error } = await authClient().auth.exchangeCodeForSession(code);
    if (error) return "Google sign-in couldn’t be completed. Try again.";
    if (studentEmail(data.user ?? undefined)) return null;
    await authClient().auth.signOut({ scope: "local" });
    return "Sign in with your @wvsu.edu.ph Google account.";
  })().catch(() => "Google sign-in couldn’t be completed. Try again.");
  return callback;
}

export function useStudentAuth(live: boolean) {
  const enabled = Boolean(live && url && key && !key.startsWith("sb_secret_"));
  const [{ user, accountVersion }, setAccount] = useState<{ user: User | null; accountVersion: number }>({ user: null, accountVersion: 0 });
  const [error, setError] = useState<string | null>(null);
  const [pending, setPending] = useState(enabled);
  useEffect(() => {
    if (!enabled) return;
    let active = true;
    let revision = 0;
    let eventOwner: string | null | undefined;
    const accept = (value?: User) => {
      const next = value && studentEmail(value) ? value : null;
      setAccount(current => ({ user: next, accountVersion: current.accountVersion + Number(current.user?.id !== next?.id) }));
    };
    const { data: { subscription } } = authClient().auth.onAuthStateChange((event, session) => {
      if (event === "INITIAL_SESSION") return;
      if (!active) return;
      const next = session?.user;
      const nextOwner = next && studentEmail(next) ? next.id : null;
      if (event === "SIGNED_IN" && eventOwner === nextOwner) return;
      eventOwner = nextOwner;
      revision++;
      accept(next);
    });
    void finishCallback().then(async (message) => {
      const beforeRestore = revision;
      const { data } = await authClient().auth.getSession();
      const session = data.session;
      const requested = revision;
      const compatible = beforeRestore === requested || eventOwner === (session?.user.id ?? null);
      let restored = session?.user;
      if (active && compatible && session?.access_token) {
        // A profile update on this or another client can be newer than the cached session.
        let timer: ReturnType<typeof setTimeout> | undefined;
        try {
          const result = await Promise.race([
            authClient().auth.getUser(session.access_token),
            new Promise<null>(resolve => { timer = setTimeout(() => resolve(null), 4000); }),
          ]);
          if (result?.data.user && result.data.user.id === restored?.id) restored = result.data.user;
        } catch { /* Keep the restored profile when the network is unavailable. */ }
        finally { clearTimeout(timer); }
      }
      if (active) {
        if (compatible && requested === revision) {
          eventOwner = restored && studentEmail(restored) ? restored.id : null;
          accept(restored);
        }
        if (message) setError(message);
        setPending(false);
      }
    }).catch(() => {
      if (active) {
        setError("Couldn’t restore Google sign-in. Try again.");
        setPending(false);
      }
    });
    return () => { active = false; subscription.unsubscribe(); };
  }, [enabled]);

  async function signIn() {
    if (!enabled) return;
    setPending(true);
    setError(null);
    try {
      const { error } = await authClient().auth.signInWithOAuth({
        provider: "google",
        options: { redirectTo: new URL("/login", window.location.origin).href, queryParams: { hd: domain, prompt: "select_account" } },
      });
      if (!error) return;
    } catch { /* Render the same retryable status for network and provider failures. */ }
    setError("Couldn’t start Google sign-in. Try again.");
    setPending(false);
  }

  async function signOut() {
    setError(null);
    try {
      const { error } = await authClient().auth.signOut({ scope: "local" });
      if (!error) return true;
    } catch { /* Keep the current account visible if sign-out fails. */ }
    setError("Couldn’t sign out. Try again.");
    return false;
  }
  const refreshProfile = (updated: User) => setAccount(current => current.user?.id === updated.id ? { ...current, user: updated } : current);
  return { enabled, user, accountVersion, email: studentEmail(user ?? undefined), error, pending, signIn, signOut, refreshProfile };
}
