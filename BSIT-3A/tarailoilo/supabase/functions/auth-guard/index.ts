// =====================================================================
// auth-guard — email + password login with a per-account lockout.
//
// The app sends { email, password } here instead of logging in directly.
// After 5 wrong passwords for the same email, that email is locked for
// 15 minutes. On success this returns the Supabase session, which the app
// stores with auth.setSession(). The Google Authenticator code is checked
// afterwards in the app (Supabase MFA), not here.
//
// Deploy: Dashboard -> Edge Functions -> name `auth-guard`, and turn OFF
// "Verify JWT" (users are not logged in yet when they call it).
// SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are
// provided by Supabase automatically.
//
// shortcut: a user could still call Supabase Auth directly and skip this
// lockout; Supabase's own rate limits cover that path.
// =====================================================================

const MAX_FAILED = 5;
const LOCK_MINUTES = 15;

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

const env = (name: string) => Deno.env.get(name) ?? "";

/** PostgREST call with the service role (bypasses RLS on login_attempts). */
function db(path: string, init: RequestInit = {}): Promise<Response> {
  const key = env("SUPABASE_SERVICE_ROLE_KEY");
  const headers: Record<string, string> = { apikey: key, "Content-Type": "application/json" };
  if (key.startsWith("eyJ")) headers.Authorization = `Bearer ${key}`;
  return fetch(`${env("SUPABASE_URL")}/rest/v1/${path}`, {
    ...init,
    headers: { ...headers, ...(init.headers as Record<string, string> ?? {}) },
  });
}

type Attempt = { email: string; failed_count: number; locked_until: string | null };

async function readAttempt(email: string): Promise<Attempt | null> {
  const res = await db(`login_attempts?email=eq.${encodeURIComponent(email)}&select=*`);
  if (!res.ok) throw new Error(`read login_attempts: ${res.status} ${await res.text()}`);
  const rows = (await res.json()) as Attempt[];
  return rows[0] ?? null;
}

async function saveAttempt(row: Attempt): Promise<void> {
  const res = await db("login_attempts?on_conflict=email", {
    method: "POST",
    headers: { Prefer: "resolution=merge-duplicates,return=minimal" },
    body: JSON.stringify({ ...row, updated_at: new Date().toISOString() }),
  });
  if (!res.ok) throw new Error(`save login_attempts: ${res.status} ${await res.text()}`);
}

async function clearAttempt(email: string): Promise<void> {
  await db(`login_attempts?email=eq.${encodeURIComponent(email)}`, { method: "DELETE" });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Use POST." }, 405);

  let email = "";
  let password = "";
  try {
    const body = await req.json();
    email = String(body.email ?? "").trim().toLowerCase();
    password = String(body.password ?? "");
  } catch {
    return json({ error: "Invalid request." }, 400);
  }
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || password.length === 0) {
    return json({ error: "Enter your email and password." }, 400);
  }

  try {
    // 1. Locked?
    const attempt = await readAttempt(email);
    const lockedUntil = attempt?.locked_until ? new Date(attempt.locked_until) : null;
    if (lockedUntil && lockedUntil > new Date()) {
      const minutes = Math.ceil((lockedUntil.getTime() - Date.now()) / 60000);
      return json({
        error: `Too many failed attempts. Try again in ${minutes} minute${minutes === 1 ? "" : "s"}.`,
        locked_until: lockedUntil.toISOString(),
      }, 423);
    }

    // 2. Check the password with Supabase Auth.
    const authRes = await fetch(`${env("SUPABASE_URL")}/auth/v1/token?grant_type=password`, {
      method: "POST",
      headers: { apikey: env("SUPABASE_ANON_KEY"), "Content-Type": "application/json" },
      body: JSON.stringify({ email, password }),
    });
    const authBody = await authRes.json();

    if (authRes.ok) {
      await clearAttempt(email);
      return json({ session: authBody });
    }

    // 3. Count only wrong email/password, not other errors.
    if (authBody.error_code !== "invalid_credentials") {
      return json({ error: authBody.msg ?? authBody.error_description ?? "Login failed." }, authRes.status);
    }
    const failed = (lockedUntil ? 0 : attempt?.failed_count ?? 0) + 1;
    if (failed >= MAX_FAILED) {
      await saveAttempt({
        email,
        failed_count: 0,
        locked_until: new Date(Date.now() + LOCK_MINUTES * 60000).toISOString(),
      });
      return json({ error: `Too many failed attempts. Try again in ${LOCK_MINUTES} minutes.` }, 423);
    }
    await saveAttempt({ email, failed_count: failed, locked_until: null });
    const left = MAX_FAILED - failed;
    return json({
      error: `Incorrect email or password. ${left} attempt${left === 1 ? "" : "s"} left.`,
    }, 401);
  } catch (err) {
    console.error(err);
    return json({ error: "Login is unavailable right now. Please try again." }, 500);
  }
});
