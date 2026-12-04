import type { Meeting, Profile, Subject } from "../core";
import { mins } from "../core";
import { authClient, studentEmail } from "./studentAuth";

const subjectCode = /^[A-Za-z]{2,9}\s*[- ]?\s*\d{1,4}[A-Za-z]?\b/;
const mimeTypes: Record<string, string> = {
  pdf: "application/pdf", jpg: "image/jpeg", jpeg: "image/jpeg",
  png: "image/png", webp: "image/webp",
};
const uploads = new WeakMap<File, string>();

type ClassRow = {
  id: string; subject: string; weekday: number; start_time: string; end_time: string;
  room_code_raw: string | null; professor_name: string | null;
};
type ImportArgs = {
  expected_user: string; import_upload: string | null; original_path: string | null;
  meetings: ClassRow[];
};
export type StudentDatabase = {
  public: {
    // Inserts go through import RPCs. Direct updates/deletes are allowed by RLS ("own classes") for
    // the student's own rows, which is how the day/time change and delete actions write.
    Tables: { class_sessions: {
      Row: ClassRow & { user_id: string; room_place_id: string | null };
      Insert: never;
      Update: { weekday?: number; start_time?: string; end_time?: string; updated_at?: string };
      Relationships: [];
    } };
    Views: Record<never, never>;
    Functions: {
      import_student_timetable: { Args: ImportArgs; Returns: number };
      replace_student_timetable: { Args: ImportArgs; Returns: number };
      edit_timetable_class: {
        Args: { expected_user: string; meeting_ids: string[]; target_meeting: string; new_subject: string;
          new_room: string; new_professor?: string; change_professor?: boolean };
        Returns: undefined;
      };
      set_timetable_professor: {
        Args: { expected_user: string; meeting_ids: string[]; professor: string | null };
        Returns: undefined;
      };
    };
  };
};

async function requireAccount(owner: string) {
  const client = authClient();
  const { data, error } = await client.auth.getSession();
  if (error || data.session?.user.id !== owner || !studentEmail(data.session.user)) {
    throw new Error("Your signed-in account changed.");
  }
  return client;
}

export function mergeTimetables(current: Subject[], incoming: Subject[]): Subject[] {
  const next = structuredClone(current);
  const roomKey = (room: string) => room.replace(/\s/g, "").toUpperCase();
  for (const subject of incoming) {
    let course = next.find(s => s.code === subject.code);
    if (!course) {
      course = { ...subject, m: [] };
      next.push(course);
    }
    for (const meeting of subject.m) {
      const [day, start, end, room] = meeting;
      if (!course.m.some(m => m[0] === day && mins(m[1]) === mins(start)
        && mins(m[2]) === mins(end) && roomKey(m[3]) === roomKey(room))) {
        course.m.push([...meeting]);
      }
    }
  }
  return next;
}

export function accountProfile(metadata: Record<string, unknown>): Profile {
  const saved = (metadata.wayfinder_profile ?? {}) as Record<string, unknown>;
  const read = (key: string, ...fallback: string[]) => {
    const value = saved[key] ?? fallback.map(k => metadata[k]).find(v => typeof v === "string" && v.trim());
    return typeof value === "string" ? value.trim() : "";
  };
  const role = read("role");
  return {
    role: role === "faculty" || role === "staff" ? role : "student",
    first: read("first", "given_name", "first_name", "full_name", "name"),
    last: read("last", "family_name", "last_name"),
    id: read("id", "student_number"),
    mi: read("mi"), college: read("college"), program: read("program"),
    year: read("year"), section: read("section"), campus: read("campus"),
    dept: read("dept"), office: read("office"), position: read("position"),
    consent: saved.consent === true,
  };
}

export function needsSetup(profile: Profile | null) {
  return !profile?.first || !profile.last || !profile.id || !profile.campus || !profile.consent
    || (profile.role !== "staff" && !profile.college)
    || (profile.role === "faculty" && !profile.dept)
    || (profile.role === "staff" && (!profile.office || !profile.position))
    || (profile.role === "student" && (!profile.program || !profile.year || !profile.section));
}

export async function loadTimetable(owner: string): Promise<Subject[]> {
  const courses = new Map<string, Subject>();
  const clock = (value: string) => {
    const [h, m] = value.split(":").map(Number);
    return `${h % 12 || 12}${m ? ":" + String(m).padStart(2, "0") : ""} ${h >= 12 ? "PM" : "AM"}`;
  };
  for (let start = 0; ; start += 500) {
    const client = await requireAccount(owner);
    const { data, error } = await client.from("class_sessions")
      .select("id,subject,weekday,start_time,end_time,room_code_raw,professor_name,room_place_id")
      .eq("user_id", owner).order("weekday").order("start_time").order("id")
      .range(start, start + 499).abortSignal(AbortSignal.timeout(12_000));
    if (error) throw error;
    for (const row of data) {
      const match = subjectCode.exec(row.subject);
      const code = match?.[0] || row.subject;
      const title = match ? row.subject.slice(code.length).trim() || code : code;
      const course: Subject = courses.get(code) ?? { code, title, m: [] };
      const meeting: Meeting = [row.weekday, clock(row.start_time), clock(row.end_time),
        row.room_code_raw ?? "", row.professor_name, row.id];
      if (row.room_place_id) meeting[6] = row.room_place_id;
      course.m.push(meeting);
      courses.set(code, course);
    }
    if (data.length < 500) {
      await requireAccount(owner);
      return [...courses.values()];
    }
  }
}

export async function importClasses(owner: string, subjects: Subject[], replace: boolean, file: File | null) {
  const clock = (time: string) => {
    const minutes = mins(time);
    return `${String(Math.floor(minutes / 60)).padStart(2, "0")}:${String(minutes % 60).padStart(2, "0")}`;
  };
  const meetings = subjects.flatMap(course => course.m.map(m => ({
    id: crypto.randomUUID(),
    subject: course.title === course.code ? course.code : `${course.code} ${course.title}`,
    weekday: m[0],
    start_time: clock(m[1]), end_time: clock(m[2]), room_code_raw: m[3], professor_name: m[4] || null,
  })));
  if (!meetings.length) throw new Error("Choose at least one meeting.");
  const client = await requireAccount(owner);
  let id: string | null = null;
  let path: string | null = null;
  if (file) {
    const extension = file.name.split(".").pop()?.toLowerCase() ?? "";
    if (!Object.hasOwn(mimeTypes, extension)) throw new Error("Choose a PDF, JPG, PNG or WebP file.");
    id = uploads.get(file) ?? crypto.randomUUID();
    uploads.set(file, id);
    path = `${owner}/${id}.${extension}`;
    const { error } = await client.storage.from("schedule-images").upload(path, file, {
      contentType: mimeTypes[extension], upsert: true,
    });
    if (error) throw error;
  }
  await requireAccount(owner);
  const { error } = await client.rpc(replace ? "replace_student_timetable" : "import_student_timetable", {
    expected_user: owner, import_upload: id, original_path: path, meetings,
  });
  if (error) throw error;
}

function meetingIds(subject: Subject) {
  const ids = subject.m.map(m => m[5]);
  if (!ids.length || !ids.every((id): id is string => Boolean(id))) {
    throw new Error("Reload your timetable before editing.");
  }
  return ids;
}

export async function updateClass(owner: string, subject: Subject, index: number,
  code: string, description: string, room: string) {
  const ids = meetingIds(subject);
  const target = ids[index];
  if (!target) throw new Error("Reload your timetable before editing.");
  const client = await requireAccount(owner);
  const { error } = await client.rpc("edit_timetable_class", {
    expected_user: owner, meeting_ids: ids, target_meeting: target,
    new_subject: code === subject.code && !subjectCode.test(code) ? description : `${code} ${description}`,
    new_room: room, change_professor: false,
  });
  if (error) throw error;
}

export async function updateProfessor(owner: string, subject: Subject, professor: string | null) {
  const ids = meetingIds(subject);
  const client = await requireAccount(owner);
  const { error } = await client.rpc("set_timetable_professor", {
    expected_user: owner, meeting_ids: ids, professor,
  });
  if (error) throw error;
}

/** Moves one meeting to another day and/or time. Times are the app's "h:mm AM" strings. */
export async function updateMeetingTime(owner: string, subject: Subject, index: number,
  weekday: number, start: string, end: string) {
  const id = subject.m[index]?.[5];
  if (!id) throw new Error("Reload your timetable before editing.");
  const clock = (minutes: number) => `${String(Math.floor(minutes / 60)).padStart(2, "0")}:${String(minutes % 60).padStart(2, "0")}`;
  const client = await requireAccount(owner);
  const { data, error } = await client.from("class_sessions")
    .update({ weekday, start_time: clock(mins(start)), end_time: clock(mins(end)), updated_at: new Date().toISOString() })
    .eq("user_id", owner).eq("id", id).select("id");
  if (error) throw error;
  if (!data?.length) throw new Error("Reload your timetable before editing.");
}

/** Removes the given meetings (one meeting, or every meeting of a subject). */
export async function deleteMeetings(owner: string, subject: Subject, indexes: number[]) {
  const ids = indexes.map(i => subject.m[i]?.[5]);
  if (!ids.length || !ids.every((id): id is string => Boolean(id))) {
    throw new Error("Reload your timetable before deleting.");
  }
  const client = await requireAccount(owner);
  const { data, error } = await client.from("class_sessions")
    .delete().eq("user_id", owner).in("id", ids).select("id");
  if (error) throw error;
  if (!data?.length) throw new Error("Reload your timetable before deleting.");
}
