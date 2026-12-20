// =====================================================================
// delete-account — permanently deletes the CALLING user's account.
//
// The app calls this with the user's own login token. The function checks
// that token, deletes the user's avatar photo, then deletes the user with
// the admin API. profiles, favorites and journeys rows are removed
// automatically (on delete cascade). RA 10173: users can erase their data.
//
// Deploy: Dashboard -> Edge Functions -> name `delete-account`.
// Keep "Verify JWT" ON (only logged-in users may call it).
// SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are
// provided by Supabase automatically.
// =====================================================================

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

/** Headers for admin calls with the service role key. */
function adminHeaders(): Record<string, string> {
  const key = env("SUPABASE_SERVICE_ROLE_KEY");
  const h: Record<string, string> = { apikey: key, "Content-Type": "application/json" };
  if (key.startsWith("eyJ")) h.Authorization = `Bearer ${key}`;
  return h;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Use POST." }, 405);

  // 1. Who is calling? (Never trust a user id sent in the body.)
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const userRes = await fetch(`${env("SUPABASE_URL")}/auth/v1/user`, {
    headers: { apikey: env("SUPABASE_ANON_KEY"), Authorization: `Bearer ${token}` },
  });
  if (!userRes.ok) return json({ error: "Please log in again." }, 401);
  const user = await userRes.json();
  const uid: string = user.id;

  try {
    // 2. Remove the avatar photo (storage files are not cascaded).
    await fetch(`${env("SUPABASE_URL")}/storage/v1/object/avatars`, {
      method: "DELETE",
      headers: adminHeaders(),
      body: JSON.stringify({ prefixes: [`${uid}/avatar.jpg`] }),
    });

    // 3. Delete the user; their rows go with it.
    const del = await fetch(`${env("SUPABASE_URL")}/auth/v1/admin/users/${uid}`, {
      method: "DELETE",
      headers: adminHeaders(),
    });
    if (!del.ok) throw new Error(`delete user: ${del.status} ${await del.text()}`);

    return json({ ok: true });
  } catch (err) {
    console.error(err);
    return json({ error: "Could not delete the account. Please try again." }, 500);
  }
});
