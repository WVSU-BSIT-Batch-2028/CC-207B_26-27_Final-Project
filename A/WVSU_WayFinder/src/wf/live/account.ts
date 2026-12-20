import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import type { Subject, Profile } from '../core';
let client: SupabaseClient | null = null;
export function studentClient() {
  const url = import.meta.env.VITE_SUPABASE_URL, key = import.meta.env.VITE_SUPABASE_ANON_KEY;
  if (!url || !key) return null;
  return client ??= createClient(url, key, { auth: { storageKey: 'wayfinder-student-auth', flowType: 'pkce' } });
}
export function mergeTimetables(current: Subject[], incoming: Subject[]): Subject[] {
  const minutes=(t:string)=>{const [hm,ap]=t.split(' ');let [h,m=0]=hm.split(':').map(Number);if(ap==='PM'&&h!==12)h+=12;if(ap==='AM'&&h===12)h=0;return h*60+m;};
  const next = structuredClone(current);
  for (const subject of incoming) {
    let course = next.find(s => s.code === subject.code);
    if (!course) { course = { ...subject, m: [] }; next.push(course); }
    for (const m of subject.m) if (!course.m.some(q => q[0] === m[0] && minutes(q[1]) === minutes(m[1]) && minutes(q[2]) === minutes(m[2]) && q[3].replace(/\s/g, '').toUpperCase() === m[3].replace(/\s/g, '').toUpperCase())) course.m.push([...m]);
  }
  return next;
}
export function accountProfile(metadata: Record<string, unknown>): Profile {
  const p = (metadata.wayfinder_profile || {}) as Partial<Profile>;
  return { role: 'student', first: String(metadata.given_name || metadata.first_name || metadata.full_name || metadata.name || ''), last: String(metadata.family_name || metadata.last_name || ''), mi: '', id: String(metadata.student_number || ''), college: '', program: '', year: '', section: '', campus: '', dept: '', office: '', position: '', ...p };
}
export function needsSetup(p: Profile | null) { return !p?.first || !p.id || !p.college || !p.campus || !p.consent || (p.role === 'student' && (!p.program || !p.year || !p.section)); }
export async function loadTimetable() {
  const c = studentClient()!;
  const rows: Record<string, any>[] = [];
  for (let start = 0; ; start += 500) {
    const { data, error } = await c.from('class_sessions').select('*').order('weekday').order('start_time').order('id').range(start, start + 499);
    if (error) throw error;
    rows.push(...data); if (data.length < 500) break;
  }
  const result: Subject[] = [];
  const clock = (t: string) => { const [h,m] = t.split(':').map(Number); return `${h % 12 || 12}${m ? ':' + String(m).padStart(2,'0') : ''} ${h >= 12 ? 'PM' : 'AM'}`; };
  for (const row of rows) {
    const match = /^[A-Za-z]{2,9}\s*[- ]?\s*\d{1,4}[A-Za-z]?\b/.exec(row.subject);
    const code = match?.[0] || row.subject, title = match ? row.subject.slice(match[0].length).trim() || code : code;
    let course = result.find(s => s.code === code);
    if (!course) { course = {code,title,m:[]}; result.push(course); }
    course.m.push([row.weekday,clock(row.start_time),clock(row.end_time),row.room_code_raw,row.professor_name,row.id]);
  }
  return result;
}
let upload: File | null = null;
export function stageUpload(file: File | null) { upload = file; }
export async function importClasses(subjects: Subject[], replace: boolean) {
  const c = studentClient()!, { data: { user } } = await c.auth.getUser();
  if (!user) throw new Error('Sign in before saving to your account.');
  let id: string | null = null, path: string | null = null;
  if (upload) {
    id = crypto.randomUUID(); path = `${user.id}/${id}.${upload.name.split('.').pop()!.toLowerCase()}`;
    const { error } = await c.storage.from('schedule-images').upload(path,upload);
    if (error) throw error;
  }
  const clock = (t: string) => { const [hm,ap] = t.split(' '); let [h,m=0] = hm.split(':').map(Number); if (ap === 'PM' && h !== 12) h+=12; if(ap==='AM'&&h===12)h=0; return `${String(h).padStart(2,'0')}:${String(m).padStart(2,'0')}`; };
  const meetings = subjects.flatMap(s => s.m.map(m => ({ id:crypto.randomUUID(),subject:`${s.code} ${s.title}`,weekday:m[0],start_time:clock(m[1]),end_time:clock(m[2]),room_code_raw:m[3],professor_name:m[4] || null })));
  const { error } = await c.rpc(replace ? 'replace_student_timetable' : 'import_student_timetable', {expected_user:user.id,import_upload:id,original_path:path,meetings});
  if(error) throw error;
  upload=null;
}
export async function updateClass(subject: Subject, index: number, code: string, description: string, room: string, professor: string) {
  const c=studentClient()!, {data:{user}}=await c.auth.getUser(); if(!user) throw new Error('Sign in first.');
  const ids=subject.m.map(m=>m[5]);
  const {error}=await c.rpc('edit_timetable_class',{expected_user:user.id,meeting_ids:ids,target_meeting:subject.m[index][5],new_subject:`${code} ${description}`,new_room:room,new_professor:professor,change_professor:true}); if(error)throw error;
}
