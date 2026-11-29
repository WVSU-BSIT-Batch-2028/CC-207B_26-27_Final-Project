import { keywords, normalize, type Evidence } from "./logic.ts";

export type Intent = "lookup" | "location" | "identity" | "requirements" | "procedure";
export interface Match {
  intent: Intent;
  records: Evidence[];
  disposition: "answer" | "direct" | "clarify" | "library_clarification";
}

const filler = new Set(("nasaan matatagpuan makaplagan ngaa sin sino sin o who which whose show located locate there " +
  "you we would could should from please may ara bala gid subong man pwede puwede possible pwedehan paadto makadto kadto pakadto " +
  "ni opisina silid kwarto kuwarto palapag andana room number pa ma " +
  "pumunta pupunta magpunta papunta patungo hihingi humingi makapangayo request requesting apply applying " +
  "requirements requirement document documents kailangan kinahanglan kinahanglanon hakbang tikang procedure need needed " +
  "sir maam miss ms mr dr engr prof adviser someone person department details information located near").split(" "));
const compact = (value: string) => normalize(value).replaceAll(" ", "");
const words = (value: string) => keywords(value.replace(/\bfaculty office\b/gi, "facultyoffice"))
  .filter((word) => !filler.has(word));
const has = (text: string, phrase: string) => ` ${text} `.includes(` ${phrase} `);
const centralLibrary = /^(?:(?:wvsu|main campus|central|university|main) )+(?:library|learning resource[s]? center)$/;
const libraryAlias = /\b(?:silid aklatan|aklatan|bibliyoteka|biblioteca|librarya|libary|libray)\b/g;

function intentFor(question: string): Intent {
  if (/\b(requirements?|documents?|kailangan|kinahanglanon|what (?:do|will) i need)\b/.test(question)) return "requirements";
  if (/\b(how do i|how can i|paano|ano ang paagi|request|apply|mag process|hihingi|humingi|makapangayo)\b/.test(question) &&
    !/\b(how (?:do|can) i (?:get to|find|go to)|paano (?:(?:ako|ko) )?(?:magpunta|pumunta|makadto|makita))\b/.test(question)) return "procedure";
  if (/\b(where|location|located|which floor|saan|nasaan|diin|asa|palapag|andana|papunta|pakadto|makadto|magpunta|pumunta|how (?:do|can) i (?:get to|find|go to))\b/.test(question)) return "location";
  if (/\b(who|sino|sin o)\b/.test(question)) return "identity";
  return "lookup";
}

function names(record: Evidence) {
  const label = normalize(record.label);
  const aliases = [label];
  if (record.type === "place") {
    if (record.shortName) aliases.push(normalize(record.shortName));
    if (record.roomCode) aliases.push(normalize(record.roomCode), compact(record.roomCode));
    const longName = label.replace(/^office of (?:the )?/, "").replace(/ office$/, "");
    if (longName !== label) aliases.push(longName);
    if (/^(?:university )?registrar(?: s)?$/.test(longName)) aliases.push("registrar", "registrars", "registrar s", "uro");
    if (/^(?:student affairs(?: and services)?|office of student affairs(?: and services)?)$/.test(longName)) aliases.push("osa");
  }
  if (record.type !== "faculty") {
    const initials = label.split(" ").filter((word) => !["of", "the", "and"].includes(word));
    if (initials.length >= 3 && initials.length <= 6) aliases.push(initials.map((word) => word[0]).join(""));
    if (record.type === "process" && /\btranscript (?:of records|request)\b/.test(label)) aliases.push("tor", "transcript");
  }
  return [...new Set(aliases.filter(Boolean))];
}

// Accept one insertion, deletion, substitution or adjacent transposition for longer name tokens.
function oneEdit(a: string, b: string): boolean {
  if (Math.min(a.length, b.length) < 5 || Math.abs(a.length - b.length) > 1) return false;
  const i = [...a].findIndex((char, index) => char !== b[index]);
  if (i < 0) return a.length + 1 === b.length;
  const [left, right] = [a.slice(i), b.slice(i)];
  if (a.length !== b.length) return left.slice(a.length > b.length ? 1 : 0) === right.slice(b.length > a.length ? 1 : 0);
  return left.slice(1) === right.slice(1) ||
    (left[0] === right[1] && left[1] === right[0] && left.slice(2) === right.slice(2));
}

function hasLocation(record: Evidence) {
  if (record.type === "place") return Boolean(record.parent || record.floor !== undefined);
  return record.type === "faculty" && Boolean(record.office);
}

function canAnswer(record: Evidence, intent: Intent) {
  if (intent === "location") return hasLocation(record) ||
    record.type === "place" && ["building", "college", "landmark"].includes(record.kind);
  if (intent === "identity") return record.type === "faculty";
  if (intent === "requirements") return record.type === "process" && record.requirements.length > 0;
  if (intent === "procedure") return record.type === "process" && record.steps.length > 0;
  return true;
}

export function retrieve(records: Evidence[], q: string): Match {
  const question = normalize(q).replace(libraryAlias, "library");
  const intent = intentFor(question);
  const none: Match = { intent, records: [], disposition: "answer" };
  const answer = (found: Evidence[], disposition: Match["disposition"] = "answer"): Match =>
    ({ intent, records: found.slice(0, 3), disposition });

  // The verified fields cover none of these requests. Avoid substituting an entity description.
  if (/\b(opening hours|office hours|hours|open today|what time|anong oras|ano nga oras|oras|tuition|fees?|how much|magkano|tagpila|deadline|phone|email|contact number|menu|weather|my schedule|my timetable|my class|aking klase|akon nga klase|class schedule|directions|walking route|turn by turn)\b/.test(question)) return none;

  const terms = words(question);
  const codes = [...question.matchAll(/\b([a-z]{1,6})\s?(\d{1,4}[a-z]?)\b/g)]
    .filter((match) => words(match[1]).length > 0 || ["room", "silid", "kwarto", "kuwarto"].includes(match[1]))
    .map((match) => compact(match[0].replace(/^(?:silid|kwarto|kuwarto)/, "room")));
  if (codes.length) {
    const rooms = records.filter((record): record is Extract<Evidence, { type: "place" }> =>
      record.type === "place" && record.kind === "room");
    const groups = [...new Set(codes)].map((code) => rooms.filter((record) =>
      compact(record.roomCode ?? "") === code || compact(record.label) === code));
    // A known room never substitutes for another room, and only recorded rooms resolve a bare number.
    if (groups.some((group) => !group.length) || !["lookup", "location"].includes(intent)) return none;
    const qualifiers = terms.filter((term) => !/^\d/.test(term) && !codes.some((code) => code === term || code.replace(/\d.*$/, "") === term));
    const matches = groups.map((group) => qualifiers.length ? group.filter((record) => {
      const names = words(`${record.label} ${record.parent ?? ""}`);
      return qualifiers.every((word) => names.includes(word));
    }) : group);
    if (matches.some((group) => !group.length) || matches.length > 3) return none;
    const found = [...new Set(matches.flat())];
    if (matches.some((group) => group.length > 1)) return answer(found, "clarify");
    return found.every((record) => canAnswer(record, intent)) ? answer(found, "direct") : none;
  }

  if (!terms.length) return none;
  const explicitLibrary = /^(?:(?:main campus|central|university|main) )+(?:library|learning resource[s]? center)$/.test(terms.join(" "));
  if ((terms.join(" ") === "library" || explicitLibrary) && ["lookup", "location"].includes(intent)) {
    const libraries = records.filter((record) => record.type === "place");
    const central = libraries.filter((record) => names(record).some((name) => centralLibrary.test(name)) ||
      (record.kind === "building" && !record.parent && /^(?:library|learning resource[s]? center)$/.test(normalize(record.label))));
    if (central.length === 1) return answer(central, "direct");
    if (central.length > 1) return answer(central, "clarify");
    const specialized = libraries.filter((record) => names(record).some((name) => has(name, "library")));
    return specialized.length ? answer(specialized, "library_clarification") : none;
  }

  const candidates = records.flatMap((record) => {
    if (intent === "identity" && record.type !== "faculty" ||
      (intent === "procedure" || intent === "requirements") && record.type !== "process" ||
      intent === "location" && record.type === "process") return [];
    const aliases = names(record);
    const tokens = new Set(aliases.flatMap(words));
    const qualifier = record.type === "faculty" ? [record.college, record.office] :
      record.type === "place" ? [record.parent] : [];
    const qualifierTokens = new Set(words(qualifier.filter(Boolean).join(" ")));
    const exact = aliases.some((name) => words(name).join(" ") === terms.join(" "));
    const nameMatches = terms.filter((word) => tokens.has(word));
    const missing = terms.filter((word) => !tokens.has(word) && !qualifierTokens.has(word));
    const typo = missing.length === 1 && [...tokens].some((word) => oneEdit(missing[0], word));
    if ((!nameMatches.length && !typo) || (missing.length && !typo)) return [];
    const score = (exact ? 20 : 0) + 5 * nameMatches.length + (typo ? 1 : 0);
    return [{ record, score, exact, typo }];
  }).sort((a, b) => b.score - a.score || a.record.label.localeCompare(b.record.label) || a.record.id.localeCompare(b.record.id));
  if (!candidates.length) return none;
  const [best] = candidates;
  const plausible = candidates.filter((candidate) => candidate.score === best.score ||
    (!best.exact && candidate.score >= best.score - 4));
  if (plausible.length > 1) return answer(plausible.map(({ record }) => record), "clarify");
  if (best.record.type === "faculty" && best.typo && terms.length === 1) return answer([best.record], "clarify");
  if (!canAnswer(best.record, intent)) return none;
  return answer([best.record], intent === "location" && best.exact && hasLocation(best.record) ? "direct" : "answer");
}
