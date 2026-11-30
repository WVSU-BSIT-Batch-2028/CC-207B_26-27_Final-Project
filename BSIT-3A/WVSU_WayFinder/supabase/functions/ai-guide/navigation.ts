import { mapLocations, normalize, type CampusRef, type Citation, type ConversationContext,
  type Evidence, type GuideAnswer, type GuideClarification, type GuideNavigation, type NavigationOrigin } from "./logic.ts";
import type { Lang } from "./logic.ts";
import { names, retrieve } from "./retrieval.ts";

type Place = Extract<Evidence, { type: "place" }>;
type Location = { ref: CampusRef; label: string; place?: Place; building?: Place };
const isPlace = (record: Evidence): record is Place => record.type === "place";
const from = /\b(?:from|mula(?: sa)?|galing(?: sa)?|halin(?: sa)?)\b/;
const reference = /^(?:there|it|that(?: place)?|the (?:same )?destination|doon|diyan|roon|didto|dira|ina|iyon|iyan)$/;
const current = /^(?:(?:my |aking |akon nga )?(?:current location|location|present location|kasalukuyang lokasyon|lokasyon subong)|where i am|here|dito|diri|ari)$/;
const selected = /^(?:(?:my )?(?:selected |chosen )?(?:start|starting (?:location|point))|napili kong panimulang lugar|akon napili nga halinan)$/;
const trim = (value: string) => value.trim().replace(/^(?:the|sa|ang|yung) /, "").replace(/ (?:po|please|bala|karon)$/, "");
const locationPrefix = /^(?:(?:where (?:is|are)|where can i find)|nasaan|saan(?: (?:po|ba|matatagpuan))?|(?:sa )?diin(?: (?:dampi|bala|makita))?)(?: (?:po|ba))? /;
const travelPrefix = /^(?:(?:how (?:do|can|should) (?:i|we) |how to )(?:get|go|walk)(?: to|(?= (?:there|from)\b)|$)|(?:(?:can|could) you )?(?:take|bring|guide|direct) me(?: to|(?= there\b)|$)|(?:walk|go|navigate|route) to|(?:walking )?directions(?: to)?|(?:walking )?route to|(?:(?:paano|ano ang paagi)(?: (?:po|ko|ako|ta))? )?(?:pumunta|pupunta|magpunta|papunta|patungo|makadto|magkadto|kadto|pakadto|paadto)(?: (?:ko|ako|ta))?(?: sa)?)(?: |$)/;
const metricPrefix = /^(?:how far(?: (?:away )?is)?|how long does it take to walk(?: to)?|how (?:long|many minutes)(?: is)? (?:the walk|to walk)(?: to)?|(?:walking )?(?:distance|time)(?: to)?|gaano kalayo|ilang minuto(?: ang lakad)?|daw ano kalayo|ano kalayo|pila ka minutos)(?: |$)/;

function mapLocation(id: keyof typeof mapLocations): Location {
  return { ref: { kind: "map", id }, label: mapLocations[id].label };
}

function placeLocation(places: Place[], place: Place): Location {
  // Only explicit campus relationships can associate an organization or an indoor place with a building.
  const building = place.kind === "building" ? place : places.find(({ id, kind }) => kind === "building" && id === place.parentId);
  return { ref: { kind: "place", id: place.id }, label: place.label, place, building };
}

function resolve(places: Place[], phrase: string, starting = false, preferred?: string): Location[] {
  const map = (Object.keys(mapLocations) as (keyof typeof mapLocations)[]).find((id) =>
    (mapLocations[id].aliases as readonly string[]).includes(phrase));
  const exact = places.filter((place) => names(place).includes(phrase));
  if (map && (!exact.length || exact.every((place) => place.id === mapLocations[map].placeId))) {
    return exact.length ? exact.map((place) => placeLocation(places, place)) : [mapLocation(map)];
  }
  // A short name such as CICT may explicitly name a building in the catalog as well as a college.
  const physical = !starting || /\b(?:college|kolehiyo)\b/.test(phrase) ? exact :
    exact.filter((place) => place.kind !== "college");
  const match = physical.length ? physical : exact.length ? exact : retrieve(places, phrase, preferred, true).records.filter(isPlace);
  const locations = match.map((place) => placeLocation(places, place));
  if (!starting || locations.length < 2) return locations;
  const endpoints = new Map<string, Location>();
  for (const location of locations) {
    const key = location.building?.id ?? location.ref.id;
    endpoints.set(key, endpoints.has(key) && location.building ? placeLocation(places, location.building) : location);
  }
  return [...endpoints.values()];
}

function rejoin(places: Place[], ref: CampusRef | undefined): Location | undefined {
  if (ref?.kind === "map") return mapLocation(ref.id);
  const place = places.find(({ id }) => id === ref?.id);
  if (place) return placeLocation(places, place);
}

function citation(place: Place): Citation {
  return { type: "place", id: place.id, label: place.label, location: place.parent || undefined, floor: place.floor };
}

type Start = Location | "current" | "selected";

function makeNavigation(destination: Location, start?: Start): GuideNavigation | undefined {
  const { place, building } = destination;
  if (place && !building && place.kind !== "landmark") return;
  // A college can lead to a known building only through its recorded parent relationship.
  const indoorKind = place?.kind === "room" || place?.kind === "office" ? place.kind : undefined;
  const named = typeof start === "object" ? start : undefined;
  const origin = typeof start === "string" ? { kind: start } : named?.ref;
  return {
    version: 1, destination: destination.ref, destinationLabel: destination.label,
    buildingId: building?.id, buildingLabel: building?.label, indoorKind,
    roomCode: indoorKind ? place?.roomCode || undefined : undefined,
    floor: indoorKind ? place?.floor : undefined,
    origin, originLabel: named?.label,
    originBuildingId: named?.place?.id !== named?.building?.id ? named?.building?.id : undefined,
    actions: ["details", ...(start && start !== "current" ? ["directions", "change_start"] as const : ["choose_start"] as const),
      "current_location", ...(indoorKind ? ["floor_plan"] as const : [])],
  };
}

function restoreStart(places: Place[], origin?: NavigationOrigin): Start | undefined {
  return origin?.kind === "current" || origin?.kind === "selected" ? origin.kind : rejoin(places, origin);
}

export function navigationForLocation(records: Evidence[], record: Evidence | undefined, context?: ConversationContext) {
  if (!record || !isPlace(record)) return;
  const places = records.filter(isPlace);
  return makeNavigation(placeLocation(places, record), record.id === context?.navigation?.destination.id ? restoreStart(places, context?.navigation?.origin) : undefined);
}

const messages = {
  en: {
    unknown: "I couldn’t find that destination in the campus records. Try the exact name or room code.",
    missing: "Which campus place or room would you like to go to?",
    choices: "Which destination did you mean?",
    originChoices: "Which starting location did you mean?",
    expired: "The campus records for those choices changed. Please tell me the place you meant.",
    originUnknown: "I couldn’t confirm that starting location. Choose a start on the map or try its campus name.",
    noMap: "I couldn’t confirm a mapped destination for this place.",
    map: "You can find this campus location on the map.",
    start: "Where are you starting from?",
    gps: "Use My Location to start from where you are.",
    route: "You can check the walk on the map.",
    metrics: "The map calculates distance and estimated walking time when a route is available.",
  },
  tl: {
    unknown: "Hindi ko makita ang destinasyong iyon sa mga tala ng campus. Subukan ang eksaktong pangalan o room code.",
    missing: "Saang lugar o silid sa campus mo gustong pumunta?",
    choices: "Aling destinasyon ang tinutukoy mo?",
    originChoices: "Aling panimulang lugar ang tinutukoy mo?",
    expired: "Nagbago ang mga tala para sa mga pagpipiliang iyon. Sabihin ulit kung aling lugar ang tinutukoy mo.",
    originUnknown: "Hindi ko makumpirma ang panimulang lugar. Pumili sa mapa o subukan ang pangalan nito sa campus.",
    noMap: "Hindi ko makumpirma ang lokasyon nito sa mapa.",
    map: "Makikita mo ang lokasyong ito sa mapa ng campus.",
    start: "Saan ka manggagaling?",
    gps: "Pindutin ang Gamitin ang Lokasyon Ko para magsimula kung nasaan ka.",
    route: "Makikita mo sa mapa ang dadaanan.",
    metrics: "Kinukuwenta ng mapa ang layo at tinatayang oras ng paglalakad kapag may ruta.",
  },
  hil: {
    unknown: "Wala ko makita ina nga destinasyon sa mga rekord sang campus. Tilawi ang eksakto nga ngalan ukon room code.",
    missing: "Sa diin nga lugar ukon kwarto sa campus mo gusto magkadto?",
    choices: "Diin nga destinasyon ang imo ginatumod?",
    originChoices: "Diin nga halinan ang imo ginatumod?",
    expired: "Nagbag-o ang mga rekord para sa amo nga mga pililian. Hambala liwat kon diin nga lugar ang imo ginatumod.",
    originUnknown: "Wala ko makumpirmar ang halinan. Magpili sa mapa ukon tilawi ang ngalan sini sa campus.",
    noMap: "Wala ko makumpirmar ang lokasyon sini sa mapa.",
    map: "Makita mo ini nga lugar sa mapa sang campus.",
    start: "Diin ka mahalin?",
    gps: "Pilia ang Gamita ang Akon Lokasyon para makasugod sa lugar nga ara ka.",
    route: "Makita mo sa mapa ang alagyan.",
    metrics: "Ang mapa nagakuwenta sang kalayuon kag ginabulubanta nga oras sang paglakat kon may ruta.",
  },
};

const cite = (location: Location) => location.place ? [citation(location.place)] : [];
const choiceLabel = ({ label, place }: Location) => place?.parent && label.length + place.parent.length <= 247
  ? `${label} (${place.parent})` : label;
const startRef = (start?: Start): NavigationOrigin | undefined => typeof start === "string" ? { kind: start } : start?.ref;
const matchesCandidate = (choice: Location, phrase: string) => normalize(choiceLabel(choice)) === phrase ||
  normalize(choice.label) === phrase || (choice.place && names(choice.place).includes(phrase));

function reply(lang: Lang, answer: string, citations: Citation[] = [], navigation?: GuideNavigation, clarification?: GuideClarification): GuideAnswer {
  return {
    answer, lang, citations, grounded: citations.length > 0, answerMode: "records", navigation, clarification,
    ...((citations.length || navigation || clarification) && { context: {
      intent: "location", choices: clarification?.target === "destination",
      refs: citations.map(({ id, type }) => ({ id, type })),
    } }),
  };
}

function clarify(lang: Lang, prompt: string, options: Location[], subject: Omit<Extract<GuideClarification, { target: "origin" }>, "options" | "version"> |
  Omit<Extract<GuideClarification, { target: "destination" }>, "options" | "version">, citations: Citation[]) {
  const choices = options.slice(0, 3).map((option) => ({ ref: option.ref, label: choiceLabel(option) }));
  return reply(lang, `${prompt}\n${choices.map(({ label }) => label).join(" · ")}`, citations, undefined,
    { ...subject, version: 1, options: choices });
}

function chooseCandidate(choices: Location[], question: string): Location | undefined {
  const phrase = trim(question);
  const ordinal = [
    /^(?:option |number )?(?:1|1st|first|una)(?: one| option)?$/,
    /^(?:option |number )?(?:2|2nd|second|pangalawa|ikalawa|ikaduha)(?: one| option)?$/,
    /^(?:option |number )?(?:3|3rd|third|pangatlo|ikatlo)(?: one| option)?$/,
  ].findIndex((pattern) => pattern.test(phrase));
  if (ordinal >= 0) return choices[ordinal];
  const qualifier = /^(?:(?:the )?one (?:in|at)|(?:ang|yung) (?:nasa|ara sa|sa)) (.+)$/.exec(phrase)?.[1];
  const matches = choices.filter((choice) => qualifier
    ? [choice.place?.parent, ...(choice.place?.qualifierAliases ?? [])].some((label) => label && normalize(label) === qualifier)
    : matchesCandidate(choice, phrase));
  if (matches.length === 1) return matches[0];
}

function directions(lang: Lang, destination: Location, start?: Start, { unknown = false, metric = false } = {}) {
  const text = messages[lang];
  const usable = typeof start === "object" && start.place && !start.building && start.place.kind !== "landmark" ? undefined : start;
  const navigation = makeNavigation(destination, usable);
  if (!navigation) return reply(lang, `${destination.label}. ${text.noMap}`, cite(destination));
  const status = unknown || start && !usable ? text.originUnknown : usable === "current" ? text.gps : usable ? text.route : text.start;
  return reply(lang, `${status}${metric ? ` ${text.metrics}` : ""}`, cite(destination), navigation);
}

export function navigationTurn(records: Evidence[], question: string, lang: Lang, context?: ConversationContext): GuideAnswer | undefined {
  const q = normalize(question).replace(/^please /, "").replace(/ (?:please|po|bala)$/, "");
  const places = records.filter(isPlace);
  const location = locationPrefix.exec(q);
  const metric = metricPrefix.exec(q);
  const travel = travelPrefix.exec(q);
  const followup = /^(?:(?:what|how) about |(?:paano|pano) (?:naman |kung )?|(?:ti|abi) )?(?:from|mula|galing|halin)\b/.test(q);
  const change = /^(?:change|switch|palitan|ilis(li)?) (?:my |the |ang )?(?:start(?:ing (?:location|point))?|origin|halinan|panimulang lugar)(?: |$)/.exec(q);
  const remainder = q.slice((travel ?? metric ?? change)?.[0].length ?? 0);
  const routePair = /^(?:walk |route |directions )?(?:from|mula(?: sa)?|halin(?: sa)?) (.+?) (?:to|papunta sa|pakadto sa) (.+)$/.exec(remainder);
  const text = messages[lang];
  const pending = context?.clarification;
  if (pending && !location && !travel && !metric && !followup && !routePair && !change &&
    !/^(?:who|what|when|where|why|how|sino|sin o|ano|paano|diin|saan|repeat)\b/.test(q)) {
    const options = pending.candidates.map((candidate) => rejoin(places, candidate));
    const previous = pending.target === "origin" ? rejoin(places, pending.destination) : undefined;
    if (options.some((option) => !option) || pending.target === "origin" && !previous) {
      return reply(lang, text.expired, previous ? cite(previous) : [], previous && makeNavigation(previous));
    }
    const valid = options.filter((option): option is Location => option !== undefined);
    const chosen = chooseCandidate(valid, q);
    if (pending.target === "origin" && previous) {
      return chosen ? directions(lang, previous, chosen) : clarify(lang, text.originChoices, valid,
        { target: "origin", destination: previous.ref }, cite(previous));
    }
    if (pending.target === "destination") {
      return chosen ? directions(lang, chosen, restoreStart(places, pending.origin)) : clarify(lang, text.choices, valid,
        { target: "destination", origin: startRef(restoreStart(places, pending.origin)) }, valid.flatMap(cite));
    }
  }
  if (!travel && !metric && !followup && !routePair && !change) {
    const prior = context?.navigation;
    const confirmed = !location && prior && restoreStart(places, prior.origin);
    if (confirmed && typeof confirmed === "object" && matchesCandidate(confirmed, trim(q))) {
      const destination = rejoin(places, prior?.destination);
      if (destination) return directions(lang, destination, confirmed);
    }
    if (!location) return;
    const [map, another] = resolve(places, trim(q.slice(location[0].length)));
    if (another || map?.ref.kind !== "map") return;
    const navigation = makeNavigation(map)!;
    return { answer: `${map.label}. ${messages[lang].map}`, lang, grounded: false, citations: [], answerMode: "records", navigation,
      context: { intent: "location", choices: false, refs: [], navigation: { destination: map.ref } } };
  }
  const previousRef = (pending?.target === "origin" ? pending.destination : context?.navigation?.destination) ?? (!context?.choices && context?.refs.length === 1 &&
    context.refs[0].type === "place" ? { kind: "place" as const, id: context.refs[0].id } : undefined);
  const previous = rejoin(places, previousRef);
  const split = from.exec(remainder);
  const originPhrase = trim(routePair?.[1] ?? (split ? remainder.slice(split.index + split[0].length) : change ? remainder.replace(/^to /, "") : ""));
  const destinationPhrase = trim(routePair?.[2] ?? (followup || change ? "" : split ? remainder.slice(0, split.index) : remainder));
  const contextual = !destinationPhrase || reference.test(destinationPhrase);
  const choices = contextual ? (previous ? [previous] : []) : resolve(places, destinationPhrase, false, previous?.building?.id);
  if (!choices.length) return reply(lang, contextual ? text.missing : text.unknown);
  const localStart = current.test(originPhrase) ? "current" : selected.test(originPhrase) ? "selected" : undefined;
  const origins = originPhrase && !localStart ? resolve(places, originPhrase, true) : [];
  const start = localStart ?? (origins.length === 1 ? origins[0] :
    !originPhrase && !change && contextual ? restoreStart(places, context?.navigation?.origin) : undefined);
  if (choices.length > 1) return clarify(lang, text.choices, choices, { target: "destination", origin: startRef(start) }, choices.slice(0, 3).flatMap(cite));
  const [destination] = choices;
  if (origins.length > 1) return clarify(lang, text.originChoices, origins, { target: "origin", destination: destination.ref }, cite(destination));
  return directions(lang, destination, start, { unknown: Boolean(originPhrase && !start), metric: Boolean(metric) });
}
