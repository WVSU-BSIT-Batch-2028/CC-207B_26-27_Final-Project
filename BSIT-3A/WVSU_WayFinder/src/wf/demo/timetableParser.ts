import { fmtMin, type Meeting, type Subject } from "../core";

export type Word = [text: string, left: number, top: number, right: number, bottom: number];
export type Timetable = { subjects: Subject[]; warnings: string[] };

const weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
const dayCodes: Record<string, number[]> = {
  M: [1], T: [2], W: [3], TH: [4], R: [4], F: [5], S: [6], SA: [6], U: [7], SU: [7],
  MW: [1, 3], MWF: [1, 3, 5], TTH: [2, 4], TR: [2, 4],
};
weekdays.forEach((day, index) => { dayCodes[day.toUpperCase()] = [index + 1]; });
const dayToken = Object.keys(dayCodes).sort((a, b) => b.length - a.length).join("|");
const courseCode = /^(?:\d{1,2}\s*)?([A-Z][A-Z0]{1,8})\s*[- ]?\s*(\d{1,4}[A-Z]?)$/;
const meetingPattern = () => new RegExp(
  `(?<![A-Z])((?:${dayToken})(?:\\s*[/,&]\\s*(?:${dayToken}))*)\\s*(\\d{1,2}:\\d{2})\\s*([AP]M)?\\s*[-–—]\\s*(\\d{1,2}:\\d{2})\\s*([AP]M)?`, "gi",
);

function parseMeetings(text: string, room?: string): Meeting[] {
  const cleaned = text.replace(/[|]/g, " ").replace(/(\d)\s*:\s*(\d)/g, "$1:$2")
    .replace(/(?<=\d)f(?=TH\s*\d)/gi, "/")
    .replace(/(?<![A-Z])([MTWRFSU]|TH)[IO](?=\d{2}:\d{2})/g, "$1 ");
  const matches = [...cleaned.matchAll(meetingPattern())];
  return matches.flatMap((m, i) => {
    const parse = (clock: string, suffix?: string) => {
      const [h, minute] = clock.split(":").map(Number);
      if (minute > 59 || h > (suffix ? 12 : 23) || (suffix && h === 0)) return NaN;
      return (suffix ? (h % 12) + (suffix.toUpperCase() === "PM" ? 12 : 0) : h) * 60 + minute;
    };
    let start = parse(m[2], m[3] || m[5]), end = parse(m[4], m[5] || m[3]);
    if (start >= end && !m[3] && m[5]?.toUpperCase() === "PM") start -= 720;
    if (start >= end && !m[5] && m[3]?.toUpperCase() === "AM") end += 720;
    if (!(end > start && end - start <= 16 * 60 && start >= 0 && end < 1440)) return [];
    const classroom = room ?? cleaned.slice(m.index + m[0].length, matches[i + 1]?.index)
      .split("/")[0].replace(/^[\s;,(){}\[\]]+|[\s;,(){}\[\]]+$/g, "");
    return [...new Set(m[1].toUpperCase().split(/\s*[/,&]\s*/).flatMap(day => dayCodes[day] || []))]
      .map((day): Meeting => [day, fmtMin(start), fmtMin(end), classroom]);
  });
}

export const wordY = (word: Word) => (word[2] + word[4]) / 2;
export function groupWords(words: Word[]): Word[][] {
  const rows: Word[][] = [];
  for (const word of [...words].sort((a, b) => wordY(a) - wordY(b))) {
    const row = rows.at(-1);
    // Small punctuation boxes (a dash between times) must still join the row of the text beside them.
    if (row && Math.abs(wordY(word) - wordY(row[0])) <= Math.max(2, Math.max(word[4] - word[2], row[0][4] - row[0][2]) * .53)) row.push(word);
    else rows.push([word]);
  }
  return rows.map(row => row.sort((a, b) => a[1] - b[1]));
}
const join = (words: Word[]) => words.map(word => word[0]).join(" ").replace(/\s+/g, " ").trim();
const codeOf = (value: string) => {
  const result = courseCode.exec(value.toUpperCase());
  return result ? `${result[1].replaceAll("0", "O")} ${result[2]}` : undefined;
};

const isScheduleHeader = (row: Word[]) => {
  const labels = row.map(word => word[0].toLowerCase());
  return labels.includes("schedule") && labels.some(label => ["lec", "lab", "units"].includes(label))
    && (labels.includes("description") || (labels.includes("subject") && labels.includes("room")));
};
// Certificate of Registration tables: Code | Subject | Days | Time | Room | Instructor.
const isRegistrationHeader = (row: Word[]) => {
  const labels = row.map(word => word[0].toLowerCase());
  return labels.some(label => label === "days" || label === "day") && labels.includes("time")
    && labels.some(label => label === "code" || label === "subject");
};

/** Splits one table row into cells: a gap wider than a word space separates columns. */
function splitCells(row: Word[]): string[] {
  const cells: Word[][] = [];
  const gap = Math.max(6, (row[0][4] - row[0][2]) * .9);
  for (const word of row) {
    const last = cells.at(-1);
    if (last && word[1] - last.at(-1)![3] <= gap) last.push(word);
    else cells.push([word]);
  }
  return cells.map(cell => join(cell));
}

function parseRegistration(body: Word[][], hasRoom: boolean): Timetable {
  const subjects: Subject[] = [], warnings: string[] = [];
  let subject: Subject | undefined;
  for (const row of body) {
    const cells = splitCells(row);
    const dayIndex = cells.findIndex((text, i) => i + 1 < cells.length && parseMeetings(`${text} ${cells[i + 1]}`).length > 0);
    const codeIndex = cells.slice(0, 2).findIndex((text, i) => codeOf(text) && (dayIndex < 0 || i < dayIndex));
    if (codeIndex >= 0) {
      subject = { code: codeOf(cells[codeIndex])!, title: cells.slice(codeIndex + 1, dayIndex < 0 ? undefined : dayIndex).join(" "), m: [] };
      subjects.push(subject);
    }
    if (dayIndex < 0 || !subject) continue;
    const room = hasRoom ? cells[dayIndex + 2] : undefined;
    const meetings = parseMeetings(`${cells[dayIndex]} ${cells[dayIndex + 1]}`, room);
    if (!meetings.length) warnings.push(`Check the printed meeting times for ${subject.code}.`);
    subject.m.push(...meetings);
  }
  return { subjects: subjects.filter(item => item.m.length), warnings };
}

export function parseTimetable(words: Word[]): Timetable {
  const rows = groupWords(words), subjects: Subject[] = [], warnings: string[] = [];
  const headerIndex = rows.findIndex(row => isScheduleHeader(row) || isRegistrationHeader(row));
  if (headerIndex < 0) return { subjects, warnings };
  if (!isScheduleHeader(rows[headerIndex])) {
    const registration = parseRegistration(rows.slice(headerIndex + 1), rows[headerIndex].some(word => word[0].toLowerCase() === "room"));
    for (const subject of registration.subjects) {
      if (subject.m.some(m => !m[3] || /^TBA$/i.test(m[3]))) registration.warnings.push(`A classroom for ${subject.code} needs review.`);
    }
    return { subjects: registration.subjects, warnings: [...new Set(registration.warnings)] };
  }
  const header = rows[headerIndex], column = (label: string) => header.find(word => word[0].toLowerCase() === label);
  const schedule = column("schedule")!;
  const units = (column("lec") ?? column("lab") ?? column("units"))!;
  const description = column("description"), room = column("room"), faculty = column("faculty");
  const padding = Math.max(2, (schedule[4] - schedule[2]) * .8);
  const body = rows.slice(headerIndex + 1);
  const grid = body.findIndex(row => row.filter(word => weekdays.includes(word[0])).length >= 3);
  if (grid >= 0) body.length = grid;
  const field = (band: Word[][], from: number, to = Infinity) =>
    join(band.flatMap(row => row.filter(word => word[1] >= from && word[1] < to))).replaceAll("&amp;", "&");
  if (description) {
    const x = description[1] - padding;
    const anchors = body.flatMap(row => {
      const code = codeOf(field([row], 0, x));
      return code ? [{ code, y: wordY(row[0]) }] : [];
    });
    for (const [i, anchor] of anchors.entries()) {
      const above = i ? (anchors[i - 1].y + anchor.y) / 2 : -Infinity;
      const below = i + 1 < anchors.length ? (anchors[i + 1].y + anchor.y) / 2 : anchor.y + padding * 3;
      const band = body.filter(row => wordY(row[0]) >= above && wordY(row[0]) < below);
      const title = field(band, x, units[1] - padding);
      // Keep the room and instructor out of the timing text so the faculty name never reads as a room.
      const roomStart = room ? room[1] - padding * 2.5 : Infinity;
      const timing = field(band, schedule[1] - padding * 2, roomStart);
      const roomText = room ? field(band, roomStart, faculty ? faculty[1] - padding / 2 : Infinity) : undefined;
      const m = parseMeetings(timing, roomText);
      if (m.length) subjects.push({ code: anchor.code, title, m });
      const ranges = timing.match(/\d{1,2}:\d{2}\s*(?:[AP]M)?\s*[-–—]/gi)?.length ?? 0;
      if (!m.length || m.length < ranges) warnings.push(`Check the printed meeting times for ${anchor.code}.`);
    }
  } else if (room) {
    const roomStart = room[1] - padding * 2.5;
    let subject: Subject | undefined;
    for (const row of body) {
      const subjectText = field([row], 0, units[1] - padding);
      const code = /^([A-Z]{2,8}\s*\d{1,4}[A-Z]?)\b\s*/.exec(subjectText);
      if (code) {
        subject = { code: codeOf(code[1])!, title: subjectText.slice(code[0].length), m: [] };
        subjects.push(subject);
      }
      const timing = field([row], schedule[1] - padding * 2, roomStart);
      if (!subject || !timing) continue;
      const meetings = parseMeetings(timing, field([row], roomStart, faculty ? faculty[1] - padding / 2 : Infinity));
      if (!meetings.length) warnings.push(`Check the printed meeting times for ${subject.code}.`);
      subject.m.push(...meetings);
    }
  }
  for (const subject of subjects) {
    if (subject.m.some(m => !m[3] || /^TBA$/i.test(m[3]))) warnings.push(`A classroom for ${subject.code} needs review.`);
  }
  return { subjects: subjects.filter(subject => subject.m.length), warnings };
}

export function parseWeeklyImage(words: Word[], image: ImageData): Timetable {
  const subjects = new Map<string, Subject>();
  const rows = groupWords(words);
  const headings = rows.map(row => row.flatMap(word => {
    const day = weekdays.findIndex(name => name.toLowerCase() === word[0].toLowerCase());
    return day >= 0 ? [{ day, x: (word[1] + word[3]) / 2, bottom: word[4] }] : [];
  })).find(row => row.length >= 3);
  const empty = { subjects: [], warnings: [] };
  if (!headings) return empty;

  const median = (values: number[]) => values.sort((a, b) => a - b)[Math.floor(values.length / 2)];
  const spacing = median(headings.flatMap((a, i) => headings.slice(i + 1)
    .filter(b => b.day > a.day).map(b => (b.x - a.x) / (b.day - a.day))));
  if (!(spacing > 0)) return empty;
  const monday = median(headings.map(a => a.x - a.day * spacing));
  const aligned = headings.filter(a => Math.abs(a.x - monday - spacing * a.day) < spacing * .12);
  if (aligned.length < 3) return empty;
  const top = Math.max(...aligned.map(a => a.bottom));
  const clocks = rows.flatMap(row => {
    const axis = row.filter(w => w[1] < monday - spacing / 2);
    const match = join(axis).match(/\b(\d{1,2}):30\s*([AP])M\b/i);
    const label = axis.find(w => /\d{1,2}:30/.test(w[0]));
    if (!match || !label || wordY(label) < top || +match[1] > 12) return [];
    return [{ minutes: (+match[1] % 12) * 60 + (match[2].toUpperCase() === "P" ? 720 : 0) + 30, y: wordY(label) }];
  });
  if (clocks.length < 3) return empty;
  const scale = median(clocks.flatMap((a, i) => clocks.slice(i + 1)
    .filter(b => b.minutes > a.minutes).map(b => (b.y - a.y) / (b.minutes - a.minutes))));
  if (!(scale > 0)) return empty;
  const offset = median(clocks.map(c => c.y - c.minutes * scale));
  if (clocks.filter(c => Math.abs(c.y - offset - c.minutes * scale) < scale * 8).length < 3) return empty;

  const { width, height, data } = image;
  for (let day = 0; day <= Math.max(...aligned.map(a => a.day)); day++) {
    const center = monday + day * spacing;
    const left = Math.round(center - spacing * .35), right = Math.round(center + spacing * .35);
    if (left < 0 || right >= width) continue;
    const borders: number[] = [];
    for (let y = Math.ceil(top); y < height; y++) {
      let dark = 0, samples = 0;
      for (let x = left; x < right; x += 2) {
        const p = (y * width + x) * 4;
        if (Math.max(data[p], data[p + 1], data[p + 2]) < 170) dark++;
        samples++;
      }
      if (dark >= .7 * samples && (!borders.length || y - borders.at(-1)! >= 4)) borders.push(y);
    }
    for (let i = 1; i < borders.length; i++) {
      const upper = borders[i - 1], lower = borders[i];
      const times = [upper, lower].map(y => (y - offset) / scale);
      const [start, end] = times.map(t => Math.round(t / 15) * 15);
      if (start < 0 || end >= 1440 || end - start < 30
          || Math.abs(start - times[0]) > 7 || Math.abs(end - times[1]) > 7) continue;
      const text = rows.map(row => join(row.filter(word =>
        wordY(word) > upper && wordY(word) < lower && Math.abs((word[1] + word[3]) / 2 - center) < spacing * .49,
      )).toUpperCase()).filter(Boolean);
      const code = codeOf(text[0] ?? "");
      if (!code) continue;
      const room = text.slice(1).reverse().find(line => /;$|^(?:[A-Z]{1,6}\s+\d{1,4}|TBA)$/.test(line))?.replace(/[;:]$/, "") ?? "";
      if (!subjects.has(code)) subjects.set(code, { code, title: "", m: [] });
      subjects.get(code)!.m.push([day + 1, fmtMin(start), fmtMin(end), room]);
    }
  }
  return {
    subjects: [...subjects.values()],
    warnings: subjects.size ? ["Compare the detected meetings with the original weekly grid. Some class codes, rooms or times may need correction."] : [],
  };
}
