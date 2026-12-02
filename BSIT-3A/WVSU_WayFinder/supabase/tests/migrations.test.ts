// @vitest-environment node
// Applies 0001-0007 in an in-process Postgres (PGlite) with stand-ins for Supabase's auth/storage
// schemas, then checks the access rules. This proves the SQL, not that it is applied to the live project.
import { PGlite } from "@electric-sql/pglite";
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { beforeAll, describe, expect, it, vi } from "vitest";
// Each test builds a fresh Postgres with all migrations; under a full parallel run that can exceed the defaults.
vi.setConfig({ testTimeout: 30_000, hookTimeout: 30_000 });

const sql = (f: string) => readFileSync(join(process.cwd(), "supabase/migrations", f), "utf8");
let db: PGlite;
const A = "00000000-0000-0000-0000-00000000000a";
const B = "00000000-0000-0000-0000-00000000000b";

beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    grant usage on schema public to anon, authenticated, service_role;
    create schema auth; create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    grant usage on schema auth to anon, authenticated; grant execute on function auth.uid() to anon, authenticated;
    create schema storage;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (id serial primary key, bucket_id text, name text);
    alter table storage.objects enable row level security;
    create function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name, '/') $$;
    grant usage on schema storage to authenticated; grant all on storage.objects to authenticated; grant usage, select on all sequences in schema storage to authenticated;
    insert into auth.users values ('${A}'), ('${B}');
  `);
  for (const f of ["0001_places.sql", "0002_faculty.sql", "0003_schedule.sql", "0004_processes.sql", "0005_campus_paths.sql", "0006_building_features.sql", "0007_rooms_on_blueprints.sql", "0012_student_timetable.sql", "0014_manage_student_timetable.sql"]) await db.exec(sql(f));
  await db.exec(`grant select on public.places to anon, authenticated;`);
  await db.exec(`
    insert into places (id, kind, name, status, source, verified_by, verified_at) values ('office-reg', 'office', 'Registrar', 'verified', 's', 'v', now());
    insert into processes (id, name, is_published, status, source, verified_by, verified_at) values
      ('p-pub', 'Published', true, 'verified', 's', 'v', now()), ('p-draft', 'Draft', false, 'verified', 's', 'v', now());
    insert into processes (id, name, is_published, status) values ('p-unv', 'Unverified', true, 'unverified');
    insert into process_steps values ('p-pub', 1, 'office-reg', 'Registrar', 'Submit'), ('p-draft', 1, 'office-reg', 'Registrar', 'Secret');
    insert into walk_nodes values ('n1', 1, 1, 'verified'), ('n2', 1, 2, 'unverified');
    insert into places (id, kind, name, status, description) values ('bldg-lib', 'building', 'Library', 'verified', 'Main library');
    insert into building_features values (21, 'bldg-lib', 'verified'), (33, 'bldg-lib', 'verified'), (20, 'bldg-lib', 'unverified');
  `);
});

async function as<T>(role: string, uid: string | null, q: string) {
  await db.exec(`set role ${role}; select set_config('test.uid', '${uid ?? ""}', false);`);
  try { return (await db.query<T>(q)).rows; } finally { await db.exec("reset role"); }
}

it("keeps canonical migration versions unique and orders timetable management after guarded places", () => {
  const files = readdirSync("supabase/migrations").filter(file => file.endsWith(".sql")).sort();
  const versions = files.map(file => file.split("_", 1)[0]);
  expect(new Set(versions).size).toBe(files.length);
  expect(files.filter(file => /^(0011|0012|0013|0014)_/.test(file))).toEqual([
    "0011_wayfinder_faculty_admin.sql",
    "0012_student_timetable.sql",
    "0013_wayfinder_place_admin.sql",
    "0014_manage_student_timetable.sql",
  ]);
});

describe("processes", () => {
  it("students see only published + verified guides and their steps", async () => {
    expect(await as<{ id: string }>("anon", null, "select id from processes order by id")).toEqual([{ id: "p-pub" }]);
    expect(await as<{ action: string }>("anon", null, "select action from process_steps")).toEqual([{ action: "Submit" }]);
  });
  it("a verified guide needs a source", async () => {
    await expect(db.exec("insert into processes (id, name, status) values ('x', 'x', 'verified')")).rejects.toThrow(/processes_verified_requires_source/);
  });
});

describe("walkways", () => {
  it("only verified nodes are readable", async () => {
    expect(await as<{ id: string }>("anon", null, "select id from walk_nodes")).toEqual([{ id: "n1" }]);
  });
});

describe("building features (map polygons → places)", () => {
  it("students read only verified links; one place can own several polygons", async () => {
    expect(await as<{ feature_id: number }>("anon", null, "select feature_id from building_features order by feature_id")).toEqual([{ feature_id: 21 }, { feature_id: 33 }]);
    expect(await as<{ description: string }>("anon", null, "select description from places where id = 'bldg-lib'")).toEqual([{ description: "Main library" }]);
  });
  it("a polygon links to at most one place, and only to a real place", async () => {
    await expect(db.exec("insert into building_features values (21, 'office-reg', 'verified')")).rejects.toThrow(/duplicate key/);
    await expect(db.exec("insert into building_features values (99, 'nope', 'verified')")).rejects.toThrow(/foreign key/);
  });
});

describe("private schedules", () => {
  it("exposes only the production timetable management signatures to authenticated callers", async () => {
    const { rows } = await db.query(`
      select proname, proargnames, oidvectortypes(proargtypes) as arguments, prorettype::regtype::text as returns,
        pronargdefaults, proconfig, prosecdef,
        has_function_privilege('anon', oid, 'execute') as anon_execute,
        has_function_privilege('authenticated', oid, 'execute') as authenticated_execute
      from pg_proc where pronamespace = 'public'::regnamespace
        and proname in ('edit_timetable_class', 'replace_student_timetable')
      order by proname
    `);
    const permissions = { proconfig: ['search_path=""'], prosecdef: false, anon_execute: false, authenticated_execute: true };
    expect(rows).toEqual([
      { ...permissions, proname: "edit_timetable_class", arguments: "uuid, uuid[], uuid, text, text, text, boolean", returns: "void", pronargdefaults: 2,
        proargnames: ["expected_user", "meeting_ids", "target_meeting", "new_subject", "new_room", "new_professor", "change_professor"] },
      { ...permissions, proname: "replace_student_timetable", arguments: "uuid, uuid, text, jsonb", returns: "integer", pronargdefaults: 0,
        proargnames: ["expected_user", "import_upload", "original_path", "meetings"] },
    ]);
  });

  it("imports a private PDF timetable once and lets only its owner edit its professor", async () => {
    const upload = "824fd658-f924-4a16-acc1-61751e897141";
    const first = "824fd658-f924-4a16-acc1-61751e897142";
    const second = "824fd658-f924-4a16-acc1-61751e897143";
    const data = JSON.stringify([
      { id: first, subject: "IT 102 Networks", weekday: 2, start_time: "08:00", end_time: "10:30", room_code_raw: "ICT 103" },
      { id: second, subject: "IT 102 Networks", weekday: 4, start_time: "09:00", end_time: "12:30", room_code_raw: "ICT 104" },
    ]);
    const call = (owner: string, path: string) =>
      `select public.import_student_timetable('${owner}', '${upload}', '${path}', '${data}') as added`;
    const path = `${A}/${upload}.pdf`;
    expect(await as("authenticated", A, call(A, path))).toEqual([{ added: 2 }]);
    expect(await as("authenticated", A, call(A, path))).toEqual([{ added: 0 }]);
    await expect(as("authenticated", B, call(A, path))).rejects.toThrow(/same account/);
    await expect(as("authenticated", B, call(B, path))).rejects.toThrow(/private folder/);
    await expect(as("anon", null, call(A, path))).rejects.toThrow(/permission denied/);
    expect(await as("authenticated", B, `select * from schedule_uploads where id = '${upload}'`)).toEqual([]);
    await expect(as("authenticated", B, `
      insert into class_sessions (upload_id, subject, weekday, start_time, end_time, room_code_raw)
        values ('${upload}', 'Other subject', 2, '10:30', '12:00', '')
    `)).rejects.toThrow(/row-level security/);
    await as("authenticated", A, `select public.set_timetable_professor('${A}', array['${first}', '${second}']::uuid[], 'Prof Example')`);
    await expect(as("authenticated", B, `select public.set_timetable_professor('${B}', array['${first}']::uuid[], 'Wrong')`))
      .rejects.toThrow(/schedule changed/);
    expect(await as("authenticated", A, `select professor_name from class_sessions where upload_id = '${upload}'`))
      .toEqual([{ professor_name: "Prof Example" }, { professor_name: "Prof Example" }]);
    expect(await as("authenticated", B, `select subject from class_sessions where upload_id = '${upload}'`)).toEqual([]);
    await as("authenticated", A, `select public.set_timetable_professor('${A}', array['${first}', '${second}']::uuid[], '')`);
    expect(await as("authenticated", A, `select professor_name from class_sessions where upload_id = '${upload}'`))
      .toEqual([{ professor_name: null }, { professor_name: null }]);
  });


  it("rolls back the document metadata and meetings when a batch is invalid", async () => {
    const upload = "824fd658-f924-4a16-acc1-61751e897148";
    const id = "824fd658-f924-4a16-acc1-61751e897149";
    const data = JSON.stringify([
      { id, subject: "Valid", weekday: 3, start_time: "08:00", end_time: "10:00", room_code_raw: "" },
      { id: "824fd658-f924-4a16-acc1-61751e897147", subject: "Invalid", weekday: 3, start_time: "10:00", end_time: "08:00", room_code_raw: "" },
    ]);
    await expect(as("authenticated", A, `
      select public.import_student_timetable('${A}', '${upload}', '${A}/${upload}.pdf', '${data}')
    `)).rejects.toThrow(/check/);
    expect(await as("authenticated", A, `select id from schedule_uploads where id = '${upload}'`)).toEqual([]);
    expect(await as("authenticated", A, `select id from class_sessions where id = '${id}'`)).toEqual([]);
  });
  it("each student sees only their own classes; anon sees nothing", async () => {
    await as("authenticated", A, "insert into class_sessions (subject, weekday, start_time, end_time, room_code_raw) values ('Mine', 1, '08:00', '09:00', 'CB 203')");
    await as("authenticated", B, "insert into class_sessions (subject, weekday, start_time, end_time, room_code_raw) values ('Theirs', 2, '10:00', '11:00', 'GYM-X')");
    expect(await as<{ subject: string }>("authenticated", A, "select subject from class_sessions where upload_id is null")).toEqual([{ subject: "Mine" }]);
    await expect(as("anon", null, "select * from class_sessions")).rejects.toThrow(/permission denied/);
  });
  it("can't write a row for someone else, and times are Asia/Manila only", async () => {
    await expect(as("authenticated", A, `insert into class_sessions (user_id, subject, weekday, start_time, end_time, room_code_raw) values ('${B}', 'x', 1, '08:00', '09:00', 'x')`)).rejects.toThrow(/row-level security/);
    await expect(as("authenticated", A, "insert into class_sessions (subject, weekday, start_time, end_time, room_code_raw, tz) values ('x', 1, '08:00', '09:00', 'x', 'UTC')")).rejects.toThrow(/check/);
  });
  it("edits a selected room, rolls back a failed replacement and preserves other accounts", async () => {
    const first = "924fd658-f924-4a16-acc1-61751e897142";
    const second = "924fd658-f924-4a16-acc1-61751e897143";
    const replacement = "924fd658-f924-4a16-acc1-61751e897144";
    const other = "924fd658-f924-4a16-acc1-61751e897145";
    const upload = "924fd658-f924-4a16-acc1-61751e897146";
    await as("authenticated", A, `
      insert into class_sessions (id, subject, weekday, start_time, end_time, room_code_raw, room_place_id, professor_name)
      values ('${first}', 'IT 102 Networks', 1, '10:00', '11:00', 'ICT 103', 'bldg-lib', 'Prof One'),
             ('${second}', 'IT 102 Networks', 2, '10:00', '11:00', 'ICT 104', 'bldg-lib', 'Prof Two')
    `);
    await as("authenticated", B, `
      insert into class_sessions (id, subject, weekday, start_time, end_time, room_code_raw, professor_name)
      values ('${other}', 'Other timetable', 1, '10:00', '11:00', 'QH 2', 'Prof Other')
    `);
    const rows = (owner: string) => as("authenticated", owner, "select * from class_sessions order by id");
    const before = await rows(A);
    const otherBefore = await rows(B);
    const edit = (owner: string, ids = `array['${first}', '${second}']::uuid[]`, target = first, extra = "") =>
      `select public.edit_timetable_class(expected_user => '${owner}', meeting_ids => ${ids},
        target_meeting => '${target}', new_subject => ' IT 102 Network Design ', new_room => ' ICT 107 '${extra})`;
    await expect(as("anon", null, edit(A))).rejects.toThrow(/permission denied/);
    await expect(as("authenticated", B, edit(A))).rejects.toThrow(/same account/);
    await expect(as("authenticated", B, edit(B))).rejects.toThrow(/timetable changed/);
    await expect(as("authenticated", A, edit(A, `array['${first}', '${other}']::uuid[]`, other,
      ", new_professor => 'Wrong', change_professor => true"))).rejects.toThrow(/timetable changed/);
    await expect(as("authenticated", A, edit(A, `array['${first}', null]::uuid[]`, second))).rejects.toThrow(/timetable changed/);
    expect(await rows(A)).toEqual(before);
    expect(await rows(B)).toEqual(otherBefore);
    await as("authenticated", A, edit(A));
    const selectedRows = () => as("authenticated", A, `
      select subject, room_code_raw, room_place_id, professor_name
      from class_sessions where id in ('${first}', '${second}') order by id
    `);
    const edited = [
      { subject: "IT 102 Network Design", room_code_raw: "ICT 107", room_place_id: null, professor_name: "Prof One" },
      { subject: "IT 102 Network Design", room_code_raw: "ICT 104", room_place_id: "bldg-lib", professor_name: "Prof Two" },
    ];
    expect(await selectedRows()).toEqual(edited);
    await as("authenticated", A, edit(A, undefined, first, ", new_professor => ' Prof Updated ', change_professor => true"));
    expect(await selectedRows()).toEqual(edited.map(row => ({ ...row, professor_name: "Prof Updated" })));
    await as("authenticated", A, edit(A, undefined, first, ", new_professor => null, change_professor => true"));
    expect(await selectedRows()).toEqual(edited.map(row => ({ ...row, professor_name: null })));
    const saved = await rows(A);
    const replace = (owner: string, meetings: unknown, original = false) =>
      `select public.replace_student_timetable(expected_user => '${owner}', import_upload => ${original ? `'${upload}'` : "null"},
        original_path => ${original ? `'${owner}/${upload}.pdf'` : "null"}, meetings => '${JSON.stringify(meetings)}') as added`;
    await expect(as("authenticated", A, replace(A, []))).rejects.toThrow(/between 1 and 500/);
    await expect(as("authenticated", A, replace(A, { weekday: 4 }))).rejects.toThrow(/between 1 and 500|non-array/);
    const valid = [{ id: replacement, subject: "New class", weekday: 4, start_time: "08:00", end_time: "09:00", room_code_raw: "QH 1" }];
    await expect(as("authenticated", A, replace(A, [...valid, { ...valid[0], id: upload, end_time: "07:00" }], true)))
      .rejects.toThrow(/check/);
    expect(await as("authenticated", A, `select id from schedule_uploads where id = '${upload}'`)).toEqual([]);
    await expect(as("anon", null, replace(A, valid))).rejects.toThrow(/permission denied/);
    await expect(as("authenticated", B, replace(A, valid))).rejects.toThrow(/same account/);
    expect(await rows(A)).toEqual(saved);
    expect(await rows(B)).toEqual(otherBefore);
    expect(await as("authenticated", A, replace(A, valid))).toEqual([{ added: 1 }]);
    expect(await as("authenticated", A, "select id from class_sessions")).toEqual([{ id: replacement }]);
    expect(await rows(B)).toEqual(otherBefore);
  });

  it("restores the previous timetable when the delegated import returns zero", async () => {
    await as("authenticated", A, `insert into class_sessions (subject, weekday, start_time, end_time, room_code_raw)
      values ('Keep this class', 1, '11:00', '12:00', 'QH 1')`);
    const rows = () => as("authenticated", A, "select * from class_sessions order by id");
    const previous = await rows();
    expect(previous.length).toBeGreaterThan(0);
    const { rows: [saved] } = await db.query<{ definition: string }>(`
      select pg_get_functiondef('public.import_student_timetable(uuid, uuid, text, jsonb)'::regprocedure) as definition
    `);
    // The normal importer inserts at least one valid meeting after deletion. Inject its zero-result path locally.
    try {
      await db.exec(`
        create or replace function public.import_student_timetable(
          expected_user uuid, import_upload uuid, original_path text, meetings jsonb
        ) returns integer language sql security invoker set search_path = ''
        as $$ select case when exists (select 1 from public.class_sessions where user_id = expected_user)
                          then -1 else 0 end $$;
      `);
      await expect(as("authenticated", A, `select public.replace_student_timetable('${A}', null, null,
        '[{"id":"924fd658-f924-4a16-acc1-61751e897147","subject":"New class","weekday":4,"start_time":"08:00","end_time":"09:00","room_code_raw":"QH 1"}]')`))
        .rejects.toThrow(/No classes were saved/);
      expect(await rows()).toEqual(previous);
    } finally {
      await db.exec(saved.definition);
    }
  });

  it("0007: room spots are fractions of the image, readable only when verified; prefixes are upper-case letters", async () => {
    await db.exec(`
      insert into places (id, kind, name, status) values ('bldg-cict', 'building', 'CICT Building', 'verified');
      insert into places (id, kind, name, room_code, room_label, floor, parent_id, status) values ('room-ict-201', 'room', 'ICT 201', 'ICT201', 'ICT 201', 2, 'bldg-cict', 'verified');
      insert into floor_plans (id, building_id, floor, image_url, width_px, height_px, status) values ('fp-cict-2', 'bldg-cict', 2, 'https://x/p.png', 1600, 900, 'verified');
      insert into floor_plan_rooms (id, floor_plan_id, place_id, label, shape, x, y, w, h, status) values
        ('s1', 'fp-cict-2', 'room-ict-201', 'ICT 201', 'rect', .1, .2, .15, .1, 'verified'),
        ('s2', 'fp-cict-2', 'room-ict-201', 'ICT 201?', 'marker', .5, .5, null, null, 'unverified');
      insert into room_code_prefixes (prefix, building_id, map_name, status) values ('ICT', 'bldg-cict', 'CICT Building', 'verified');
    `);
    expect(await as("anon", null, "select id from floor_plan_rooms")).toEqual([{ id: "s1" }]);
    expect(await as("anon", null, "select room_label from places where id = 'room-ict-201'")).toEqual([{ room_label: "ICT 201" }]);
    await expect(db.exec("insert into floor_plan_rooms (id, floor_plan_id, place_id, label, shape, x, y, w, h) values ('bad', 'fp-cict-2', 'room-ict-201', 'x', 'rect', 1.5, .2, .1, .1)")).rejects.toThrow(/check/);
    await expect(db.exec("insert into floor_plan_rooms (id, floor_plan_id, place_id, label, shape, x, y) values ('bad2', 'fp-cict-2', 'room-ict-201', 'x', 'rect', .1, .2)")).rejects.toThrow(/check/);
    await expect(db.exec("insert into room_code_prefixes (prefix) values ('ict')")).rejects.toThrow(/check/);
    await expect(as("anon", null, "insert into room_code_prefixes (prefix) values ('ZZ')")).rejects.toThrow(/permission denied|row-level security/);
  });
  it("schedule images: only inside the owner's folder", async () => {
    await as("authenticated", A, `insert into storage.objects (bucket_id, name) values ('schedule-images', '${A}/t.jpg')`);
    await expect(as("authenticated", A, `insert into storage.objects (bucket_id, name) values ('schedule-images', '${B}/t.jpg')`)).rejects.toThrow(/row-level security/);
    expect(await as("authenticated", B, "select name from storage.objects")).toEqual([]);
  });

  it("0018: only active admins can delete another account, and never themselves", async () => {
    const adminDb = new PGlite();
    await adminDb.exec(`
      create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
      grant usage on schema public to anon, authenticated, service_role;
      create schema auth; create table auth.users (id uuid primary key);
      create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
      grant usage on schema auth to anon, authenticated; grant execute on function auth.uid() to anon, authenticated;
      insert into auth.users values ('${A}'), ('${B}');
    `);
    await adminDb.exec(sql("0001_places.sql"));
    await adminDb.exec(sql("0010_wayfinder_admin.sql"));
    await adminDb.exec(sql("0018_wayfinder_admin_delete_user.sql"));
    await adminDb.exec(`insert into public.wayfinder_admins (user_id, is_active) values ('${A}', true);`);

    const asAdminDb = async <T>(role: string, uid: string | null, q: string) => {
      await adminDb.exec(`set role ${role}; select set_config('test.uid', '${uid ?? ""}', false);`);
      try { return (await adminDb.query<T>(q)).rows; } finally { await adminDb.exec("reset role"); }
    };

    await expect(asAdminDb("anon", null, `select public.wayfinder_admin_delete_user('${B}')`)).rejects.toThrow(/permission denied/);
    await expect(asAdminDb("authenticated", B, `select public.wayfinder_admin_delete_user('${A}')`)).rejects.toThrow(/administrator access required/);
    await expect(asAdminDb("authenticated", A, `select public.wayfinder_admin_delete_user('${A}')`)).rejects.toThrow(/currently signed in/);
    expect(await asAdminDb<{ wayfinder_admin_delete_user: string }>("authenticated", A, `select public.wayfinder_admin_delete_user('${B}')`))
      .toEqual([{ wayfinder_admin_delete_user: B }]);
    expect((await adminDb.query<{ id: string }>("select id from auth.users order by id")).rows).toEqual([{ id: A }]);
    await expect(asAdminDb("authenticated", A, `select public.wayfinder_admin_delete_user('${B}')`)).rejects.toThrow(/Account not found/);
  });

  it("0019: only active admins can delete faculty directory rows", async () => {
    const facDb = new PGlite();
    await facDb.exec(`
      create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
      grant usage on schema public to anon, authenticated, service_role;
      create schema auth; create table auth.users (id uuid primary key);
      create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
      grant usage on schema auth to anon, authenticated; grant execute on function auth.uid() to anon, authenticated;
      insert into auth.users values ('${A}'), ('${B}');
    `);
    await facDb.exec(sql("0001_places.sql"));
    await facDb.exec(sql("0002_faculty.sql"));
    await facDb.exec(sql("0010_wayfinder_admin.sql"));
    await facDb.exec(sql("0019_wayfinder_faculty_delete.sql"));
    await facDb.exec(`insert into public.wayfinder_admins (user_id, is_active) values ('${A}', true);`);
    const facId = "00000000-0000-0000-0000-000000000777";
    await facDb.exec(`insert into public.faculty_directory (id, full_name, status) values ('${facId}', 'Prof. Demo', 'unverified');`);

    const asFacDb = async <T>(role: string, uid: string | null, q: string) => {
      await facDb.exec(`set role ${role}; select set_config('test.uid', '${uid ?? ""}', false);`);
      try { return (await facDb.query<T>(q)).rows; } finally { await facDb.exec("reset role"); }
    };

    await expect(asFacDb("anon", null, `select public.delete_wayfinder_faculty('${facId}')`)).rejects.toThrow(/permission denied/);
    await expect(asFacDb("authenticated", B, `select public.delete_wayfinder_faculty('${facId}')`)).rejects.toThrow(/administrator access is required/);
    expect(await asFacDb<{ delete_wayfinder_faculty: string }>("authenticated", A, `select public.delete_wayfinder_faculty('${facId}')`))
      .toEqual([{ delete_wayfinder_faculty: facId }]);
    expect((await facDb.query<{ id: string }>("select id from public.faculty_directory")).rows).toEqual([]);
    await expect(asFacDb("authenticated", A, `select public.delete_wayfinder_faculty('${facId}')`)).rejects.toThrow(/Faculty record not found/);
  });
});
