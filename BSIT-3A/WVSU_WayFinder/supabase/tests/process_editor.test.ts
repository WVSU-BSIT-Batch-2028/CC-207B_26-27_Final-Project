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
  await db.exec(readFileSync("supabase/migrations/0021_wayfinder_process_editor.sql", "utf8"));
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


const payload = {name:"New guide",source:"Registrar verified instructions",requirements:[{kind:"document",text:"ID"}],steps:[{title:"Apply",action:"Submit the form"}]};
function save(revision: number | null, mode: string, data = payload) { return `select public.wayfinder_admin_save_process('proc-test',${revision ?? "null"},'${mode}','${JSON.stringify(data)}'::jsonb)`; }
it("denies non-admin writes", async () => { await expect(as("authenticated",student,save(null,"draft"))).rejects.toMatchObject({code:"42501"}); });
it("saves atomically, checks conflicts, publishes and archives without deletion", async () => {
 await as("authenticated",admin,save(null,"draft"));
 await expect(as("anon","","select id from processes where id='proc-test'")).resolves.toEqual([]);
 await expect(as("authenticated",admin,save(0,"publish"))).rejects.toThrow(/changed/);
 await expect(as("authenticated",admin,save(1,"publish",{...payload,source:""}))).rejects.toThrow(/source/);
 await as("authenticated",admin,save(1,"publish"));
 await expect(as("anon","","select id from processes where id='proc-test'")).resolves.toEqual([{id:"proc-test"}]);
 await expect(as("authenticated",admin,save(2,"draft",{...payload,steps:[]}))).rejects.toThrow(/locked/);
 await as("authenticated",admin,save(2,"archive"));
 await expect(as("anon","","select id from processes where id='proc-test'")).resolves.toEqual([]);
 const rows = await as<any>("authenticated",admin,"select * from wayfinder_admin_list_processes() where id='proc-test'");
 expect(rows[0]).toMatchObject({archived:true,revision:3,updated_by:admin});
 expect(rows[0].steps).toHaveLength(1);
});
