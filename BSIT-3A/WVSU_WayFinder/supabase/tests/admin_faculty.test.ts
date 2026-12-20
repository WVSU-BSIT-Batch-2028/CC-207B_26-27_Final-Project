// @vitest-environment node
import { PGlite } from "@electric-sql/pglite";
import { readFileSync, readdirSync } from "node:fs";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 45_000 });

const ADMIN = "00000000-0000-0000-0000-00000000000a";
const STUDENT = "00000000-0000-0000-0000-00000000000b";
const INACTIVE = "00000000-0000-0000-0000-00000000000c";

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
  await db.exec(`insert into wayfinder_admins (user_id) values ('${ADMIN}');`);
});

afterAll(async () => { await db?.close(); });

async function as(role: "anon" | "authenticated", uid: string, query: string) {
  await db.exec(`set role ${role}; select set_config('test.uid', '${uid}', false);`);
  try { return (await db.query(query)).rows; } finally { await db.exec("reset role"); }
}

const authenticated = (uid: string, query: string) => as("authenticated", uid, query);
const publicRead = (query: string) => as("anon", "", query);

describe("fresh-install faculty contract", () => {
  it("creates only the canonical faculty table and skips bundled faculty data", async () => {
    expect((await db.query("select to_regclass('public.faculty') as duplicate, (select count(*)::int from faculty_directory) as total")).rows)
      .toEqual([{ duplicate: null, total: 0 }]);
  });

  it("uses the same admin RPC and verified-only endpoint as production", async () => {
    const save = "select save_wayfinder_faculty(null, 'Fresh Instructor', 'Instructor', null, null, null, null, 'verified', 'Source') as id";
    await expect(authenticated(STUDENT, save)).rejects.toThrow(/administrator access/);
    const created = await authenticated(ADMIN, save);
    expect(created).toHaveLength(1);
    expect(await publicRead("select full_name from faculty_directory")).toEqual([{ full_name: "Fresh Instructor" }]);
    expect(await authenticated(ADMIN, "select verified_by from wayfinder_admin_faculty")).toEqual([{ verified_by: ADMIN }]);
    await expect(publicRead("select verified_by from faculty_directory")).rejects.toThrow(/permission denied/);
  });
});
