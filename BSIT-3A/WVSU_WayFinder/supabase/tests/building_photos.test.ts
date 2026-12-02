// @vitest-environment node
import { PGlite } from "@electric-sql/pglite";
import { readFileSync, readdirSync } from "node:fs";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 45_000 });

const ADMIN = "00000000-0000-0000-0000-00000000000a";
const MEMBER = "00000000-0000-0000-0000-00000000000b";
const INACTIVE = "00000000-0000-0000-0000-00000000000c";
const migrationFile = "0016_building_photos.sql";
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
    create table auth.users (id uuid primary key, email varchar(255), raw_app_meta_data jsonb, created_at timestamptz);
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    grant usage on schema auth to anon, authenticated;
    insert into auth.users (id) values ('${ADMIN}'), ('${MEMBER}'), ('${INACTIVE}');
    create schema storage;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text, owner uuid);
    alter table storage.objects enable row level security;
    create function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name, '/') $$;
    grant usage on schema storage to anon, authenticated;
    grant select, insert, update, delete on storage.objects to anon, authenticated;
    grant select on storage.buckets to anon, authenticated;
  `);
  const files = readdirSync("supabase/migrations").filter(file => file.endsWith(".sql")).sort();
  for (const file of files.filter(file => file < migrationFile)) {
    await db.exec(readFileSync(`supabase/migrations/${file}`, "utf8"));
  }
  await db.exec(`insert into wayfinder_admins (user_id, is_active) values ('${ADMIN}', true), ('${INACTIVE}', false);`);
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

const upload = (role: "anon" | "authenticated", user: string, bucket: string, name: string) =>
  as(role, user, "insert into storage.objects (bucket_id, name) values ($1, $2) returning id", [bucket, name]);

describe("building photo bucket", () => {
  it("is public, capped at 5 MB, and accepts only PNG, JPEG and WEBP", async () => {
    const [bucket] = await db.query<{ public: boolean; file_size_limit: string; allowed_mime_types: string[] }>(
      "select public, file_size_limit, allowed_mime_types from storage.buckets where id = 'building-photos'",
    ).then(result => result.rows);
    expect(bucket.public).toBe(true);
    expect(Number(bucket.file_size_limit)).toBe(5 * 1024 * 1024);
    expect(bucket.allowed_mime_types).toEqual(["image/png", "image/jpeg", "image/webp"]);
  });

  it("denies anonymous callers, ordinary accounts, and inactive administrators", async () => {
    await expect(upload("anon", "", "building-photos", "wf-test/a.png")).rejects.toMatchObject({ code: "42501" });
    await expect(upload("authenticated", MEMBER, "building-photos", "wf-test/a.png")).rejects.toThrow(/row-level security/i);
    await expect(upload("authenticated", INACTIVE, "building-photos", "wf-test/a.png")).rejects.toThrow(/row-level security/i);
  });

  it("lets an active administrator add, replace and remove photos in this bucket only", async () => {
    const [added] = await upload("authenticated", ADMIN, "building-photos", "wf-test/a.png");
    expect(added.id).toBeDefined();
    await as("authenticated", ADMIN, "update storage.objects set name = 'wf-test/b.png' where bucket_id = 'building-photos'");
    await as("authenticated", ADMIN, "delete from storage.objects where bucket_id = 'building-photos'");
    await expect(upload("authenticated", ADMIN, "schedule-images", "wf-test/a.png")).rejects.toThrow(/row-level security/i);
  });
});
