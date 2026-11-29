// @vitest-environment node
import { PGlite } from "@electric-sql/pglite";
import { readFileSync, readdirSync } from "node:fs";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 45_000 });

const ADMIN = "00000000-0000-0000-0000-00000000000a";
const STUDENT = "00000000-0000-0000-0000-00000000000b";
const INACTIVE = "00000000-0000-0000-0000-00000000000c";
const IMPORT = "0012_faculty_directory_import.sql";
const migration = (file: string) => readFileSync(`supabase/migrations/${file}`, "utf8");
let db: PGlite;

beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    grant usage on schema public to anon, authenticated, service_role;
    create schema auth; create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    grant usage on schema auth to anon, authenticated;
    create schema storage;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (id serial primary key, bucket_id text, name text);
    alter table storage.objects enable row level security;
    create function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name, '/') $$;
    insert into auth.users values ('${ADMIN}'), ('${STUDENT}'), ('${INACTIVE}');
  `);
  const files = readdirSync("supabase/migrations").filter((file) => file.endsWith(".sql")).sort();
  expect(new Set(files.map((file) => file.split("_")[0])).size).toBe(files.length);
  for (const file of files) await db.exec(migration(file));
  await db.exec(`
    insert into wayfinder_admins (user_id, is_active) values ('${ADMIN}', true), ('${INACTIVE}', false);
    insert into places (id, kind, name, status, parent_id) values
      ('test-building', 'building', 'Test Building', 'verified', null),
      ('test-office', 'office', 'Test Office', 'unverified', 'test-building');
    insert into faculty (full_name, department, college_id, office_id, status, source, verified_by, verified_at) values
      ('Test Published', 'Existing department', 'CICT', 'test-office', 'verified', 'Reviewer approved', 'reviewer', now()),
      ('Test Draft', null, 'CICT', null, 'unverified', 'Working notes', null, null);
  `);
});

afterAll(async () => { await db?.close(); });

async function as(role: "anon" | "authenticated", uid: string, query: string) {
  await db.exec(`set role ${role}; select set_config('test.uid', '${uid}', false);`);
  try { return (await db.query(query)).rows; } finally { await db.exec("reset role"); }
}

const authenticated = (uid: string, query: string) => as("authenticated", uid, query);
const publicRead = (query: string) => as("anon", "", query);

describe("admin faculty and place policies", () => {
  it("publishes the 406 supplied records and retains an existing record on import replay", async () => {
    expect(await publicRead("select count(*)::int as total from wayfinder_faculty where position_title is not null")).toEqual([{ total: 406 }]);
    const [before] = (await db.query<{ id: string }>("select id from faculty where official_email is not null order by id limit 1")).rows;
    await db.query("update faculty set department = 'Preserved department', office_id = 'test-office', status = 'unverified' where id = $1", [before.id]);
    await db.exec(migration(IMPORT));
    expect((await db.query("select department, office_id, status from faculty where id = $1", [before.id])).rows)
      .toEqual([{ department: "Preserved department", office_id: "test-office", status: "unverified" }]);
    expect((await db.query("select count(*)::int as total from faculty where official_email is not null")).rows).toEqual([{ total: 406 }]);
  });

  it("hides drafts, private review data, and unverified offices from public profiles", async () => {
    expect(await publicRead("select full_name, department, college_code, office_id from wayfinder_faculty where full_name like 'Test %'"))
      .toEqual([{ full_name: "Test Published", department: "Existing department", college_code: "CICT", office_id: null }]);
    await expect(publicRead("select * from wayfinder_admin_faculty")).rejects.toThrow(/permission denied/);
    await expect(authenticated(STUDENT, "select source, verified_by from faculty")).rejects.toThrow(/permission denied/);
    expect(await authenticated(STUDENT, "select * from wayfinder_admin_faculty")).toEqual([]);
    expect(await authenticated(ADMIN, "select id from wayfinder_faculty where full_name = 'Test Draft'")).toEqual([]);
    expect(await authenticated(ADMIN, "select full_name, source from wayfinder_admin_faculty where full_name = 'Test Draft'"))
      .toEqual([{ full_name: "Test Draft", source: "Working notes" }]);
  });

  it("requires active membership for faculty and place writes and blocks self-provisioning", async () => {
    for (const user of [STUDENT, INACTIVE]) {
      expect(await authenticated(user, "select is_wayfinder_admin() as allowed")).toEqual([{ allowed: false }]);
      await expect(authenticated(user, "insert into faculty (full_name) values ('Blocked')")).rejects.toThrow(/row-level security/);
      expect(await authenticated(user, "update faculty set full_name = 'Blocked' where full_name = 'Test Published' returning id")).toEqual([]);
      await expect(authenticated(user, "insert into places (id, kind, name) values ('blocked', 'office', 'Blocked')")).rejects.toThrow(/row-level security/);
      await expect(authenticated(user, `insert into wayfinder_admins (user_id) values ('${user}')`)).rejects.toThrow(/permission denied/);
    }
    await expect(publicRead("insert into faculty (full_name) values ('Blocked')")).rejects.toThrow(/permission denied/);
    await expect(publicRead("insert into places (id, kind, name) values ('blocked', 'office', 'Blocked')")).rejects.toThrow(/permission denied/);
    await expect(authenticated(ADMIN, "insert into faculty (full_name, verified_by) values ('Blocked', 'spoofed')")).rejects.toThrow(/permission denied/);
    await expect(authenticated(ADMIN, "insert into faculty (full_name, status) values ('Missing source', 'verified')")).rejects.toThrow(/faculty_verified_requires_source/);
  });

  it("publishes, edits and unpublishes the same UUID and records the actual verifier", async () => {
    const query = "insert into faculty (full_name, position_title, college_id, office_id, status, source) values ('Test Created', 'Instructor', 'CICT', 'test-office', 'verified', 'Source A') returning id";
    const [record] = await authenticated(ADMIN, query) as { id: string }[];
    expect(await publicRead(`select full_name, position_title, office_id from wayfinder_faculty where id = '${record.id}'`))
      .toEqual([{ full_name: "Test Created", position_title: "Instructor", office_id: null }]);
    await authenticated(ADMIN, "update places set status = 'verified' where id = 'test-office' returning id");
    expect(await publicRead(`select office_name, office_parent_name from wayfinder_faculty where id = '${record.id}'`))
      .toEqual([{ office_name: "Test Office", office_parent_name: "Test Building" }]);
    expect(await authenticated(ADMIN, `select verified_by, verified_at is not null as stamped from wayfinder_admin_faculty where id = '${record.id}'`))
      .toEqual([{ verified_by: ADMIN, stamped: true }]);
    await authenticated(ADMIN, "update places set status = 'archived' where id = 'test-office' returning id");
    expect(await publicRead(`select office_id from wayfinder_faculty where id = '${record.id}'`)).toEqual([{ office_id: null }]);
    expect(await authenticated(ADMIN, `update faculty set position_title = 'Professor', status = 'unverified' where id = '${record.id}' returning id`))
      .toEqual([record]);
    expect(await publicRead(`select id from wayfinder_faculty where id = '${record.id}'`)).toEqual([]);
    expect(await authenticated(ADMIN, `select position_title, verified_by from wayfinder_admin_faculty where id = '${record.id}'`))
      .toEqual([{ position_title: "Professor", verified_by: null }]);
  });
});
