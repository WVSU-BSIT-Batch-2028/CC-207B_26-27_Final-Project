// @vitest-environment node
import { PGlite } from "@electric-sql/pglite";
import { readFileSync, readdirSync } from "node:fs";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 45_000 });

const ADMIN_1 = "00000000-0000-0000-0000-00000000000a";
const ADMIN_2 = "00000000-0000-0000-0000-00000000000b";
const USER_1 = "00000000-0000-0000-0000-00000000000c";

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
      created_at timestamptz,
      last_sign_in_at timestamptz,
      email_confirmed_at timestamptz
    );
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    grant usage on schema auth to anon, authenticated;
    create schema storage;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text, owner uuid);
    alter table storage.objects enable row level security;
    create function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name, '/') $$;
    insert into auth.users (id, email, raw_app_meta_data) values
      ('${ADMIN_1}', 'admin1@wvsu.test', '{"provider":"email"}'),
      ('${ADMIN_2}', 'admin2@wvsu.test', '{"provider":"email"}'),
      ('${USER_1}', null, '{"provider":"phone"}');
  `);

  const files = readdirSync("supabase/migrations").filter((file) => file.endsWith(".sql")).sort();
  for (const file of files) {
    await db.exec(readFileSync(`supabase/migrations/${file}`, "utf8"));
  }
  await db.exec(`insert into public.wayfinder_admins (user_id, is_active) values ('${ADMIN_1}', true);`);
});

afterAll(async () => {
  await db?.close();
});

async function as<T>(role: "anon" | "authenticated", uid: string | null, query: string, values: unknown[] = []) {
  await db.exec(`set role ${role}; select set_config('test.uid', '${uid ?? ""}', false);`);
  try {
    return (await db.query<T>(query, values)).rows;
  } finally {
    await db.exec("reset role;");
  }
}

describe("0023 admin CRUD RPCs and security hardening", () => {
  it("deletes unreferenced places, refuses referenced ones, and enforces https photo URLs", async () => {
    await expect(
      as("authenticated", ADMIN_1, "select public.save_wayfinder_place($1, $2, null)", [
        "wf-bldg-badphoto",
        JSON.stringify({ kind: "building", name: "Bad Photo Hall", photo_url: "javascript:alert(1)" }),
      ]),
    ).rejects.toThrow(/https:\/\//);

    await as("authenticated", ADMIN_1, "select public.save_wayfinder_place($1, $2, null)", [
      "wf-bldg-parent",
      JSON.stringify({ kind: "building", name: "Parent Hall", photo_url: "https://cdn.example.test/p.jpg" }),
    ]);
    await as("authenticated", ADMIN_1, "select public.save_wayfinder_place($1, $2, null)", [
      "wf-room-child",
      JSON.stringify({ kind: "room", name: "Room 101", parent_id: "wf-bldg-parent", floor: 1 }),
    ]);

    await expect(
      as("authenticated", USER_1, "select public.delete_wayfinder_place($1)", ["wf-room-child"]),
    ).rejects.toThrow(/administrator access/);

    await expect(
      as("authenticated", ADMIN_1, "select public.delete_wayfinder_place($1)", ["wf-bldg-parent"]),
    ).rejects.toThrow(/Remove or reassign locations/);

    await expect(
      as("authenticated", ADMIN_1, "select public.delete_wayfinder_place($1)", ["wf-room-child"]),
    ).resolves.toEqual([{ delete_wayfinder_place: "wf-room-child" }]);

    await expect(
      as("authenticated", ADMIN_1, "select public.delete_wayfinder_place($1)", ["wf-bldg-parent"]),
    ).resolves.toEqual([{ delete_wayfinder_place: "wf-bldg-parent" }]);

    const audit = await as<{ action: string }>(
      "authenticated",
      ADMIN_1,
      "select action from public.wayfinder_admin_audit(null, 'wf-room-child', 'places', 'deleted')",
    );
    expect(audit).toHaveLength(1);
  });

  it("re-stamps verified_by and verified_at when updating fields on an already verified faculty row", async () => {
    const idRes = await as<{ id: string }>(
      "authenticated",
      ADMIN_1,
      "select public.save_wayfinder_faculty(null, 'Prof. Alpha', 'Instructor', null, null, null, null, 'verified', 'College directory') as id",
    );
    const facId = idRes[0].id;

    await as("authenticated", ADMIN_1, "select public.wayfinder_admin_set_user_role($1, true)", [ADMIN_2]);

    await as(
      "authenticated",
      ADMIN_2,
      "select public.save_wayfinder_faculty($1, 'Prof. Alpha', 'Associate Professor', null, null, null, 'Mon 9-11', 'verified', 'College directory')",
      [facId],
    );

    const [row] = await as<{ verified_by: string; position_title: string }>(
      "authenticated",
      ADMIN_2,
      "select verified_by, position_title from public.wayfinder_admin_faculty where id = $1",
      [facId],
    );
    expect(row).toEqual({ verified_by: ADMIN_2, position_title: "Associate Professor" });
  });

  it("manages admin roles safely, returns non-null emails, and purges schedule files on user delete", async () => {
    const listed = await as<{ id: string; email: string }>(
      "authenticated",
      ADMIN_1,
      "select * from public.wayfinder_admin_list_users(null, 500, null)",
    );
    expect(listed.find((u) => u.id === USER_1)?.email).toBe("");

    await expect(
      as("authenticated", ADMIN_1, "select public.wayfinder_admin_set_user_role($1, false)", [ADMIN_1]),
    ).rejects.toThrow(/currently signed in/);

    await as("authenticated", ADMIN_1, "select public.wayfinder_admin_set_user_role($1, false)", [ADMIN_2]);
    await expect(
      as("authenticated", ADMIN_2, "select public.wayfinder_admin_set_user_role($1, true)", [ADMIN_2]),
    ).rejects.toThrow(/administrator access/);

    await db.exec(`insert into storage.objects (bucket_id, name) values ('schedule-images', '${USER_1}/sched.pdf');`);
    await expect(
      as("authenticated", ADMIN_1, "select public.wayfinder_admin_delete_user($1)", [USER_1]),
    ).resolves.toEqual([{ wayfinder_admin_delete_user: USER_1 }]);

    const leftoverFiles = await db.query(`select name from storage.objects where bucket_id = 'schedule-images'`);
    expect(leftoverFiles.rows).toEqual([]);
  });

  it("deletes unpublished process drafts while blocking deletion of published guides, and blocks direct writes", async () => {
    const payload = {
      name: "Draft Guide",
      source: "Registrar",
      requirements: [{ kind: "document", text: "ID" }],
      steps: [{ title: "Step 1", action: "Submit" }],
    };
    await as("authenticated", ADMIN_1, "select public.wayfinder_admin_save_process($1, null, 'draft', $2::jsonb)", [
      "proc-draft-del",
      JSON.stringify(payload),
    ]);
    await expect(
      as("authenticated", ADMIN_1, "select public.wayfinder_admin_delete_process($1)", ["proc-draft-del"]),
    ).resolves.toEqual([{ wayfinder_admin_delete_process: "proc-draft-del" }]);

    await as("authenticated", ADMIN_1, "select public.wayfinder_admin_save_process($1, null, 'publish', $2::jsonb)", [
      "proc-pub-keep",
      JSON.stringify(payload),
    ]);
    await expect(
      as("authenticated", ADMIN_1, "select public.wayfinder_admin_delete_process($1)", ["proc-pub-keep"]),
    ).rejects.toThrow(/Archive the guide instead/);

    await expect(
      as("authenticated", ADMIN_1, "insert into public.places (id, kind, name) values ('direct-bypass', 'landmark', 'Bypass')"),
    ).rejects.toThrow(/permission denied/);
  });
});
