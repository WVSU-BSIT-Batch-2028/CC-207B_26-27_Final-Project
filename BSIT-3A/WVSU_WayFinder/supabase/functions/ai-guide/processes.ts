import { databaseAnswer } from "./answers.ts";
import { detectLanguage, normalize, type ConversationContext, type Evidence, type GuideAnswer, type Lang } from "./logic.ts";
import { navigationForLocation, navigationTurn } from "./navigation.ts";

type Process = Extract<Evidence, { type: "process" }> & { details: NonNullable<Extract<Evidence, { type: "process" }>["details"]> };
const within = "within_campus_activity_permit";
const outside = "off_campus_activity_permit";
const accreditation = "student_organization_accreditation";
const tes = "tertiary_education_subsidy";
const scholarship = "institutional_academic_scholarship";
const dorm = "university_dormitory_application";
const inc = "removal_of_incomplete";
const loa = "leave_of_absence";

const aliases: Record<string, RegExp> = {
  excuse_for_absence: /\b(?:excuse (?:for )?absence|excuse (?:letter|slip)|absence (?:excuse|slip))\b/,
  [scholarship]: /\b(?:institutional (?:academic )?scholarship|academic scholarship|scholarships?)\b/,
  [loa]: /\b(?:leave of absence|loa)\b/,
  [outside]: /\b(?:(?:off|outside) campus|(?:sa )?labas (?:ng|sang) campus|(?:sa )?gua sang campus)\b/,
  [inc]: /\b(?:inc|(?:remov(?:al|e|ing)|complet(?:e|ion|ing)|clear(?:ance|ing)) (?:of |an? |my )?incomplete|incomplete grade)\b/,
  [accreditation]: /\b(?:(?:student )?(?:org|organization|organisation) accreditation|osa accreditation|accredit(?:ation|ing|ation of)? (?:my |our |student )?(?:org|organization))\b/,
  subject_substitution: /\b(?:substitution of subjects?|subject substitution|substitute (?:a |my )?subjects?)\b/,
  [tes]: /\b(?:tertiary education subsidy|tes)\b/,
  [dorm]: /\b(?:(?:university )?dormitor(?:y|ies)|dorm (?:application|requirements?|eligibility)|(?:apply|application) (?:for |to )?(?:the )?dorm)\b/,
  [within]: /\b(?:(?:within|on|inside|in) campus|(?:sa )?(?:loob ng|sulod sang) campus)\b/,
};
const permit = /\b(?:permit b|activity permit|activity approval|osa permit|f0[13])\b/;
const unsupported = /\b(?:tor|transcript(?: of records)?|(?:general )?enrol(?:l)?ment|student id|certificate of enrol(?:l)?ment|clearance|(?:how to|do i|can i|mag) enrol(?:l)?)\b/;
const location = /^(?:(?:take|bring|guide|navigate|direct|lead) me (?:to )?|(?:show|give) me (?:the )?(?:way|directions|route)|(?:walk|route|directions) (?:to|from)|locate |how (?:do|can) i (?:get to|go to|find)|where (?:is|are) |(?:where|which) (?:room|building)|(?:na)?saan |(?:sa )?diin |paano .*(?:pumunta|magpunta|makadto)|(?:pakadto|papunta|paadto) )/;
const processLocation = /\b(?:submit(?:ted)?|file(?:d)?|hand in|surrender|receive|responsible|handles?|in charge|office for|which office|what office|where (?:do|should|can) i go|who (?:signs?|approves?|receives?)|ipasa|isumite|ihatag)\b/;
const contextualTravel = /^(?:(?:take|bring|guide|navigate|direct|lead) me |how (?:do|can) i (?:get|go) |(?:directions|route) to |(?:paano.*)?(?:pakadto|papunta) )(?:to )?(?:there|it|that office|doon|didto)(?: |$)/;
const processTravel = /\b(?:navigate|directions|take me|route to|pakadto|papunta)\b.*\b(?:step|office for)\b/;
const deferred = /\b(?:my (?:schedule|timetable|class|grades?|account|application status)|phone|email|contact number|office hours|weather)\b/;
const facets = {
  deadline: /\b(?:deadline|due date|last day|working days|calendar year|how long|maximum duration|max duration|duration|when (?:do|should|must)|hanggang kailan|kailan|san o|pila ka adlaw)\b/,
  fees: /\b(?:fees?|costs?|charges?|price|how much|magkano|tagpila|bayad|payment|scholarship amount|benefits?)\b/,
  availability: /\b(?:available|open now|currently open|right now|still open|still apply|applications? open|open pa|subong|bukas ba|may bakante)\b/,
  eligibility: /\b(?:eligible|eligibility|qualif(?:y|ies|ications?)|criteria|who can apply|can i apply|sino ang puwede|sin o ang pwede|makasulod|pwede bala)\b/,
  form: /\b(?:forms?|f0[12367]|form identifiers?)\b/,
  conditions: /\b(?:conditions?|conditional|if applicable|if i|what if|consent|parent|guardian|sign(?:ature|atures|ing)?|overnight|weekend|holiday|ranking|new org(?:anization)?|how many (?:copies|sets)|complete sets|out of schedule|exam(?:ination)?)\b/,
  notes: /\b(?:notes?|polic(?:y|ies)|before (?:i|you|we) start|grade record(?:ing|ed)|paalala|patakaran|talatuntunan)\b/,
  documents: /\b(?:requirements?|documents?|checklist|do i need|what (?:do|will|should) i (?:need|bring|prepare)|kailangan|dalhin|kinahanglan(?:on)?|dal on|dalhon)\b/,
  steps: /\b(?:steps?|procedure|proseso|instructions?|hakbang|tikang|how (?:do|can|should) i|paano|ano ang paagi|mag apply|apply|application)\b/,
};
type Facet = keyof typeof facets | "office" | "overview";
const stepNumber = /\b(?:step|hakbang|tikang) (?:number |no )?(\d+|one|two|three|four|five|six|seven|eight)\b/;
const ordinals = ["first|una|unang", "second|pangalawa|ikalawa|ikaduha", "third|ikatlo|pangatlo|ikatatlo"];
const numberWords = ["one", "two", "three", "four", "five", "six", "seven", "eight"];
const nextStep = /\b(?:next (?:step|one)|what (?:s|is|comes|happens) next|after (?:that|this|it)|kasunod|sunod nga tikang|ano (?:ang )?sunod)\b/;
const repeat = /^repeat that$/;
const topical = /\b(?:how|what|when|where|why|who|does|do i|can i|paano|ano|diin|saan|may|bala)\b/;
const genericOverview = /\b(?:overview|about it|what is it|what is (?:this|that) process)\b/;
const alternativeOffices = /\buniversity based\b.*\bcollege based\b|\b(?:dean|director|office|physician|registrar)\b.*\bor\b.*\b(?:director|unit head|office|physician|registrar)\b/;
const limits = {
  en: {
    historical: "This guidance comes from a historical source. Confirm current policy with the university.",
    eligibility: "The guide describes the published criteria. The university determines individual eligibility.",
    fees: "The verified guide does not confirm a current amount.",
    availability: "The verified guide does not establish whether applications are open or slots are available now.",
    whichOffice: "Which documented office would you like to locate?",
    noDocuments: "The verified guide lists no general document checklist.",
  },
  tl: {
    historical: "Mula sa lumang sanggunian ang gabay na ito. Kumpirmahin sa unibersidad ang kasalukuyang patakaran.",
    eligibility: "Inilalahad ng gabay ang nakalathalang pamantayan. Ang unibersidad ang magpapasya sa kwalipikasyon ng bawat aplikante.",
    fees: "Walang kumpirmadong kasalukuyang halaga sa beripikadong gabay.",
    availability: "Walang kumpirmasyon sa beripikadong gabay kung bukas ang aplikasyon o may bakanteng puwesto ngayon.",
    whichOffice: "Aling opisina sa tala ang nais mong hanapin?",
    noDocuments: "Walang pangkalahatang listahan ng mga dokumento sa beripikadong gabay.",
  },
  hil: {
    historical: "Halin sa daan nga dokumento ang ini nga giya. Kumpirmaha sa unibersidad ang patakaran subong.",
    eligibility: "Ginapakita sang giya ang napublikar nga mga talaksan. Ang unibersidad ang magadesisyon kon kwalipikado ang aplikante.",
    fees: "Wala sing kumpirmado nga kantidad subong sa napamatud-an nga giya.",
    availability: "Wala sing kumpirmasyon sa napamatud-an nga giya kon bukas ang aplikasyon ukon may bakante nga puwesto subong.",
    whichOffice: "Diin sa mga nakalista nga opisina ang gusto mo pangitaon?",
    noDocuments: "Wala sing pangkabilugan nga listahan sang dokumento sa napamatud-an nga giya.",
  },
};
const copy = {
  en: { choices: "Which procedure do you mean?", docs: "Document checklist", notes: "Conditions and notes", steps: "Procedure", before: "Before you start", recorded: "The verified record says:", missing: "The verified record does not specify that information.", unsupported: "I don’t have a verified procedure for that request.", confirm: "Confirm current details with the university.", office: "The documented instructions appear below. A named recipient is a verified map destination only if the step has an explicit campus place link.", noLink: "This procedure has no verified map destination for that step.", whichStep: "Which step are you on? Give the step number so I can find the next one.", end: "There is no later step in the verified procedure." },
  tl: { choices: "Aling proseso ang tinutukoy mo?", docs: "Listahan ng mga dokumento", notes: "Mga kondisyon at paalala", steps: "Mga hakbang", before: "Bago magsimula", recorded: "Ayon sa beripikadong tala:", missing: "Walang nakasaad na detalye tungkol dito sa beripikadong tala.", unsupported: "Wala akong beripikadong proseso para sa kahilingang ito.", confirm: "Kumpirmahin sa unibersidad ang kasalukuyang mga detalye.", office: "Nasa ibaba ang nakasaad na tagubilin. Kailangan ng tahasang link sa lugar ng campus para makumpirma ang lokasyon sa mapa.", noLink: "Walang beripikadong lokasyon sa mapa para sa hakbang na ito.", whichStep: "Nasa anong hakbang ka na? Ibigay ang numero para matukoy ko ang kasunod.", end: "Wala nang kasunod na hakbang sa beripikadong proseso." },
  hil: { choices: "Ano nga proseso ang imo ginatumod?", docs: "Listahan sang mga dokumento", notes: "Mga kondisyon kag pahibalo", steps: "Mga tikang", before: "Antes magsugod", recorded: "Suno sa napamatud-an nga rekord:", missing: "Wala sing detalye parte sini sa napamatud-an nga rekord.", unsupported: "Wala ako sang napamatud-an nga proseso para sini nga pangabay.", confirm: "Kumpirmaha sa unibersidad ang mga detalye subong.", office: "Ari sa idalom ang nasulat nga mga instruksyon. Kinahanglan ang direkta nga link sa lugar sang campus para makumpirma ang lokasyon sa mapa.", noLink: "Wala sing napamatud-an nga lokasyon sa mapa para sa sini nga tikang.", whichStep: "Sa ano ka na nga tikang? Isiling ang numero para makita ko ang masunod.", end: "Wala na sing masunod nga tikang sa napamatud-an nga proseso." },
};

function matches(process: Process, q: string, isPermit: boolean, pending: boolean) {
  const name = normalize(process.label);
  if (name && (" " + q + " ").includes(" " + name + " ")) return true;
  if (process.id === within || process.id === outside) {
    return process.id === within && /\bf01\b/.test(q) || process.id === outside && /\bf03\b/.test(q) ||
      (isPermit || pending) && aliases[process.id].test(q);
  }
  return Object.hasOwn(aliases, process.id) && aliases[process.id].test(q);
}

function isDirectoryQuery(q: string, selected: Process[], processHint: boolean) {
  if (/^(?:(?:where (?:is|are)|find|locate|(?:na)?saan|diin|show me) (?:the |ang )?)?(?:room|classroom|building|faculty|professor|instructor|kwarto|silid|gusali) /.test(q)) return true;
  if (/^(?:who is|sino (?:si|ang)|sin o si)\b/.test(q) && !/\b(?:eligible|qualifies|can apply|puwede|pwede|responsible)\b/.test(q)) return true;
  if (!location.test(q)) return false;
  if (contextualTravel.test(q) || processTravel.test(q) && processHint) return false;
  if (processLocation.test(q) && /\b(?:submit(?:ted)?|file(?:d)?|hand in|ipasa|isumite|ihatag|office for)\b/.test(q)) return false;
  if (/\b(?:registrar|osa|student affairs|main gate|room|building|library)\b/.test(q) && !/\b(?:steps?|requirements?|documents?)\b/.test(q)) return true;
  return !processHint ||
    /\b(?:loa|tes|inc|dormitory)\b/.test(q) && !/\b(?:procedure|proseso|requirements?|apply|application|subsidy|grade|leave of absence)\b/.test(q) &&
    !selected.some(({ id }) => id === within || id === outside);
}

function stepRequest(q: string) {
  const specified = stepNumber.exec(q)?.[1];
  if (specified) return Number(specified) || numberWords.indexOf(specified) + 1;
  const ordinal = ordinals.findIndex((words) => new RegExp("\\b(?:" + words + ") (?:step|hakbang|tikang)\\b").test(q));
  return ordinal < 0 && !/\bhow (?:do|should|can) i start\b/.test(q) ? undefined : ordinal < 0 ? "first" : ordinal === 0 ? "first" : ordinal + 1;
}

function hasFacet(q: string, facet: keyof typeof facets) {
  return facets[facet].test(q);
}

function facetFor(q: string): Facet {
  if (hasFacet(q, "availability")) return "availability";
  if (hasFacet(q, "fees")) return "fees";
  if (hasFacet(q, "deadline")) return "deadline";
  if (processLocation.test(q)) return "office";
  for (const facet of ["eligibility", "conditions", "form", "notes", "documents", "steps"] as const) {
    if (hasFacet(q, facet)) return facet;
  }
  return "overview";
}

function excerpt(lines: string[], max = 3300) {
  const selected: string[] = [];
  let length = 0;
  for (const line of new Set(lines.filter(Boolean))) {
    if (length + line.length + 1 > max) continue;
    selected.push(line);
    length += line.length + 1;
  }
  return selected.join("\n");
}

function explain(process: Process, q: string, facet: Facet, lang: Lang, position?: number | "first", wasNext = false) {
  const t = copy[lang];
  const { steps, requirements } = process.details;
  const before = process.before ?? "";
  const docs = requirements.filter(({ kind }) => kind === "document").map(({ text }) => text);
  const notes = requirements.filter(({ kind }) => kind === "note").map(({ text }) => text);
  const stepLine = (step: Process["details"]["steps"][number]) => step.position + ". " + step.title + " — " + step.action;
  const step = position === "first" ? steps[0] : steps.find((item) => item.position === position);
  const evidence = [before, ...notes, ...docs, ...steps.map(stepLine)];
  const find = (pattern: RegExp) => evidence.filter((line) => pattern.test(normalize(line)));
  const group = (label: string, lines: string[]) => lines.length ? label + "\n" + excerpt(lines.map((line) => "• " + line), 2800) : "";
  const historical = /\b2022\b/.test(process.details.source) ? limits[lang].historical : "";
  const guarded = (text: string) => [text, historical].filter(Boolean).join("\n\n");
  if (position !== undefined) {
    if (!step) return { body: wasNext ? t.end : t.missing };
    const clarifyOffice = facet === "office" && !step.officeId && alternativeOffices.test(normalize(step.action));
    return { body: guarded([stepLine(step), facet === "office" && (step.officeId ? t.office : t.noLink),
      clarifyOffice && limits[lang].whichOffice].filter(Boolean).join("\n\n")), step };
  }
  if (wasNext) return { body: t.whichStep };
  const relevant = (lines: string[], current = false) => [lines.length ? t.recorded + "\n" + excerpt(lines) : t.missing, current && t.confirm].filter(Boolean).join("\n\n");
  switch (facet) {
    case "availability":
      return { body: guarded([limits[lang].availability, excerpt(find(/\b(?:call|current (?:application|availability)|room availability)\b/)), t.confirm].filter(Boolean).join("\n\n")) };
    case "fees":
      return { body: guarded([limits[lang].fees, excerpt(find(/\b(?:fees?|charges?|pay|payment|php|pesos?|free of charge|benefits?)\b/)), t.confirm].filter(Boolean).join("\n\n")) };
    case "deadline":
      return { body: guarded(relevant(find(/\b(?:deadline|working days?|calendar year|academic year|no later than|on or before|by your next|\d+ week|weeks? before|within \d+|within (?:one|two|three|seven|ten|fifteen))\b/), !historical)) };
    case "eligibility":
      return { body: guarded(relevant(find(/\b(?:eligib|qualif|criteria|must be|open to|grade|gwa|income|priority|bonafide|bona fide|resident|students who)\w*\b/), !historical) +
        "\n\n" + limits[lang].eligibility) };
    case "form":
      return { body: guarded(relevant(find(/\b(?:forms?|f0\d|written petition)\b/))) };
    case "conditions": {
      const topic = /\b(?:parent|guardian|consent|sign(?:ature|atures|ing)?)\b/.test(q) ? /\b(?:parents?|guardians?|consent|sign(?:ed|s|ature|atures|ing)?|conforme)\b/ :
        /\b(?:copies|sets)\b/.test(q) ? /\b(?:copies|sets)\b/ : /\b(?:if|when|only|unless|except|applicable|conditional|ranked|ranking|consent|new organizations?|out of schedule|overnight|holiday|weekend)\b/;
      return { body: guarded(relevant(find(topic))) };
    }
    case "office": {
      const recipients = steps.filter(({ title, action, officeId }) => officeId ||
        /\b(?:submit|file|hand in|office|registrar|osa|dean|adviser|advisor|coordinator|chair|recipient|director)\b/.test(normalize(title + " " + action)));
      const submissions = /\b(?:submit(?:ted)?|file(?:d)?|hand in|ipasa|isumite|ihatag)\b/.test(q) ?
        recipients.filter(({ title, action }) => /\b(?:submit|file|hand in|submission|endorse)\w*\b/.test(normalize(title + " " + action))) : [];
      const relevantSteps = submissions.length ? submissions : recipients;
      const linked = relevantSteps.filter((item) => item.officeId);
      const selected = linked[0] && relevantSteps.every(({ officeId }) => officeId === linked[0].officeId) ? linked[0] : undefined;
      const instructions = [...find(/\b(?:submit|submission|office of|registrar|osa|dean|adviser|director)\w*\b/).filter((line) => !/^\d+\. /.test(line)), ...relevantSteps.map(stepLine)];
      const multiple = new Set(linked.map(({ officeId }) => officeId)).size > 1 ||
        instructions.some((line) => alternativeOffices.test(normalize(line)));
      const askWhich = multiple && (contextualTravel.test(q) || processTravel.test(q));
      return { body: guarded(instructions.length ? [t.office, excerpt(instructions), askWhich && limits[lang].whichOffice].filter(Boolean).join("\n\n") : t.missing),
        step: selected ?? (relevantSteps.length === 1 ? relevantSteps[0] : undefined) };
    }
    case "notes":
      return { body: guarded(relevant([before, ...notes].filter(Boolean))) };
    case "documents":
      return { body: guarded([docs.length ? group(t.docs, docs) : limits[lang].noDocuments, group(t.notes, notes)].filter(Boolean).join("\n\n")) };
    case "steps":
      return { body: guarded([before && t.before + "\n" + before, steps.length ? t.steps + "\n" + excerpt(steps.map(stepLine)) : t.missing,
        /\b(?:apply|request|mag process)\b/.test(q) && group(t.docs, docs), group(t.notes, notes)].filter(Boolean).join("\n\n")) };
    case "overview":
      return { body: guarded([process.summary, before && t.before + "\n" + before, group(t.docs, docs), group(t.notes, notes)].filter(Boolean).join("\n\n") || t.missing) };
  }
}

export function processTurn(records: Evidence[], question: string, language?: Lang, context?: ConversationContext): GuideAnswer | undefined {
  const q = normalize(question).replace(/ (?:please|po|bala)$/, "");
  const processes = records.filter((record): record is Process => record.type === "process" && Boolean(record.details));
  const previous = context?.refs.flatMap(({ type, id }) => type === "process" ? [processes.find((record) => record.id === id)] : []) ?? [];
  const pending = context?.choices && previous.length >= 2 && previous.every(Boolean);
  const prior = !context?.choices && previous.length === 1 ? previous[0] : undefined;
  const isPermit = permit.test(q) || /\bpermit\b/.test(q) && (aliases[within].test(q) || aliases[outside].test(q));
  let selected = processes.filter((record) => matches(record, q, isPermit, Boolean(pending)));
  if (isDirectoryQuery(q, selected, Boolean(selected.length || isPermit)) || deferred.test(q)) return;
  const facet = contextualTravel.test(q) || processTravel.test(q) ? "office" : facetFor(q);
  const step = stepRequest(q);
  const next = nextStep.test(q);
  const travel = contextualTravel.test(q) || processTravel.test(q);
  if (context?.navigation && !selected.length && step === undefined && travel) return;
  const referential = /\b(?:it|that|there|ito|iyan|nito|ini|ina|sini|didto|sina|the (?:form|deadline|steps?|office|requirements?)|my (?:parent|guardian|dean))\b/.test(q);
  const contextual = repeat.test(q) || step !== undefined || next || travel || genericOverview.test(q) ||
    facet !== "overview" && (referential || topical.test(q) || Object.values(facets).some((pattern) => {
      const match = pattern.exec(q);
      return match?.[0] === q;
    }));
  const namedLegacy = records.some((record) => record.type === "process" && !record.details &&
    (q.includes(normalize(record.label)) || /\b(?:tor|transcript)\b/.test(q) && /\btranscript\b/.test(normalize(record.label))));
  const tesDocument = prior?.id === tes && /\bcertificate of enrol(?:l)?ment\b/.test(q) &&
    !/\b(?:request|get|obtain|apply|makakuha|makapangayo)\b/.test(q) && facet !== "overview";
  const missing = unsupported.test(q) && !selected.length && !namedLegacy && !tesDocument;
  const lang = language ?? detectLanguage(question, (prior && contextual || pending) ? context?.lang : undefined);
  if (missing) return { ...databaseAnswer({ records: [], intent: "procedure", disposition: "answer" }, lang), answer: copy[lang].unsupported };

  if (!selected.length && isPermit) selected = processes.filter(({ id }) => id === within || id === outside);
  const permitChoiceMissing = isPermit && !selected.length || isPermit && selected.length === 1 &&
    !matches(selected[0], q, true, Boolean(pending)) && (selected[0].id === within || selected[0].id === outside);
  if (permitChoiceMissing) {
    return { ...databaseAnswer({ records: [], intent: "procedure", disposition: "answer" }, lang), answer: copy[lang].unsupported };
  }
  if (!selected.length && pending) {
    const idx = /^(?:the |option |number )?(1|2|3|first|second|third|una|ikalawa|pangalawa|ikaduha|ikatlo)(?: one| option)?$/.exec(q)?.[1];
    const index = [["1", "first", "una"], ["2", "second", "ikalawa", "pangalawa", "ikaduha"], ["3", "third", "ikatlo"]].findIndex((group) => group.includes(idx ?? ""));
    if (idx || contextual) selected = previous[index] ? [previous[index]] : previous.filter((record): record is Process => Boolean(record));
  }
  if (!selected.length && prior && contextual && !namedLegacy) selected = [prior];
  if (!selected.length) return;
  if (selected.length > 1) {
    const choices = selected.slice(0, 3).map(({ id, label }) => ({ id, label }));
    const citations = choices.map((choice) => ({ type: "process" as const, ...choice }));
    return { answer: copy[lang].choices + "\n" + choices.map(({ label }, i) => (i + 1) + ". " + label).join("\n"),
      grounded: true, answerMode: "records", lang, citations, processChoices: choices,
      context: { intent: "procedure", choices: true, refs: citations.map(({ type, id }) => ({ type, id })) } };
  }
  const [process] = selected;
  const cursor = process.id === prior?.id ? process.details.steps.find((item) => item.position === context?.processStep) : undefined;
  const previousIndex = cursor ? process.details.steps.indexOf(cursor) : -1;
  const requested = next && cursor ? process.details.steps[previousIndex + 1]?.position ?? -1 : step ??
    (travel ? cursor?.position : undefined);
  const { body, step: discussed } = explain(process, q, facet, lang, requested, next);
  const linkedOffice = discussed?.officeId;
  const office = linkedOffice ? records.find((record) => record.type === "place" && record.id === linkedOffice) : undefined;
  const navigation = office ? navigationForLocation(records, office, context) : undefined;
  const originClause = travel ? /\b(?:from|mula|halin) .+$/.exec(q)?.[0] : undefined;
  const targetedTravel = navigation && office && originClause ? navigationTurn(records, "Take me there " + originClause, lang, {
    intent: "location", choices: false, refs: [{ type: "place", id: office.id }], navigation,
  }) : undefined;
  const refs = [{ type: "process" as const, id: process.id }];
  const citation = { ...refs[0], label: process.label };
  const stepPosition = discussed?.position ?? cursor?.position;
  const processResponse = { version: 1 as const, id: process.id, source: process.details.source, step: stepPosition };
  if (targetedTravel?.context && (targetedTravel.navigation || targetedTravel.clarification)) {
    return { ...targetedTravel, citations: [citation, ...targetedTravel.citations], process: processResponse,
      context: { ...targetedTravel.context, refs: [...targetedTravel.context.refs, ...refs] } };
  }
  return {
    answer: travel && !navigation && requested === undefined ? [copy[lang].noLink, body].join("\n\n") : body,
    lang, grounded: true, answerMode: "records",
    citations: [citation, ...(navigation && office ? [{ type: "place" as const, id: office.id, label: office.label }] : [])],
    process: processResponse, navigation,
    context: { intent: navigation ? "location" : "procedure", choices: false,
      refs: [...refs, ...(navigation && office ? [{ type: "place" as const, id: office.id }] : [])] },
  };
}
