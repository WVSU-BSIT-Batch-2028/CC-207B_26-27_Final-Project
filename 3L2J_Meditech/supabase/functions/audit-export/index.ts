// Build a CSV of audit records for a signed-in administrator
/// <reference path="../deno-shim.d.ts" />
/// <reference path="../module-shims.d.ts" />
import { createClient } from "@supabase/supabase-js";

const url = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

type AuditExportRow = {
  display_id: string | null;
  created_at: string;
  actor_label: string | null;
  actor_role: string | null;
  event_type: string;
  action: string;
  record_ref: string | null;
  details: unknown;
};

function reply(status: number, body: unknown) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

function csvCell(value: unknown) {
  const text = value == null ? "" : String(value);
  return `"${text.replaceAll('"', '""')}"`;
}

function parseExportRange(body: unknown): { from?: string; to?: string } {
  if (!body || typeof body !== "object" || Array.isArray(body)) return {};
  const record = body as Record<string, unknown>;
  const range: { from?: string; to?: string } = {};
  if (typeof record.from === "string" && record.from) range.from = record.from;
  if (typeof record.to === "string" && record.to) range.to = record.to;
  return range;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST" && req.method !== "GET") {
    return reply(405, { error: "Use GET or POST." });
  }

  const header = req.headers.get("Authorization");
  if (!header) return reply(401, { error: "Sign in before exporting." });

  const userClient = createClient(url, anonKey, {
    global: { headers: { Authorization: header } },
    auth: { persistSession: false },
  });
  const { data: userData, error: userError } = await userClient.auth.getUser();
  if (userError || !userData.user) return reply(401, { error: "Sign in before exporting." });

  const server = createClient(url, serviceKey, { auth: { persistSession: false } });
  const { data: account } = await server
    .from("accounts")
    .select("account_type")
    .eq("id", userData.user.id)
    .maybeSingle();
  if (account?.account_type !== "admin") {
    return reply(403, { error: "Only an administrator can export audit records." });
  }

  const { data: admin } = await server
    .from("admins")
    .select("display_name")
    .eq("account_id", userData.user.id)
    .maybeSingle();

  let range: { from?: string; to?: string } = {};
  if (req.method === "POST") {
    try {
      range = parseExportRange(await req.json());
    } catch {
      range = {};
    }
  }
  const from = typeof range.from === "string" && range.from ? range.from : null;
  const to = typeof range.to === "string" && range.to ? range.to : null;
  if ((from && Number.isNaN(Date.parse(from))) || (to && Number.isNaN(Date.parse(to)))) {
    return reply(400, { error: "Choose a valid date range." });
  }
  if (from && to && Date.parse(from) > Date.parse(to)) {
    return reply(400, { error: "The start date has to be on or before the end date." });
  }

  const base = () =>
    server
      .from("audit_records")
      .select(
        "display_id, created_at, actor_label, actor_role, event_type, action, record_ref, details",
      )
      .order("created_at", { ascending: false });

  const { data: rows, error } = from && to
    ? await base().gte("created_at", from).lte("created_at", to).limit(5000)
    : from
    ? await base().gte("created_at", from).limit(5000)
    : to
    ? await base().lte("created_at", to).limit(5000)
    : await base().limit(5000);
  if (error) return reply(500, { error: "Could not export the audit records." });

  const exportRows = (rows ?? []) as AuditExportRow[];

  const lines = [
    "display_id,created_at,actor_label,actor_role,event_type,action,record_ref,details",
    ...exportRows.map((row) =>
      [
        csvCell(row.display_id),
        csvCell(row.created_at),
        csvCell(row.actor_label),
        csvCell(row.actor_role),
        csvCell(row.event_type),
        csvCell(row.action),
        csvCell(row.record_ref),
        csvCell(JSON.stringify(row.details ?? {})),
      ].join(",")
    ),
  ];

  await server.rpc("log_audit", {
    p_actor_id: userData.user.id,
    p_actor_label: admin?.display_name ?? "Admin",
    p_actor_role: "admin",
    p_event: "data_export",
    p_action: "Exported audit records as CSV",
    p_record_ref: "audit_records",
    p_details: { row_count: exportRows.length, from, to },
  });

  return reply(200, { csv: lines.join("\n") });
});