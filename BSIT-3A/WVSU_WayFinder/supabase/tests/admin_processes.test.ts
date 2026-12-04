// @vitest-environment node
import { PGlite } from "@electric-sql/pglite";
import { readFileSync } from "node:fs";
import { afterAll, beforeAll, expect, it, vi } from "vitest";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 45_000 });

const admin = "00000000-0000-0000-0000-00000000000a";
const student = "00000000-0000-0000-0000-00000000000b";
const inactiveAdmin = "00000000-0000-0000-0000-00000000000c";
const list = "select * from public.wayfinder_admin_list_processes()";
let db: PGlite;

beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    insert into auth.users values ('${admin}'), ('${student}'), ('${inactiveAdmin}');
  `);
  for (const migration of ["0001_places", "0004_processes", "0010_wayfinder_admin"]) {
    await db.exec(readFileSync(`supabase/migrations/${migration}.sql`, "utf8"));
  }
  await db.exec(`
    insert into public.wayfinder_admins (user_id, is_active) values ('${admin}', true), ('${inactiveAdmin}', false);
    insert into public.processes (id, name, is_published, status) values
      ('a-draft', 'Enrollment draft', true, 'unverified');
    insert into public.processes (id, name, is_published, status, source, verified_by, verified_at) values
      ('b-public', 'Transcript request', true, 'verified', 'Registrar', 'Reviewer', now()),
      ('c-hidden', 'Clearance', false, 'verified', 'Registrar', 'Reviewer', now());
    insert into public.process_requirements (process_id, position, kind, text) values
      ('a-draft', 2, 'note', 'Bring photocopies'),
      ('a-draft', 1, 'document', 'Student ID'),
      ('b-public', 1, 'document', 'Request form');
    insert into public.process_steps (process_id, position, title, action) values
      ('a-draft', 2, 'Pay', 'Pay fees'),
      ('a-draft', 1, 'Apply', 'Submit form'),
      ('b-public', 1, 'Request', 'Visit registrar');
  `);
  await db.exec(readFileSync("supabase/migrations/0020_wayfinder_admin_processes.sql", "utf8"));
});

afterAll(async () => { await db?.close(); });

async function as<T>(role: "anon" | "authenticated", user: string, query: string) {
  await db.exec(`set role ${role}; select set_config('test.uid', '${user}', false);`);
  try {
    return (await db.query<T>(query)).rows;
  } finally {
    await db.exec("reset role");
  }
}

it("returns drafts, published guides and unpublished verified guides to active admins with ordered children", async () => {
  const rows = await as<{ id: string }>("authenticated", admin, list);
  expect(rows.map((row) => row.id)).toEqual(["a-draft", "b-public", "c-hidden"]);
  expect(rows[0]).toMatchObject({
    status: "unverified",
    is_published: true,
    requirements: [
      { position: 1, kind: "document", text: "Student ID" },
      { position: 2, kind: "note", text: "Bring photocopies" },
    ],
    steps: [
      { position: 1, title: "Apply", action: "Submit form", office_place_id: null },
      { position: 2, title: "Pay", action: "Pay fees", office_place_id: null },
    ],
  });
  expect(rows[2]).toMatchObject({ status: "verified", is_published: false, requirements: [], steps: [] });
  await expect(as("authenticated", admin, "select id from public.wayfinder_admin_list_processes(1, 'a-draft')"))
    .resolves.toEqual([{ id: "b-public" }]);
});

it("denies the admin endpoint to guests, students and inactive admins and preserves public visibility rules", async () => {
  await expect(as("anon", "", list)).rejects.toMatchObject({ code: "42501" });
  await expect(as("authenticated", student, list)).rejects.toMatchObject({ code: "42501" });
  await expect(as("authenticated", inactiveAdmin, list)).rejects.toMatchObject({ code: "42501" });
  for (const [role, user] of [["anon", ""], ["authenticated", student]] as const) {
    await expect(as(role, user, "select id from public.processes")).resolves.toEqual([{ id: "b-public" }]);
    await expect(as(role, user, "select process_id from public.process_requirements")).resolves.toEqual([{ process_id: "b-public" }]);
    await expect(as(role, user, "select process_id from public.process_steps")).resolves.toEqual([{ process_id: "b-public" }]);
  }
});
