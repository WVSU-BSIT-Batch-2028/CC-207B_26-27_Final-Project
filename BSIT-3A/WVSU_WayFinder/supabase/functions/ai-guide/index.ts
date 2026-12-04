import { createGuideHandler } from "./handler.ts";

const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
let publishableKeys: string[] = [];
try {
  const entries: unknown = JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS") ?? "{}");
  if (entries && typeof entries === "object") {
    publishableKeys = Object.values(entries).filter((key): key is string =>
      typeof key === "string" && key.startsWith("sb_publishable_"));
  }
} catch { /* Use the legacy public key if configured. */ }

Deno.serve(createGuideHandler({
  supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "",
  publicKeys: [anonKey, ...publishableKeys].filter(Boolean),
  geminiKey: Deno.env.get("GEMINI_API_KEY") ?? "",
  edgeRegion: Deno.env.get("SB_REGION"),
  denoVersion: Deno.version.deno,
}));
