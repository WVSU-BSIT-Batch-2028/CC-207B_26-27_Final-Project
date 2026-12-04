import { keywords, normalize, type ConversationContext, type Evidence, type Intent } from "./logic.ts";

export type { Intent } from "./logic.ts";
export interface Match {
  intent: Intent;
  records: Evidence[];
  disposition: "answer" | "direct" | "clarify" | "library_clarification";
  contextual?: boolean;
}

const filler = new Set(("nasaan matatagpuan makaplagan ngaa sin sino sin o who which whose show located locate there " +
  "you we would could should from please may ara bala dampi gid subong man pwede puwede possible pwedehan paadto makadto kadto pakadto " +
  "ni na nga opisina silid kwarto kuwarto palapag andana room number gusali bilding pa ma " +
  "pumunta pupunta magpunta papunta patungo hihingi humingi makapangayo request requesting apply applying " +
  "requirements requirement document documents kailangan kinahanglan kinahanglanon hakbang tikang procedure need needed " +
  "sir maam miss ms mr dr engr prof adviser someone person department details information located near").split(" "));
const compact = (value: string) => normalize(value).replaceAll(" ", "");
const words = (value: string) => keywords(value.replace(/\bfaculty office\b/gi, "facultyoffice").replace(/\bkolehiyo\b/gi, "college"))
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

export function names(record: Evidence) {
  const label = normalize(record.label);
  const aliases = [label];
  if (record.type === "place") {
    if (record.shortName) aliases.push(normalize(record.shortName));
    aliases.push(...(record.aliases ?? []).map(normalize));
    if (record.roomCode) aliases.push(normalize(record.roomCode), compact(record.roomCode));
    if (record.roomLabel) aliases.push(normalize(record.roomLabel), compact(record.roomLabel));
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
  if (record.type === "place") return Boolean(record.parent || record.floor !== undefined || record.hasMapLocation);
  return record.type === "faculty" && Boolean(record.office);
}

function entityKind(question: string, intent: Intent) {
  if (intent === "identity") return "faculty";
  if (intent === "requirements" || intent === "procedure") return "process";
  if (/\b(?:room|classroom|silid|kuwarto|kwarto)\b/.test(question)) return "room";
  if (/\b(?:office|opisina)\b/.test(question) &&
    !/\b(?:[a-z]+ s office|opisina (?:ni|sang)|(?:his|her|their) office|office of (?!the registrar\b))/.test(question)) return "office";
  if (/\b(?:building|gusali|bilding)\b/.test(question)) return "building";
  if (/\b(?:faculty member|faculty profile|professor|instructor|maestro|guro)\b/.test(question)) return "faculty";
  if (/\b(?:registrar|library|lab)\b/.test(question)) return undefined;
  if (/\b(?:college|kolehiyo)\b/.test(question)) return "college";
  if (/\b(?:process|procedure|proseso)\b/.test(question)) return "process";
}

function qualifiersFor(record: Evidence): string {
  if (record.type === "process") return "";
  return [record.parent, ...(record.qualifierAliases ?? []),
    ...(record.type === "faculty" ? [record.college, record.office] : [])].filter(Boolean).join(" ");
}

type Room = Extract<Evidence, {type: "place"}>;
const genericRoom = /^(?:room|silid|kwarto|kuwarto|classroom)$/;
const roomNumber = (value: string) => normalize(value).match(/(\d+[a-z]?)$/)?.[1];

function roomMatches(records: Evidence[], question: string, intent: Intent, building?: string): Match | undefined {
  const qualified = [...question.matchAll(/\b([a-z]{1,6})\s?(\d{1,4}[a-z]?)\b/g)]
    .filter((match) => match[1] !== "no" && words(match[1]).length > 0 && !genericRoom.test(match[1]));
  const numeric = [...question.matchAll(/\b(?:room|silid|kwarto|kuwarto|classroom) (?:(?:no|number|na|nga) )?(\d{1,4}[a-z]?)\b/g)];
  const [onlyTerm, nextTerm] = words(question);
  const bare = onlyTerm && !nextTerm && /^\d{1,4}[a-z]?$/.test(onlyTerm) ? [onlyTerm] : [];
  const requested = [...new Set([...qualified.map((match) => compact(match[0])),
    ...numeric.map((match) => match[1]), ...bare])];
  if (!requested.length) return;
  const none: Match = { intent, records: [], disposition: "answer" };
  if (!["lookup", "location"].includes(intent) || requested.length > 3) return none;
  const rooms = records.filter((record): record is Room => record.type === "place" && record.kind === "room");
  const buildingPart = /\s(?:in|inside|at|sa) (.+)$/.exec(question)?.[1];
  const qualifierWords = (value: string) => words(value).filter((term) => !/^\d/.test(term) && !["inside", "no"].includes(term) &&
    !qualified.some((match) => compact(match[0]) === term || match[1] === term));
  const locationTerms = buildingPart ? qualifierWords(buildingPart) : [];
  const remaining = qualifierWords(question);
  let contextual = false;
  const groups = requested.map((id) => {
    const fullCode = /^[a-z]/.test(id);
    const candidates = rooms.filter((room) => {
      const identifiers = [room.roomCode, room.roomLabel, room.label].filter((value): value is string => Boolean(value));
      if (!identifiers.some((value) => fullCode ? compact(value) === id : roomNumber(value) === id)) return false;
      const qualifiers = words(qualifiersFor(room));
      const allTerms = new Set([...names(room).flatMap(words), ...qualifiers]);
      return locationTerms.every((word) => qualifiers.includes(word)) && remaining.every((word) => allTerms.has(word));
    });
    if (!fullCode && building && !locationTerms.length) {
      const nearby = candidates.filter((room) => room.parentId === building);
      if (nearby.length) {
        contextual = true;
        return nearby;
      }
    }
    return candidates;
  });
  // A partial result must not substitute for an unknown exact code.
  if (groups.some((group) => !group.length)) return none;
  const found = [...new Set(groups.flat())].slice(0, 3);
  if (groups.some((group) => group.length > 1)) return { intent, records: found, disposition: "clarify", contextual };
  return found.every((record) => canAnswer(record, intent)) ? { intent, records: found, disposition: "direct", contextual } : none;
}

function canAnswer(record: Evidence, intent: Intent) {
  if (intent === "location") return hasLocation(record) ||
    record.type === "place" && ["building", "college", "landmark"].includes(record.kind);
  if (intent === "identity") return record.type === "faculty";
  if (intent === "requirements") return record.type === "process" && record.requirements.length > 0;
  if (intent === "procedure") return record.type === "process" && record.steps.length > 0;
  return true;
}

// Context supplies public record hints only. Rejoin every hint to the current verified snapshot.
export function retrieveTurn(records: Evidence[], q: string, context?: ConversationContext): Match {
  if (!context) return retrieve(records, q);
  const previous = context.refs.map(({ type, id }) => records.find((record) => record.type === type && record.id === id));
  // Don't shift ordinal positions if any choice was removed or unpublished.
  if (!previous.every((record): record is Evidence => record !== undefined)) return retrieve(records, q);
  const buildingIds = new Set(previous.map((record) =>
    record.type === "place" && record.kind === "building" ? record.id :
    record.type !== "process" ? record.parentId : undefined));
  const [building] = buildingIds;
  const preferred = !context.choices && buildingIds.size === 1 &&
    records.some((record) => record.id === building && record.type === "place" && record.kind === "building") ? building : undefined;
  const question = normalize(q).replace(/ (?:po|please|bala)$/, "");
  const ordinal = [
    /^(?:the |ang |yung )?(?:first|1st|(?:option |number )?1|una)(?: one| option| lang)?$/,
    /^(?:the |ang |yung )?(?:second|2nd|(?:option |number )?2|pangalawa|ikalawa|ikaduha)(?: one| option| lang)?$/,
    /^(?:the |ang |yung )?(?:third|3rd|(?:option |number )?3|pangatlo|ikatlo)(?: one| option| lang)?$/,
  ].findIndex((pattern) => pattern.test(question));
  const floor = /^(?:and |kag |at )?(?:(?:what|which) floor(?: is (?:it|that)(?: on)?)?|(?:sa )?(?:anong(?: pong)?|ano nga|ano ang) (?:floor|palapag|andana)(?: ito| iyan| ini| ina)?|floor)$/.test(question);
  const parent = /^(?:and |kag |at )?(?:(?:what|which) building(?: is (?:it|that) in)?|(?:sa )?(?:anong(?: pong)?|ano nga|ano ang) (?:building|gusali|bilding)(?: ito| iyan| ini| ina)?)$/.test(question);
  const location = /^(?:and |kag |at )?(?:where is (?:it|that|that place)|where is (?:their|his|her) office|where exactly|how do i (?:get|go) there|(?:na)?saan(?: po)? (?:ito|iyan|iyon)|(?:sa )?diin (?:ini|ina|ang iya opisina))$/.test(question);
  const requirements = /^(?:and )?(?:what (?:are (?:the|its) requirements|do i need)(?: for (?:it|that))?|(?:what about )?(?:the )?requirements|ano ang (?:mga )?kailangan|ano ang (?:mga )?kinahanglanon)$/.test(question);
  const procedure = /^(?:and )?(?:how do i (?:do|apply for|request) (?:it|that)|what are the steps|(?:the )?steps|paano ito|paano ina)$/.test(question);
  const intent: Intent = floor || parent || location ? "location" : requirements ? "requirements" : procedure ? "procedure" : context.intent;
  const explicit = floor || parent || location || requirements || procedure || question === "repeat that";
  let selected: Evidence[] = [];

  if (context.choices && ordinal >= 0) {
    const choice = previous[ordinal];
    if (!choice) return { intent, records: previous, disposition: "clarify", contextual: true };
    selected = [choice];
  } else if (explicit) {
    selected = previous;
  } else if (context.choices) {
    const prefix = /^(?:(?:the )?one (?:in|at|from)|(?:yung|iyon|iyong) (?:nasa|sa)|ang (?:nasa|ara sa|sa)|ara sa|sa(?! (?:diin|saan|ano|anong)\b)) /;
    const choicePhrase = question.replace(/^(?:what about |how about )(?=(?:the )?one )/, "");
    const phrase = choicePhrase.replace(prefix, "");
    const explicitChoice = phrase !== choicePhrase;
    const floorChoice = /^(?:(?:the )?one on |(?:ang |yung )?sa )?(?:floor|palapag|andana) (\d{1,3})$/.exec(question);
    if (floorChoice) {
      selected = previous.filter((record) => record.type !== "process" && record.floor === Number(floorChoice[1]));
    } else if (phrase.length >= 3) {
      const terms = words(phrase);
      selected = previous.filter((record) => {
        if (names(record).includes(phrase)) return true;
        if (record.type === "process") return false;
        const qualifiers = [record.parent, ...(record.qualifierAliases ?? []),
          ...(record.type === "faculty" ? [record.college, record.office] : [])];
        return qualifiers.some((label) => {
          if (!label) return false;
          if (normalize(label) === phrase) return true;
          const tokens = words(label);
          return explicitChoice && terms.length > 0 &&
            terms.every((term) => tokens.some((token) => token === term || (term.length >= 3 && token.startsWith(term))));
        });
      });
      // A bare, independently resolvable name can still start a new topic.
      if (selected.length && phrase === question) {
        const fresh = retrieve(records, q);
        if (fresh.records.length && fresh.records.every((record) =>
          !selected.some((choice) => choice.id === record.id && choice.type === record.type)) &&
          !selected.some((choice) => names(choice).includes(phrase))) return fresh;
      }
    }
    if (!selected.length && (explicitChoice || floorChoice)) {
      return { intent, records: previous, disposition: "clarify", contextual: true };
    }
  }
  if (!selected.length) return retrieve(records, q, preferred);
  if (selected.length > 1) return { intent, records: selected, disposition: "clarify", contextual: true };
  const [record] = selected;
  const hasDetail = (!floor || (record.type !== "process" && record.floor !== undefined)) &&
    (!parent || (record.type !== "process" && Boolean(record.parent)));
  return {
    intent, records: canAnswer(record, intent) && hasDetail ? selected : [], contextual: true,
    disposition: intent === "location" ? "direct" : "answer",
  };
}

export function retrieve(records: Evidence[], q: string, preferredBuilding?: string, exactNavigation = false): Match {
  const question = normalize(q).replace(libraryAlias, "library");
  const intent = intentFor(question);
  const none: Match = { intent, records: [], disposition: "answer" };
  const answer = (found: Evidence[], disposition: Match["disposition"] = "answer"): Match =>
    ({ intent, records: found.slice(0, 3), disposition });

  // The verified fields cover none of these requests. Avoid substituting an entity description.
  if (/\b(opening hours|office hours|hours|open today|what time|anong oras|ano nga oras|oras|tuition|fees?|how much|magkano|tagpila|deadline|phone|email|contact number|menu|weather|my schedule|my timetable|my class|aking klase|akon nga klase|class schedule|directions|walking route|turn by turn)\b/.test(question) ||
    /\b(dean|department head|chairperson)\b/.test(question) && !/\b(dean s office|dean office|department head s office|chairperson s office)\b/.test(question)) return none;

  const kind = entityKind(question, intent);
  const locationModifier = /\b(?:in|inside|at|sa) .+\b(?:building|gusali|bilding)\b/.test(question);
  const rooms = !kind || kind === "room" || (kind === "building" && locationModifier) ?
    roomMatches(records, question, intent, preferredBuilding) : undefined;
  if (rooms) return rooms;
  const terms = words(question);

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
    if (kind && (record.type === "place" ? record.kind : record.type) !== kind) return [];
    if (intent === "identity" && record.type !== "faculty" ||
      (intent === "procedure" || intent === "requirements") && record.type !== "process" ||
      intent === "location" && record.type === "process") return [];
    const aliases = names(record);
    const tokens = new Set(aliases.flatMap(words));
    const qualifierTokens = new Set(words(qualifiersFor(record)));
    const exact = aliases.some((name) => words(name).join(" ") === terms.join(" "));
    const nameMatches = terms.filter((word) => tokens.has(word));
    const missing = terms.filter((word) => !tokens.has(word) && !qualifierTokens.has(word));
    const typo = !exactNavigation && missing.length === 1 && [...tokens].some((word) => oneEdit(missing[0], word));
    if ((!nameMatches.length && !typo) || (missing.length && !typo)) return [];
    const score = (exact ? 20 : 0) + 5 * nameMatches.length + (typo ? 1 : 0);
    return [{ record, score, exact, typo }];
  }).sort((a, b) => b.score - a.score || a.record.label.localeCompare(b.record.label) || a.record.id.localeCompare(b.record.id));
  if (!candidates.length) return none;
  const [best] = candidates;
  const plausible = candidates.filter((candidate) => candidate.score === best.score ||
    (!best.exact && candidate.score >= best.score - 4));
  if (plausible.length > 1) {
    const nearby = plausible.filter(({record}) => preferredBuilding && record.type === "place" &&
      ["room", "office"].includes(record.kind) && record.parentId === preferredBuilding);
    const [match] = nearby;
    if (nearby.length === 1 && match.score === best.score && canAnswer(match.record, intent)) {
      return { ...answer([match.record], "direct"), contextual: true };
    }
    return answer(plausible.map(({ record }) => record), "clarify");
  }
  if (best.record.type === "faculty" && best.typo && terms.length === 1) return answer([best.record], "clarify");
  if (!canAnswer(best.record, intent)) return none;
  return answer([best.record], intent === "location" && best.exact && hasLocation(best.record) ? "direct" : "answer");
}
