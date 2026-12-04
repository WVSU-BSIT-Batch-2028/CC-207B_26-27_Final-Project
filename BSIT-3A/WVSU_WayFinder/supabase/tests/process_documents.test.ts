// @vitest-environment node
import { PGlite } from "@electric-sql/pglite";
import { readFileSync, readdirSync } from "node:fs";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 45_000 });

const ADMIN = "00000000-0000-0000-0000-00000000000a";
const MEMBER = "00000000-0000-0000-0000-00000000000b";
const migrationFile = "0024_process_documents.sql";
const migration = readFileSync(`supabase/migrations/${migrationFile}`, "utf8");
const MAX_BYTES = 10 * 1024 * 1024;
const PDF = "application/pdf";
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
    insert into auth.users (id) values ('${ADMIN}'), ('${MEMBER}');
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
  await db.exec(`
    insert into wayfinder_admins (user_id, is_active) values ('${ADMIN}', true);
    insert into processes (id, name, is_published, status, source, verified_by, verified_at)
      values ('proc-transcript', 'Transcript request', true, 'verified', 'Registrar memo', 'admin', now()),
             ('proc-draft', 'Draft intake', false, 'unverified', null, null, null);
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

const add = (user: string, processId: string, path: string, mime = PDF, size = 2048, label = "Enrollment form") =>
  as<{ id: string }>(user === ADMIN ? "authenticated" : "authenticated", user,
    "select public.wayfinder_admin_add_process_document($1, $2, $3, $4, $5, $6) as id",
    [processId, path, "form.pdf", mime, size, label]);

describe("process documents (0024)", () => {
  it("creates a public process-documents bucket limited to 10 MB and the supported types", async () => {
    const [bucket] = (await db.query<{ public: boolean; file_size_limit: string; allowed_mime_types: string[] }>(
      "select public, file_size_limit, allowed_mime_types from storage.buckets where id = 'process-documents'",
    )).rows;
    expect(bucket.public).toBe(true);
    expect(Number(bucket.file_size_limit)).toBe(MAX_BYTES);
    expect(bucket.allowed_mime_types).toEqual(expect.arrayContaining([PDF, "image/png", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"]));
    expect(bucket.allowed_mime_types).not.toContain("text/html");
  });

  it("lets an active administrator attach a document to a saved guide, and does not change the guide's revision", async () => {
    const [before] = (await db.query<{ revision: number }>("select revision from processes where id = 'proc-transcript'")).rows;
    const [added] = await add(ADMIN, "proc-transcript", "proc-transcript/a1.pdf");
    expect(added.id).toMatch(/^[0-9a-f-]{36}$/);
    const [after] = (await db.query<{ revision: number }>("select revision from processes where id = 'proc-transcript'")).rows;
    expect(after.revision).toBe(before.revision);
  });

  it("gives students only the documents of published, verified guides", async () => {
    await add(ADMIN, "proc-draft", "proc-draft/d1.pdf", PDF, 100, "Draft template");
    const visible = await as<{ process_id: string }>("anon", "", "select process_id from process_documents order by process_id");
    expect(visible.map(row => row.process_id)).toEqual(["proc-transcript"]);
    const adminView = await as<{ process_id: string }>("authenticated", ADMIN, "select process_id from process_documents order by process_id");
    expect(adminView.map(row => row.process_id)).toEqual(["proc-draft", "proc-transcript"]);
  });

  it("refuses ordinary accounts, unsaved guides, paths outside the guide's folder, unsupported types and oversized files", async () => {
    await expect(add(MEMBER, "proc-transcript", "proc-transcript/m.pdf")).rejects.toThrow(/administrator access/i);
    await expect(add(ADMIN, "proc-missing", "proc-missing/a.pdf")).rejects.toThrow(/Save the guide as a draft/);
    await expect(add(ADMIN, "proc-transcript", "proc-draft/a.pdf")).rejects.toThrow(/does not belong to this process/);
    await expect(add(ADMIN, "proc-transcript", "proc-transcript/a.html", "text/html")).rejects.toThrow(/Unsupported document type/);
    await expect(add(ADMIN, "proc-transcript", "proc-transcript/big.pdf", PDF, MAX_BYTES + 1)).rejects.toThrow(/smaller than 10 MB/);
  });

  it("does not let anyone write rows directly, only through the administrator function", async () => {
    await expect(as("anon", "", "insert into process_documents (process_id, position, label, storage_path, file_name, mime_type, size_bytes) values ('proc-transcript', 9, 'x', 'proc-transcript/x.pdf', 'x.pdf', 'application/pdf', 1)"))
      .rejects.toMatchObject({ code: "42501" });
    await expect(as("authenticated", MEMBER, "delete from process_documents")).rejects.toMatchObject({ code: "42501" });
  });

  it("removes a document for an administrator and returns its storage path so the file can be deleted", async () => {
    const [row] = await as<{ id: string }>("authenticated", ADMIN, "select id from process_documents where storage_path = 'proc-transcript/a1.pdf'");
    const [result] = await as<{ path: string }>("authenticated", ADMIN, "select public.wayfinder_admin_delete_process_document($1::uuid) as path", [row.id]);
    expect(result.path).toBe("proc-transcript/a1.pdf");
    await expect(as("authenticated", ADMIN, "select public.wayfinder_admin_delete_process_document($1::uuid)", [row.id])).rejects.toThrow(/Document not found/);
    await expect(as("authenticated", MEMBER, "select public.wayfinder_admin_delete_process_document($1::uuid)", [row.id])).rejects.toThrow(/administrator access/i);
  });

  it("removes documents when their draft guide is deleted", async () => {
    await expect(as("authenticated", ADMIN, "select count(*)::int as n from process_documents where process_id = 'proc-draft'")).resolves.toEqual([{ n: 1 }]);
    await as("authenticated", ADMIN, "select public.wayfinder_admin_delete_process('proc-draft') as id");
    await expect(as("authenticated", ADMIN, "select count(*)::int as n from process_documents where process_id = 'proc-draft'")).resolves.toEqual([{ n: 0 }]);
  });
});
