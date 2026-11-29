// Shared response types and pure retrieval/grounding rules.
export type Lang = "en" | "tl" | "hil";
export type SourceType = "place" | "process" | "faculty";
export interface Citation { type: SourceType; id: string; label: string }
export interface GuideAnswer { answer: string; lang: Lang; citations: Citation[]; grounded: boolean }
export interface Evidence extends Citation {
  terms?: string[];
  roomCode?: string;
  publicText: Record<Lang, string>;
}

export const MAX_QUESTION = 500;
export const isLang = (x: unknown): x is Lang => x === "en" || x === "tl" || x === "hil";
export const isObject = (value: unknown): value is Record<string, unknown> =>
  Boolean(value && typeof value === "object" && !Array.isArray(value));

const STOP = new Set((
  "the a an is are where what how do does i my to of in on at for and or can find get go please tell me about " +
  "saan ang ng sa mga ko ako paano po ba makikita makuha dito doon ano sang diin kag kun paagi ako ka nimo asa " +
  "campus wvsu university room classroom code floor level step year building office place map location faculty teacher professor process"
).split(" "));
const normalize = (s: string) => s.toLowerCase().normalize("NFKD").replace(/\p{M}/gu, "").replace(/[^a-z0-9]+/g, " ").trim();
const compact = (s: string) => normalize(s).replace(/ /g, "");

export function keywords(q: string): string[] {
  return [...new Set(normalize(q).split(" ").filter((w) => w.length >= 2 && !STOP.has(w)))];
}

export function pickContext(records: Evidence[], q: string) {
  const question = normalize(q);
  const terms = keywords(q);
  const codes = [...question.matchAll(/\b([a-z]{1,6})\s?(\d{1,4}[a-z]?)\b/g)]
    .filter((match) => !STOP.has(match[1]))
    .map((match) => compact(match[0]));
  if (codes.length) {
    const matches = records.filter((r) => r.roomCode && codes.includes(compact(r.roomCode)));
    // Do not offer another room from the same building when any requested code is absent.
    if (!codes.every((code) => matches.some((r) => compact(r.roomCode!) === code))) return [];
    return matches.slice(0, 6);
  }
  if (!terms.length) return [];
  return records.map((record) => {
    const names = normalize([record.label, ...(record.terms ?? [])].join(" "));
    const title = normalize(record.label);
    const nameTokens = new Set(names.split(" "));
    const detail = new Set(normalize(record.publicText.en).split(" "));
    const score = terms.reduce((n, word) => n + (nameTokens.has(word) ? 5 : detail.has(word) ? 1 : 0), 0)
      + (title.length > 2 && ` ${question} `.includes(` ${title} `) ? 8 : 0);
    return { record, score };
  }).filter((item) => item.score > 0)
    .sort((a, b) => b.score - a.score || a.record.label.localeCompare(b.record.label))
    .slice(0, 6).map(({ record }) => record);
}

export const noEvidence: Record<Lang, string> = {
  en: "I couldn’t find enough verified WVSU information to answer that.",
  tl: "Wala akong nahanap na sapat na beripikadong impormasyon mula sa WVSU para masagot iyan.",
  hil: "Wala ako sing nakita nga bastante nga napamatud-an nga impormasyon halin sa WVSU para masabat ina.",
};
const intro: Record<Lang, string> = {
  en: "From verified WVSU records",
  tl: "Mula sa mga beripikadong tala ng WVSU",
  hil: "Halin sa napamatud-an nga mga rekord sang WVSU",
};

export function requestContext(records: Evidence[], q: string, lang: Lang) {
  return {
    question: q,
    sources: records.map((record, index) => ({
      ref: String(index + 1),
      type: record.type,
      label: record.label,
      facts: record.publicText[lang],
    })),
  };
}

// The model can select records but cannot supply any text, labels, URLs, or claims for the user.
export function renderAnswer(selection: unknown, records: Evidence[], lang: Lang): GuideAnswer {
  const empty = { answer: noEvidence[lang], lang, grounded: false, citations: [] };
  if (!isObject(selection) || !Array.isArray(selection.refs) || selection.refs.length > 3) return empty;
  const allowed = new Map(records.map((record, i) => [String(i + 1), record]));
  if (!selection.refs.every((ref) => typeof ref === "string" && allowed.has(ref))) return empty;
  const selected = [...new Set<string>(selection.refs)].map((ref) => allowed.get(ref)!);
  if (!selected.length) return empty;
  return {
    answer: [intro[lang], ...selected.map((record) => `${record.label}\n${record.publicText[lang]}`)].join("\n\n"),
    lang,
    grounded: true,
    citations: selected.map(({ type, id, label }) => ({ type, id, label })),
  };
}
