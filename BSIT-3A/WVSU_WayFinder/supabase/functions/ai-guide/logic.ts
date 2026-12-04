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
  navigation?: NavigationContext;
  clarification?: NavigationClarificationContext;
  processStep?: number;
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
  navigation?: GuideNavigation;
  clarification?: GuideClarification;
  process?: GuideProcess;
  processChoices?: ProcessChoice[];
}
export interface ProcessChoice { id: string; label: string }
export interface GuideProcess { version: 1; id: string; source: string; step?: number }
export interface ProcessDetails {
  source: string;
  requirements: { kind: "document" | "note"; text: string }[];
  steps: { position: number; title: string; action: string; officeId?: string }[];
}
interface Located { parent?: string; parentId?: string; floor?: number; qualifierAliases?: string[] }
export type Evidence =
  | (Citation & Located & { type: "place"; kind: string; shortName?: string; aliases?: string[];
      roomCode?: string; roomLabel?: string; hasMapLocation?: boolean })
  | (Citation & Located & { type: "faculty"; position?: string; college?: string; office?: string })
  | (Citation & { type: "process"; summary?: string; before?: string; requirements: string[]; steps: string[]; details?: ProcessDetails });

export const MAX_QUESTION = 500;
export const isLang = (x: unknown): x is Lang => x === "en" || x === "tl" || x === "hil";
export const isObject = (value: unknown): value is Record<string, unknown> =>
  Boolean(value && typeof value === "object" && !Array.isArray(value));

export function readContext(value: unknown): ConversationContext | undefined {
  if (!isObject(value) || !Object.keys(value).every((key) => ["intent", "choices", "refs", "lang", "navigation", "clarification", "processStep"].includes(key)) ||
    (Object.hasOwn(value, "lang") && !isLang(value.lang)) || typeof value.choices !== "boolean" ||
    typeof value.intent !== "string" || !["lookup", "location", "identity", "requirements", "procedure"].includes(value.intent) ||
    !Array.isArray(value.refs) || value.refs.length > 3) return;
  const navigation = readNavigationContext(value.navigation);
  const clarification = readClarificationContext(value.clarification);
  if (value.clarification !== undefined && (!clarification || value.intent !== "location" ||
    value.choices !== (clarification.target === "destination"))) return;
  if (value.navigation !== undefined && (!navigation || value.choices || value.intent !== "location")) return;
  if (!value.refs.length && navigation?.destination.kind !== "map" &&
    !(clarification?.target === "origin" && clarification.destination.kind === "map")) return;
  const refs = value.refs;
  if (!refs.every((ref) => isObject(ref) && Object.keys(ref).length === 2 &&
    (ref.type === "place" || ref.type === "faculty" || ref.type === "process") &&
    typeof ref.id === "string" && /^[a-zA-Z0-9_-]{1,250}$/.test(ref.id))) return;
  if (new Set(refs.map((ref) => `${ref.type}:${ref.id}`)).size !== refs.length) return;
  if (navigation?.destination.kind === "place" && !refs.some((ref) => ref.type === "place" && ref.id === navigation.destination.id)) return;
  const cited = (place: CampusRef) => place.kind === "map" || refs.some((ref) => ref.type === "place" && ref.id === place.id);
  if (clarification && (clarification.target === "origin" ? !cited(clarification.destination) : !clarification.candidates.every(cited))) return;
  const processStep = value.processStep;
  if (processStep !== undefined && (!isStepPosition(processStep) || value.choices ||
    refs.filter((ref) => ref.type === "process").length !== 1)) return;
  return { intent: value.intent as Intent, choices: value.choices, refs, ...(isLang(value.lang) && { lang: value.lang }),
    ...(processStep !== undefined && { processStep }),
    ...(navigation && { navigation }), ...(clarification && { clarification }) } as ConversationContext;
}

const STOP = new Set((
  "the a an is are where what how do does i my to of in on at for and or can find get go please tell me about " +
  "saan ang ng sa mga ko ako paano po ba makikita makuha dito doon ano sang diin kag kun paagi ako ka nimo asa " +
  "campus wvsu university room classroom code floor level step year building office place map location faculty teacher professor process"
).split(" "));
export const normalize = (s: string) => s.toLowerCase().normalize("NFKD").replace(/\p{M}/gu, "").replace(/[^a-z0-9]+/g, " ").trim();

export function displayCampusLabel(label: string): string {
  return label === label.toUpperCase() ? label.replace(/\b[A-Z]{4,}\b/g, (word) =>
    /^(?:CICT|WVSU|PESCAR|ROTC|CHED|NSTP|SASO)$/.test(word) ? word : word[0] + word.slice(1).toLowerCase()) : label;
}

export function keywords(q: string): string[] {
  return [...new Set(normalize(q).split(" ").filter((w) => w.length >= 2 && !STOP.has(w)))];
}

export function detectLanguage(q: string, previous?: Lang): Lang {
  const normalized = normalize(q);
  const words = new Set(normalized.split(" "));
  const score = (markers: string[]) => markers.filter((word) => words.has(word)).length;
  const hil = score(["diin", "sang", "sing", "kag", "ara", "indi", "makadto", "kadto", "pakadto",
    "subong", "maayo", "sin-o", "sin", "gid", "bala", "makapangayo", "ginatawag", "kinahanglan", "kinahanglanon", "tikang", "tagpila", "san-o", "magkadto", "halin", "kalayo"]) +
    Number(words.has("diin")) + Number(words.has("sang"));
  const tl = score(["saan", "nasaan", "sino", "po", "yung", "iyong", "nito", "makikita", "pupunta", "pumunta",
    "magpunta", "hihingi", "humingi", "kailangan", "matatagpuan", "pwede", "puwede"]) + Number(words.has("saan") || words.has("nasaan"));
  if (hil || tl) return hil >= tl ? "hil" : "tl";
  if (/\b(?:where|what|which|who|how)\b/.test(normalized) &&
    !/\b(?:ano|nga|ang|sa|ba|eto|ito|iyan|ina|ini)\b/.test(normalized)) return "en";
  if (previous) return previous;
  return score(["paano", "ano", "ba", "kung", "pwede"]) ? "tl" : "en";
}

export const mapLocations = {
  "main-gate": { label: "Main Gate", aliases: ["main gate", "main entrance", "entrance main gate", "main gate entrance"], placeId: "landmark-entrance-main-gate" },
  "outline-entrancesecondgate": { label: "Second Gate entrance", aliases: ["second gate", "second gate entrance", "entrance second gate"], placeId: "" },
  "outline-entrancebackgate": { label: "Back Gate entrance", aliases: ["back gate", "back gate entrance", "entrance back gate"], placeId: "" },
} as const;

export type CampusRef = { kind: "place"; id: string } | { kind: "map"; id: keyof typeof mapLocations };
export type NavigationOrigin = CampusRef | { kind: "current" } | { kind: "selected" };
export type NavigationAction = "details" | "choose_start" | "directions" | "current_location" | "floor_plan" | "change_start";
export interface NavigationContext { destination: CampusRef; origin?: NavigationOrigin }
type ClarificationSubject = { target: "origin"; destination: CampusRef } | { target: "destination"; origin?: NavigationOrigin };
export type NavigationClarificationContext = ClarificationSubject & { candidates: CampusRef[] };
export type GuideClarification = ClarificationSubject & { version: 1; options: { ref: CampusRef; label: string }[] };
export interface GuideNavigation extends NavigationContext {
  version: 1;
  destinationLabel: string;
  buildingId?: string;
  buildingLabel?: string;
  indoorKind?: "room" | "office";
  roomCode?: string;
  floor?: number;
  originLabel?: string;
  originBuildingId?: string;
  actions: NavigationAction[];
}

const actions: NavigationAction[] = ["details", "choose_start", "directions", "current_location", "floor_plan", "change_start"];
export const isCampusId = (value: unknown): value is string =>
  typeof value === "string" && /^[a-zA-Z0-9_-]{1,250}$/.test(value);
const isStepPosition = (value: unknown): value is number =>
  typeof value === "number" && Number.isSafeInteger(value) && value > 0 && value <= 2147483647;

export function readProcess(value: unknown, citations: Citation[]): GuideProcess | undefined {
  if (!isObject(value) || value.version !== 1 || !isCampusId(value.id) ||
    !Object.keys(value).every((key) => ["version", "id", "source", "step"].includes(key)) ||
    typeof value.source !== "string" || !value.source.trim() || value.source.length > 1000 ||
    (value.step !== undefined && !isStepPosition(value.step)) ||
    !citations.some(({ type, id }) => type === "process" && id === value.id)) return;
  return { version: 1, id: value.id, source: value.source, step: value.step };
}

export function readProcessChoices(value: unknown, context: ConversationContext | undefined, citations: Citation[]): ProcessChoice[] | undefined {
  if (!context?.choices || context.refs.length < 2 || !Array.isArray(value) || value.length !== context.refs.length) return;
  if (!value.every((item, index) => isObject(item) && Object.keys(item).length === 2 &&
    isCampusId(item.id) && isLabel(item.label) && context.refs[index].type === "process" &&
    context.refs[index].id === item.id && citations.some(({ type, id, label }) =>
      type === "process" && id === item.id && label === item.label))) return;
  return value as ProcessChoice[];
}
const isLabel = (value: unknown): value is string =>
  typeof value === "string" && value.trim().length > 0 && value.length <= 250;
const ref = (value: unknown): value is CampusRef =>
  isObject(value) && Object.keys(value).length === 2 && isCampusId(value.id) &&
  (value.kind === "place" || value.kind === "map" && Object.hasOwn(mapLocations, value.id));
const origin = (value: unknown): value is NavigationOrigin =>
  ref(value) || isObject(value) && (value.kind === "current" || value.kind === "selected") && Object.keys(value).length === 1;

function readClarificationContext(value: unknown): NavigationClarificationContext | undefined {
  if (!isObject(value) || !Array.isArray(value.candidates) || value.candidates.length < 2 || value.candidates.length > 3 ||
    !value.candidates.every(ref) || new Set(value.candidates.map(({ kind, id }) => `${kind}:${id}`)).size !== value.candidates.length) return;
  const { target, candidates, destination, origin: start } = value;
  if (target === "origin" && ref(destination) && Object.keys(value).length === 3) return { target, candidates, destination };
  if (target === "destination" && (start === undefined || origin(start)) &&
    Object.keys(value).every((key) => ["target", "origin", "candidates"].includes(key))) return { target, candidates, origin: start };
}

export function readClarification(value: unknown): GuideClarification | undefined {
  if (!isObject(value) || value.version !== 1 || !Array.isArray(value.options) ||
    !value.options.every((option) => isObject(option) && Object.keys(option).length === 2 && isLabel(option.label))) return;
  const { version, options, ...subject } = value;
  const pending = readClarificationContext({ ...subject, candidates: options.map((option) => option.ref) });
  if (!pending) return;
  const { candidates, ...validatedSubject } = pending;
  return { ...validatedSubject, version, options: candidates.map((ref, index) => ({ ref, label: options[index].label })) };
}

export function clarificationContext({ version: _version, options, ...subject }: GuideClarification): NavigationClarificationContext {
  return { ...subject, candidates: options.map(({ ref }) => ref) };
}

export function readNavigationContext(value: unknown): NavigationContext | undefined {
  if (isObject(value) && Object.keys(value).every((key) => key === "destination" || key === "origin") &&
    ref(value.destination) && (value.origin === undefined || origin(value.origin))) {
    return { destination: value.destination, origin: value.origin };
  }
}

export function readNavigation(value: unknown): GuideNavigation | undefined {
  if (!isObject(value) || value.version !== 1 || !ref(value.destination) || !isLabel(value.destinationLabel) ||
    !Object.keys(value).every((key) => ["version", "destination", "destinationLabel", "origin", "originLabel",
      "originBuildingId", "buildingId", "buildingLabel", "indoorKind", "roomCode", "floor", "actions"].includes(key)) ||
    (value.origin !== undefined && !origin(value.origin)) ||
    ((value.origin?.kind === "place" || value.origin?.kind === "map") && !isLabel(value.originLabel)) ||
    (value.originLabel !== undefined && !isLabel(value.originLabel)) ||
    (value.originBuildingId !== undefined && (value.origin?.kind !== "place" || !isCampusId(value.originBuildingId))) ||
    (value.buildingId !== undefined && !isCampusId(value.buildingId)) ||
    (value.buildingLabel !== undefined && !isLabel(value.buildingLabel)) ||
    (value.indoorKind !== undefined && (value.destination.kind !== "place" || !value.buildingId ||
      value.indoorKind !== "room" && value.indoorKind !== "office")) ||
    (value.roomCode !== undefined && !isLabel(value.roomCode)) ||
    (value.floor !== undefined && !Number.isInteger(value.floor)) ||
    !Array.isArray(value.actions) || value.actions.length < 1 || value.actions.length > actions.length ||
    !value.actions.every((kind) => actions.includes(kind)) || new Set(value.actions).size !== value.actions.length ||
    (value.actions.includes("directions") && (!value.origin || value.origin.kind === "current"))) return;
  return value as unknown as GuideNavigation;
}
