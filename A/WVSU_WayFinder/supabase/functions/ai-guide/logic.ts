// Shared response types and pure retrieval/grounding rules.
export type Lang = "en" | "tl" | "hil";
export type LanguageChoice = Lang | "auto";
export type SourceType = "place" | "process" | "faculty";
export interface Citation { type: SourceType; id: string; label: string; location?: string; floor?: number }
export type Intent = "lookup" | "location" | "identity" | "requirements" | "procedure";
export interface ConversationContext {
  intent: Intent;
  choices: boolean;
  refs: Pick<Citation, "type" | "id">[];
  lang?: Lang;
}
export type FallbackReason = "provider_timeout" | "provider_unavailable" | "invalid_output" | "rate_limited";
export interface GuideAnswer {
  answer: string;
  lang: Lang;
  citations: Citation[];
  grounded: boolean;
  answerMode?: "ai" | "records";
  fallbackReason?: FallbackReason;
  context?: ConversationContext;
}
interface Located { parent?: string; parentId?: string; floor?: number; qualifierAliases?: string[] }
export type Evidence =
  | (Citation & Located & { type: "place"; kind: string; shortName?: string; aliases?: string[];
      roomCode?: string; roomLabel?: string; hasMapLocation?: boolean })
  | (Citation & Located & { type: "faculty"; position?: string; college?: string; office?: string })
  | (Citation & { type: "process"; summary?: string; before?: string; requirements: string[]; steps: string[] });

export const MAX_QUESTION = 500;
export const isLang = (x: unknown): x is Lang => x === "en" || x === "tl" || x === "hil";
export const isObject = (value: unknown): value is Record<string, unknown> =>
  Boolean(value && typeof value === "object" && !Array.isArray(value));

export function readContext(value: unknown): ConversationContext | undefined {
  if (!isObject(value) || !Object.keys(value).every((key) => ["intent", "choices", "refs", "lang"].includes(key)) ||
    (Object.hasOwn(value, "lang") && !isLang(value.lang)) || typeof value.choices !== "boolean" ||
    typeof value.intent !== "string" || !["lookup", "location", "identity", "requirements", "procedure"].includes(value.intent) ||
    !Array.isArray(value.refs) || value.refs.length < 1 || value.refs.length > 3) return;
  const refs = value.refs;
  if (!refs.every((ref) => isObject(ref) && Object.keys(ref).length === 2 &&
    (ref.type === "place" || ref.type === "faculty" || ref.type === "process") &&
    typeof ref.id === "string" && /^[a-zA-Z0-9_-]{1,250}$/.test(ref.id))) return;
  if (new Set(refs.map((ref) => `${ref.type}:${ref.id}`)).size !== refs.length) return;
  return { intent: value.intent as Intent, choices: value.choices, refs, ...(isLang(value.lang) && { lang: value.lang }) } as ConversationContext;
}

const STOP = new Set((
  "the a an is are where what how do does i my to of in on at for and or can find get go please tell me about " +
  "saan ang ng sa mga ko ako paano po ba makikita makuha dito doon ano sang diin kag kun paagi ako ka nimo asa " +
  "campus wvsu university room classroom code floor level step year building office place map location faculty teacher professor process"
).split(" "));
export const normalize = (s: string) => s.toLowerCase().normalize("NFKD").replace(/\p{M}/gu, "").replace(/[^a-z0-9]+/g, " ").trim();

export function keywords(q: string): string[] {
  return [...new Set(normalize(q).split(" ").filter((w) => w.length >= 2 && !STOP.has(w)))];
}

export function detectLanguage(q: string, previous?: Lang): Lang {
  const normalized = normalize(q);
  const words = new Set(normalized.split(" "));
  const score = (markers: string[]) => markers.filter((word) => words.has(word)).length;
  const hil = score(["diin", "sang", "sing", "kag", "ara", "indi", "makadto", "kadto", "pakadto",
    "subong", "maayo", "sin-o", "sin", "gid", "bala", "makapangayo", "ginatawag", "kinahanglan"]) +
    Number(words.has("diin")) + Number(words.has("sang"));
  const tl = score(["saan", "nasaan", "sino", "po", "yung", "iyong", "nito", "makikita", "pupunta", "pumunta",
    "magpunta", "hihingi", "humingi", "kailangan", "matatagpuan", "pwede", "puwede"]) + Number(words.has("saan") || words.has("nasaan"));
  if (hil || tl) return hil >= tl ? "hil" : "tl";
  if (/\b(?:where|what|which|who|how)\b/.test(normalized) &&
    !/\b(?:ano|nga|ang|sa|ba|eto|ito|iyan|ina|ini)\b/.test(normalized)) return "en";
  if (previous) return previous;
  return score(["paano", "ano", "ba", "kung", "pwede"]) ? "tl" : "en";
}
