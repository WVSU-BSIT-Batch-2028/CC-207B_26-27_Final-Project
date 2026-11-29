// Shared response types and pure retrieval/grounding rules.
export type Lang = "en" | "tl" | "hil";
export type LanguageChoice = Lang | "auto";
export type SourceType = "place" | "process" | "faculty";
export interface Citation { type: SourceType; id: string; label: string }
export type FallbackReason = "provider_timeout" | "provider_unavailable" | "invalid_output" | "rate_limited";
export interface GuideAnswer {
  answer: string;
  lang: Lang;
  citations: Citation[];
  grounded: boolean;
  answerMode?: "ai" | "records";
  fallbackReason?: FallbackReason;
}
interface Located { parent?: string; floor?: number }
export type Evidence =
  | (Citation & Located & { type: "place"; kind: string; shortName?: string; roomCode?: string })
  | (Citation & Located & { type: "faculty"; position?: string; college?: string; office?: string })
  | (Citation & { type: "process"; summary?: string; before?: string; requirements: string[]; steps: string[] });

export const MAX_QUESTION = 500;
export const isLang = (x: unknown): x is Lang => x === "en" || x === "tl" || x === "hil";
export const isObject = (value: unknown): value is Record<string, unknown> =>
  Boolean(value && typeof value === "object" && !Array.isArray(value));

const STOP = new Set((
  "the a an is are where what how do does i my to of in on at for and or can find get go please tell me about " +
  "saan ang ng sa mga ko ako paano po ba makikita makuha dito doon ano sang diin kag kun paagi ako ka nimo asa " +
  "campus wvsu university room classroom code floor level step year building office place map location faculty teacher professor process"
).split(" "));
export const normalize = (s: string) => s.toLowerCase().normalize("NFKD").replace(/\p{M}/gu, "").replace(/[^a-z0-9]+/g, " ").trim();

export function keywords(q: string): string[] {
  return [...new Set(normalize(q).split(" ").filter((w) => w.length >= 2 && !STOP.has(w)))];
}

export function detectLanguage(q: string): Lang {
  const words = new Set(normalize(q).split(" "));
  const score = (markers: string[]) => markers.filter((word) => words.has(word)).length;
  const hil = score(["diin", "sang", "sing", "kag", "ara", "indi", "makadto", "kadto", "pakadto",
    "subong", "maayo", "sin-o", "sin", "gid", "bala", "makapangayo", "ginatawag", "kinahanglan"]) +
    Number(words.has("diin")) + Number(words.has("sang"));
  const tl = score(["saan", "nasaan", "sino", "po", "yung", "iyong", "nito", "makikita", "pupunta", "pumunta",
    "magpunta", "hihingi", "humingi", "kailangan", "matatagpuan", "pwede", "puwede"]) + Number(words.has("saan") || words.has("nasaan"));
  if (hil || tl) return hil >= tl ? "hil" : "tl";
  return score(["paano", "ano", "ba", "kung", "pwede"]) ? "tl" : "en";
}
