import { createClient, type User } from "@supabase/supabase-js";
import { useEffect, useState } from "react";

const domain = "wvsu.edu.ph";
const url = import.meta.env.VITE_SUPABASE_URL;
const key = import.meta.env.VITE_SUPABASE_ANON_KEY;
let client: ReturnType<typeof createClient> | undefined;
let callback: Promise<string | null> | undefined;

function authClient() {
  return client ??= createClient(url!, key!, {
    auth: { flowType: "pkce", detectSessionInUrl: false, storageKey: "wayfinder-student-auth" },
  });
}

export function studentEmail(user?: User): string | null {
  const email = user?.email;
  return email && user.email_confirmed_at && user.app_metadata.provider === "google"
    && /^[^@]+@wvsu\.edu\.ph$/i.test(email) ? email : null;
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
  const [email, setEmail] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [pending, setPending] = useState(enabled);
  useEffect(() => {
    if (!enabled) return;
    let active = true;
    const { data: { subscription } } = authClient().auth.onAuthStateChange((_, session) => {
      if (active) setEmail(studentEmail(session?.user));
    });
    void finishCallback().then(async (message) => {
      const { data } = await authClient().auth.getSession();
      if (active) {
        setEmail(studentEmail(data.session?.user));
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
  return { enabled, email, error, pending, signIn, signOut };
}
