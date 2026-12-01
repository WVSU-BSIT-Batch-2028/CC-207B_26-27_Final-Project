// @vitest-environment node
import { PGlite } from "@electric-sql/pglite";
import { readFileSync, readdirSync } from "node:fs";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 45_000 });

const ADMIN = "00000000-0000-0000-0000-00000000000a";
const MEMBER = "00000000-0000-0000-0000-00000000000b";
const INACTIVE = "00000000-0000-0000-0000-00000000000c";
const migrationFile = "0015_wayfinder_admin_users.sql";
const migration = readFileSync(`supabase/migrations/${migrationFile}`, "utf8");
let db: PGlite;

beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    grant usage on schema public to anon, authenticated, service_role;
    create schema auth;
    create table auth.users (
      id uuid primary key,
      email varchar(255),
      encrypted_password text,
      raw_app_meta_data jsonb,
      raw_user_meta_data jsonb,
      created_at timestamp with time zone,
      last_sign_in_at timestamp with time zone,
      email_confirmed_at timestamp with time zone
    );
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    grant usage on schema auth to anon, authenticated;
    create schema storage;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (id serial primary key, bucket_id text, name text);
    alter table storage.objects enable row level security;
    create function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name, '/') $$;
    insert into auth.users (id, email, encrypted_password, raw_app_meta_data, raw_user_meta_data, created_at, last_sign_in_at, email_confirmed_at) values
      ('${ADMIN}', 'Admin@WVSU.test', 'secret-hash-admin', '{"provider":"email"}', '{"wayfinder_profile":{"student_number":"2024M0001"}}', '2026-01-01', '2026-12-01', '2026-01-01'),
      ('${MEMBER}', 'student@wvsu.test', 'secret-hash-student', '{"provider":"google"}', '{"wayfinder_profile":{"student_number":"2024M0002"}}', '2026-02-01', null, '2026-02-01'),
      ('${INACTIVE}', 'former@wvsu.test', 'secret-hash-former', '{"provider":"email"}', '{}', '2026-03-01', '2026-03-05', null);
  `);
  const files = readdirSync("supabase/migrations").filter(file => file.endsWith(".sql")).sort();
  for (const file of files.filter(file => file < migrationFile)) {
    await db.exec(readFileSync(`supabase/migrations/${file}`, "utf8"));
  }
  await db.exec(`
    insert into wayfinder_admins (user_id, is_active) values ('${ADMIN}', true), ('${INACTIVE}', false);
  `);
  await db.exec(migration);
});

afterAll(async () => { await db?.close(); });

async function as<T>(role: "anon" | "authenticated", user: string, sql: string, values: unknown[] = []) {
  await db.exec(`set role ${role}; select set_config('test.uid', '${user}', false);`);
  try {
    return (await db.query<T>(sql, values)).rows;
  } finally {
    await db.exec("reset role;");
  }
}

const listSql = "select * from public.wayfinder_admin_list_users($1, $2, $3)";

describe("administrator user directory", () => {
  it("denies anonymous callers, ordinary users, and inactive administrators", async () => {
    await expect(as("anon", "", listSql, [null, 500, null])).rejects.toMatchObject({ code: "42501" });
    await expect(as("authenticated", MEMBER, listSql, [null, 500, null]))
      .rejects.toMatchObject({ code: "42501", message: expect.stringMatching(/active wayfinder administrator/i) });
    await expect(as("authenticated", INACTIVE, listSql, [null, 500, null]))
      .rejects.toMatchObject({ code: "42501", message: expect.stringMatching(/active wayfinder administrator/i) });
  });

  it("lists every account with membership flags for an active administrator", async () => {
    const rows = await as<{ id: string; email: string; is_admin: boolean; is_active: boolean; provider: string }>(
      "authenticated", ADMIN, listSql, [null, 500, null],
    );
    expect(rows.map(row => row.id)).toEqual([ADMIN, MEMBER, INACTIVE]);
    expect(rows.find(row => row.id === ADMIN)).toMatchObject({ is_admin: true, is_active: true, provider: "email" });
    expect(rows.find(row => row.id === INACTIVE)).toMatchObject({ is_admin: true, is_active: false });
    expect(rows.find(row => row.id === MEMBER)).toMatchObject({ is_admin: false, is_active: false, provider: "google" });
  });

  it("returns only the explicit columns, never passwords or metadata", async () => {
    const [row] = await as<Record<string, unknown>>("authenticated", ADMIN, listSql, [null, 1, null]);
    expect(Object.keys(row).sort()).toEqual([
      "created_at", "email", "email_confirmed_at", "id", "is_active", "is_admin", "last_sign_in_at", "provider",
    ]);
    expect(JSON.stringify(await as("authenticated", ADMIN, listSql, [null, 500, null]))).not.toMatch(/secret-hash|2024M000/);
  });

  it("searches emails case-insensitively and pages by ID", async () => {
    const found = await as<{ email: string }>("authenticated", ADMIN, listSql, ["wvsu.TEST", 500, null]);
    expect(found.map(row => row.email)).toEqual(["Admin@WVSU.test", "student@wvsu.test", "former@wvsu.test"]);
    const first = await as<{ id: string }>("authenticated", ADMIN, listSql, [null, 1, null]);
    const next = await as<{ id: string }>("authenticated", ADMIN, listSql, [null, 1, first[0].id]);
    expect(next[0].id).not.toBe(first[0].id);
  });

  it("caps each page at 500 rows", async () => {
    const rows = await as<{ id: string }>("authenticated", ADMIN, listSql, [null, 10_000, null]);
    expect(rows.length).toBeLessThanOrEqual(500);
  });
});
