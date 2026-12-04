import type { GuideNavigation } from "../../../supabase/functions/ai-guide/logic";
import { W, day, mins, upcoming, type Start, type Subject } from "../core";
import { catalog, normalize, resolveRoom } from "../data/mapCatalog";

type Period = "next" | "current" | "today" | "tomorrow" | "classroom" | "previous" | "unsupported";
type Detail = "class" | "room" | "professor" | "start" | "countdown";
type Intent = { period: Period; detail: Detail; origin?: string };
type ScheduledMeeting = ReturnType<typeof upcoming>[number];
type Access = "pending" | "guest" | "loading" | "error" | "ready";
export type PersonalAnswer = {
  message: string;
  meetings?: ScheduledMeeting[];
  meetingId?: string;
  origin?: string;
  action?: "retry" | "schedule";
};

const words = (value: string) => value.toLowerCase().replace(/[’']/g, "").replace(/[^\p{L}\p{N}]+/gu, " ").trim();

export function personalIntent(question: string, followsPersonal = false): Intent | undefined {
  const q = words(question);
  if (followsPersonal) {
    const origin = /^(?:(?:(?:how|what) about|(?:(?:can|could) you )?(?:take|guide) me there) )?from (.+)$/.exec(q)?.[1]
      ?.replace(/^the /, "").replace(/ please$/, "");
    if (origin && (origin === "where i am" || !/\b(to|where|how|what|when|why|who|which|is|are|does|do|can|could|should|will)\b/.test(origin))) {
      return { period: "previous", detail: "room", origin };
    }
    if (/^(where is (that|it)|((can|could) you )?(take|guide) me there)$/.test(q)) return { period: "previous", detail: "room" };
    if (/^who (teaches (it|that)|is (the|its) professor)$/.test(q)) return { period: "previous", detail: "professor" };
    if (/^(what time does (it|that) start|when does (it|that) start)$/.test(q)) return { period: "previous", detail: "start" };
  }
  const school = /\b(class(es|room)?|klase|subjects?|schedule|timetable|professors?|instructors?|teachers?)\b/;
  const personal =
    /\bmy ((own|current|next|first|last|upcoming|saved|class|weekly|student|school|semester) )*(class(es|room)?|subjects?|schedule|timetable|professors?|instructors?|teachers?)\b/.test(q) ||
    /\b(class(es|room)?|klase|subjects?|schedule|timetable|professor|instructor|teacher) (ko|nako)\b/.test(q) ||
    /\b(aking|akon) (mga )?(klase|class(es|room)?|schedule|timetable|subjects?)\b/.test(q) ||
    /\b((do i have|i have|am i in) (a |any |more |another )?(class(es)?|subjects?)|class(es)? (do i have|am i in|am i taking|am i attending)|may(roon)? (mga )?(class(es)?|klase|subjects?) (ba|bala) (ako|ko)|may ara (ako|ko))\b/.test(q) ||
    /\b(may(roon)? ba (akong|ako|ko)|may (class(es)?|klase) (ako|ko)|may ara bala ako)\b/.test(q);
  if (!personal || !school.test(q)) return undefined;
  if (/\b(professor|instructor|teacher)s? (s )?(office|email|contact)\b/.test(q) &&
      !/\b(class(es|room)?|klase|schedule|timetable)\b/.test(q)) return undefined;
  const detail: Detail = /\b(how long|how many minutes|until|ilang minuto|pila ka minuto)\b/.test(q) ? "countdown" :
    /\b(where|room|classroom|saan|diin|navigate|directions|take me|guide me|dalhin|pakadto)\b/.test(q) ? "room" :
    /\b(professor|instructor|teacher|teaches|nagtuturo|nagaturo)\b/.test(q) ? "professor" : "class";
  if (/\b(tomorrow|bukas|buwas|bwas)\b/.test(q)) return { period: "tomorrow", detail };
  if (/\b(next|upcoming|susunod|sunod)\b/.test(q)) return { period: "next", detail };
  if (/\b(today|ngayong araw|karong adlawa)\b/.test(q)) return { period: "today", detail };
  if (/\b(right now|now|current|currently|subong|ngayon)\b/.test(q)) {
    return { period: /\b(schedule|timetable)\b/.test(q) ? "today" : "current", detail };
  }
  if (/\bclassroom\b/.test(q) || (detail === "room" && /\b(class|klase)\b/.test(q))) return { period: "classroom", detail };
  return { period: "unsupported", detail };
}

export function scheduleAnswer(
  { period, detail, origin }: Intent, access: Access, saved: Subject[] | null,
  { today, now }: { today: number; now: number }, previousId?: string,
): PersonalAnswer {
  if (access === "pending") return { message: "Your account is still loading. Ask again in a moment." };
  if (access === "guest") return { message: "Sign in with a student account to ask about your personal timetable." };
  if (access === "loading") return { message: "Your timetable is loading. Ask again in a moment." };
  if (access === "error" || saved === null) return { message: "Your timetable is unavailable. Refresh it and ask again.", action: "retry" };
  if (!saved.some(({ m }) => m.length)) return { message: "You have no saved timetable. Open My Schedule to import your classes.", action: "schedule" };
  const meetingsOn = (weekday: number) => upcoming({ saved }, weekday);
  const current = () => meetingsOn(today).filter(({ m }) => mins(m[1]) <= now && now < mins(m[2]));
  const show = (meetings: ScheduledMeeting[], message: string): PersonalAnswer =>
    ({ message, meetings, meetingId: meetings.length === 1 ? meetings[0].m[5] : undefined });

  if (period === "previous") {
    const meeting = findScheduledMeeting(saved, previousId);
    if (!meeting) return { message: "I couldn’t identify that meeting in your current timetable. Ask about your next class again." };
    const message = detail === "start" ? `It is scheduled to start at ${meeting.m[1]} on ${day(meeting.m[0])}.` :
      detail === "professor" ? "Here is the professor information from your timetable." : "Here is the classroom from your timetable.";
    return { ...show([meeting], message), origin };
  }
  if (period === "today" || period === "tomorrow") {
    const meetings = meetingsOn(period === "today" ? today : today % 7 + 1);
    return show(meetings, meetings.length ? `Your scheduled classes for ${period}.` : `You have no classes scheduled for ${period}.`);
  }
  if (period === "current" || period === "classroom") {
    const meetings = current();
    if (period === "current" || meetings.length) return show(meetings, meetings.length > 1
      ? "Your timetable has overlapping classes scheduled right now."
      : meetings.length ? "This class is scheduled right now." : "You have no class scheduled right now.");
  }
  if (period === "unsupported") return { message: "Ask about your next class, your current class, or your classes today or tomorrow.", action: "schedule" };

  // Offset 7 includes next week's occurrence of a meeting that has already started today.
  for (let offset = 0; offset <= 7; offset++) {
    const weekday = (today - 1 + offset) % 7 + 1;
    const dayMeetings = meetingsOn(weekday);
    const first = dayMeetings.find(({ m }) => offset > 0 || mins(m[1]) > now);
    if (!first) continue;
    const minutes = offset * 1440 + mins(first.m[1]) - now;
    const duration = [Math.floor(minutes / 60) && `${Math.floor(minutes / 60)} hr`, minutes % 60 && `${minutes % 60} min`].filter(Boolean).join(" ");
    const meetings = dayMeetings.filter(({ m }) => mins(m[1]) === mins(first.m[1]));
    const heading = meetings.length > 1 ? "Your next classes are scheduled at the same time" : "Your next class is scheduled";
    return show(meetings, detail === "countdown" ? `${heading} in ${duration}.` : `${heading} ${offset ? (offset === 7 ? `next ${day(weekday)}` : `on ${day(weekday)}`) : "today"}.`);
  }
  return { message: "You have no upcoming classes in your saved timetable." };
}

export function findScheduledMeeting(saved: Subject[] | null, id?: string): ScheduledMeeting | undefined {
  if (!id) return;
  for (const [si, x] of (saved ?? []).entries()) {
    const mi = x.m.findIndex(m => m[5] === id);
    if (mi >= 0) return { x, si, mi, m: x.m[mi] };
  }
}

export function recordedValue(value?: string | null) {
  const trimmed = value?.trim();
  return trimmed && !/^(tba|tbd|n\/?a|none|unassigned|not (assigned|recorded|available)|to be (announced|assigned)|[-–—]+)$/i.test(trimmed) ? trimmed : null;
}

export function personalOrigins(phrase: string) {
  const current = /^(?:(?:my )?(?:current location|location)|where i am|here)$/.test(phrase);
  const exact: Start[] = [], partial: Start[] = [];
  if (!current) for (const id of Object.keys(W.places)) {
    const place = W.places[id];
    if (!place.shape) continue;
    const name = W.starts.find((start: Start) => start.id === id || (start.id === "main-gate" && start.shape === place.shape))?.label;
    const names = [place.name, place.shape, name, ...(place.aka ?? [])].filter(Boolean).map(words);
    const start: Start = { kind: "named", id, label: id === "outline-entrancemaingate" ? name ?? place.name : place.name, shape: place.shape };
    if (names.includes(phrase)) exact.push(start);
    else if (names.some(value => (" " + value + " ").includes(" " + phrase + " "))) partial.push(start);
  }
  return { current, options: exact.length ? exact : partial };
}

export function classroomDestinations(value: string, roomPlaceId?: string, fromCurrent = false): GuideNavigation[] {
  const query = normalize(value);
  if (!query && !roomPlaceId) return [];
  const exact = catalog.rooms.find(({ id }) => id === (roomPlaceId ?? value));
  const matches = exact ? [exact] : roomPlaceId ? [] : catalog.rooms.filter(room => {
    const building = catalog.buildings.find(({ id }) => id === room.building_id);
    const place = building && W.places[building.app];
    // Check exact names as well as the existing alias index, which omits ambiguous aliases.
    return [room.room_code, room.name, room.room_label, ...(room.aka ?? [])].some(name => name && normalize(name) === query) ||
      resolveRoom(place, value)?.id === room.id;
  });
  return matches.map(room => ({
    version: 1, destination: { kind: "place", id: room.id }, destinationLabel: room.room_label ?? room.name,
    buildingId: room.building_id, buildingLabel: catalog.buildings.find(({ id }) => id === room.building_id)?.name,
    indoorKind: room.type === "office" ? "office" : "room", roomCode: room.room_code ?? undefined,
    floor: room.floor ?? undefined, origin: { kind: fromCurrent ? "current" : "selected" },
    actions: fromCurrent ? ["current_location", "details", "floor_plan"] :
      ["directions", "change_start", "current_location", "details", "floor_plan"],
  }));
}
