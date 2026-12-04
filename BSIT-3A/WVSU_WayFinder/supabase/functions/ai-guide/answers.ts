import { displayCampusLabel, isObject, type Evidence, type FallbackReason, type GuideAnswer, type Lang } from "./logic.ts";
import type { Intent, Match } from "./retrieval.ts";

const copy = {
  en: {
    none: "I couldn’t find enough verified WVSU information to answer that.",
    clarify: "Which of these did you mean?",
    library: "I couldn’t verify a main library location. Did you mean one of these libraries?",
    at: (name: string) => `in ${name}`,
    floor: (n: number) => `on floor ${n}`,
    place: (name: string, location: string) => [`${name} is ${location}.`, `You’ll find ${name} ${location}.`],
    listed: (name: string) => `The campus directory lists ${name}.`,
    noLocation: "I couldn’t verify a more specific location.",
    mapped: (name: string) => `${name} has a verified campus map location.`,
    code: (code: string) => `The listed room code is ${code}.`,
    office: (name: string, office: string) => [`${name}’s listed office is ${office}.`, `For ${name}, look for ${office}.`],
    faculty: (name: string, position: string, college: string) => `${name} is listed${position ? ` as ${position}` : ""}${college ? ` under ${college}` : " in the faculty directory"}.`,
    requirements: (name: string) => [`For ${name}, have the following ready:`, `Here’s what the guide for ${name} asks you to prepare:`],
    procedure: (name: string) => [`Here’s how to get started with ${name}:`, `The verified guide for ${name} lists these steps:`],
  },
  tl: {
    none: "Wala akong nahanap na sapat na beripikadong impormasyon mula sa WVSU para masagot iyan.",
    clarify: "Alin sa mga ito ang tinutukoy mo?",
    library: "Hindi ko makumpirma ang lokasyon ng pangunahing library. Isa ba sa mga ito ang tinutukoy mo?",
    at: (name: string) => `sa ${name}`,
    floor: (n: number) => `sa palapag na ${n}`,
    place: (name: string, location: string) => [`Nasa ${location.replace(/^sa /, "")} ang ${name}.`, `Makikita mo ang ${name} ${location}.`],
    listed: (name: string) => `Nakalista ang ${name} sa directory ng campus.`,
    noLocation: "Hindi ko makumpirma ang mas tiyak na lokasyon.",
    mapped: (name: string) => `May beripikadong lokasyon ang ${name} sa mapa ng campus.`,
    code: (code: string) => `Ang nakalistang code ng silid ay ${code}.`,
    office: (name: string, office: string) => [`Ang nakalistang opisina ni ${name} ay ${office}.`, `Para kay ${name}, ang nakalistang opisina ay ${office}.`],
    faculty: (name: string, position: string, college: string) => `Nakalista si ${name}${position ? ` bilang ${position}` : ""}${college ? ` sa ${college}` : " sa faculty directory"}.`,
    requirements: (name: string) => [`Para sa ${name}, ihanda ang mga sumusunod:`, `Ito ang kailangang ihanda para sa ${name}:`],
    procedure: (name: string) => [`Ganito magsimula sa ${name}:`, `Ito ang mga nakalistang hakbang para sa ${name}:`],
  },
  hil: {
    none: "Wala ako sing nakita nga bastante nga napamatud-an nga impormasyon halin sa WVSU para masabat ina.",
    clarify: "Diin sa sini ang imo ginatumod?",
    library: "Wala ko nakumpirma ang lugar sang panguna nga library. Isa bala sa sini ang imo ginatumod?",
    at: (name: string) => `sa ${name}`,
    floor: (n: number) => `sa andana nga ${n}`,
    place: (name: string, location: string) => [`Ara ang ${name} ${location}.`, `Makita mo ang ${name} ${location}.`],
    listed: (name: string) => `Nakalista ang ${name} sa directory sang campus.`,
    noLocation: "Wala ko nakumpirma ang mas eksakto nga lugar.",
    mapped: (name: string) => `May napamatud-an nga lugar ang ${name} sa mapa sang campus.`,
    code: (code: string) => `Ang nakalista nga code sang kuwarto amo ang ${code}.`,
    office: (name: string, office: string) => [`Ang nakalista nga opisina ni ${name} amo ang ${office}.`, `Para kay ${name}, ang nakalista nga opisina amo ang ${office}.`],
    faculty: (name: string, position: string, college: string) => `Nakalista si ${name}${position ? ` bilang ${position}` : ""}${college ? ` sa ${college}` : " sa faculty directory"}.`,
    requirements: (name: string) => [`Para sa ${name}, ihanda ang masunod:`, `Ari ang kinahanglan ihanda para sa ${name}:`],
    procedure: (name: string) => [`Ari kon paano magsugod sa ${name}:`, `Ari ang nakalista nga mga tikang para sa ${name}:`],
  },
} satisfies Record<Lang, object>;

function processOptions(record: Extract<Evidence, { type: "process" }>, intent: Intent, lang: Lang) {
  const phrases = copy[lang];
  const requirements = record.requirements.map((item) => `• ${item}`);
  const procedure = record.before ? [record.before, ...record.steps] : record.steps;
  const details = intent === "requirements" || !procedure.length ? requirements : procedure;
  if (!details.length) return record.summary ? [record.summary] : [phrases.listed(record.label)];
  const intros = details === requirements ? phrases.requirements(record.label) : phrases.procedure(record.label);
  // Keep excerpts within the previous context size allowance, and retain complete lines.
  const lines: string[] = [];
  let length = Math.max(...intros.map((intro) => intro.length));
  for (const line of details) {
    if (length + line.length + 1 > 1450) break;
    lines.push(line);
    length += line.length + 1;
  }
  return intros.map((intro) => [intro, ...lines].join("\n"));
}

function optionsFor(record: Evidence, intent: Intent, lang: Lang): { main: string[]; extra?: string } {
  if (record.type === "process") {
    return {
      main: processOptions(record, intent, lang),
      extra: intent === "procedure" && record.requirements.length ?
        processOptions(record, "requirements", lang)[0] : undefined,
    };
  }
  const phrases = copy[lang];
  const location = [record.parent && phrases.at(record.parent), record.floor !== undefined && phrases.floor(record.floor)].filter(Boolean).join(", ");
  if (record.type === "place") {
    const label = displayCampusLabel(record.label);
    const listed = phrases.listed(label);
    return {
      main: location ? phrases.place(label, location) :
        [intent === "location" ? (record.hasMapLocation ? phrases.mapped(label) : `${listed} ${phrases.noLocation}`) : listed],
      extra: record.roomCode && !record.label.includes(record.roomCode) ? phrases.code(record.roomCode) : undefined,
    };
  }
  const office = record.office ? phrases.office(record.label, [record.office, location].filter(Boolean).join(", ")) : undefined;
  if (office && intent === "location") return { main: office };
  return { main: [phrases.faculty(record.label, record.position ?? "", record.college ?? "")], extra: office?.[0] };
}

function distinction(record: Evidence, lang: Lang) {
  const fields = record.type === "place" ? [record.parent, record.floor !== undefined && copy[lang].floor(record.floor)] :
    record.type === "faculty" ? [record.position, record.college, record.office] : [];
  return [record.label, ...fields.filter(Boolean)].join(" · ");
}

const citationsFor = (records: Evidence[]) => records.map((record) => ({
  type: record.type, id: record.id, label: record.label,
  ...(record.type !== "process" && {
    ...(record.parent && { location: record.parent }),
    ...(record.floor !== undefined && { floor: record.floor }),
  }),
}));

export function databaseAnswer(match: Match, lang: Lang, fallbackReason?: FallbackReason): GuideAnswer {
  const { records, disposition, intent } = match;
  const snippets = disposition === "clarify" || disposition === "library_clarification"
    ? [copy[lang][disposition === "clarify" ? "clarify" : "library"], ...records.map((record) => `• ${distinction(record, lang)}`)]
    : records.map((record) => {
      const { main, extra } = optionsFor(record, intent, lang);
      return record.type === "process" && extra ? `${main[0]}\n\n${extra}` : main[0];
    });
  return {
    answer: snippets.join("\n\n") || copy[lang].none,
    grounded: records.length > 0, citations: citationsFor(records), lang, answerMode: "records",
    ...(fallbackReason && { fallbackReason }),
  };
}

export function requestContext(match: Match, q: string, lang: Lang) {
  return {
    question: q, language: lang,
    sources: match.records.map((record, index) => {
      const { main, extra } = optionsFor(record, match.intent, lang);
      return { ref: String(index + 1), type: record.type, label: record.label, answerOptions: main, supplementalPassage: extra };
    }),
  };
}

// Validate each complete passage against the options of its cited record, without trusting model prose.
export function generatedAnswer(selection: unknown, match: Match, lang: Lang): GuideAnswer | undefined {
  if (!isObject(selection) || !Array.isArray(selection.refs) || !Array.isArray(selection.answer) ||
    !selection.refs.length || selection.refs.length > 3 || selection.answer.length !== selection.refs.length ||
    new Set(selection.refs).size !== selection.refs.length || Object.keys(selection).length !== 2) return;
  const records: Evidence[] = [];
  const passages: string[] = [];
  for (const [index, ref] of selection.refs.entries()) {
    if (typeof ref !== "string" || !/^[1-3]$/.test(ref)) return;
    const record = match.records[Number(ref) - 1];
    const passage: unknown = selection.answer[index];
    if (!record || typeof passage !== "string") return;
    const { main, extra } = optionsFor(record, match.intent, lang);
    if (!main.some((option) => passage === option || (extra && passage === `${option}\n\n${extra}`))) return;
    records.push(record);
    passages.push(passage);
  }
  return { answer: passages.join("\n\n"), lang, citations: citationsFor(records), grounded: true, answerMode: "ai" };
}
