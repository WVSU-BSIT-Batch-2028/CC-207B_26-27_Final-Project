// @vitest-environment node
import { PGlite } from "@electric-sql/pglite";
import { readFileSync } from "node:fs";
import { afterAll, beforeAll, expect, it, vi } from "vitest";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 45_000 });

const ADMIN = "00000000-0000-0000-0000-00000000000a";
const STUDENT = "00000000-0000-0000-0000-00000000000b";
const rowId = (n: number) => `00000000-0000-0000-0001-${String(n).padStart(12, "0")}`;
const patch = readFileSync("supabase/production/faculty_directory_compatibility.sql", "utf8");
const rollback = readFileSync("supabase/production/faculty_directory_rollback.sql", "utf8");
let db: PGlite;
let originalRows: unknown[];
let originalMembership: unknown[];
let originalAcl: unknown[];

const snapshotRows = async () => (await db.query("select to_jsonb(f) as row from faculty_directory f order by id")).rows;
const snapshotMembership = async () => (await db.query("select to_jsonb(a) as row from wayfinder_admins a order by user_id")).rows;
const snapshotAcl = async () => (await db.query(`
  select null::text as col, acl.* from pg_class c cross join lateral aclexplode(c.relacl) acl
  where c.oid = 'faculty_directory'::regclass
  union all
  select a.attname::text, acl.* from pg_attribute a cross join lateral aclexplode(a.attacl) acl
  where a.attrelid = 'faculty_directory'::regclass and a.attnum > 0 and not a.attisdropped
  order by col nulls first, grantor, grantee, privilege_type, is_grantable
`)).rows;

beforeAll(async () => {
  db = new PGlite();
  // Standalone fixture for the inspected deployment. All faculty and Auth values are synthetic.
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    grant usage on schema public to anon, authenticated, service_role;
    create schema auth;
    grant usage on schema auth to anon, authenticated, service_role;
    create table auth.users (id uuid primary key);
    insert into auth.users values ('${ADMIN}'), ('${STUDENT}');
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('test.uid', true), '')::uuid $$;

    create table wayfinder_admins (user_id uuid primary key references auth.users(id),
      is_active boolean not null default true, created_at timestamptz not null default now());
    alter table wayfinder_admins enable row level security;
    grant select on wayfinder_admins to authenticated;
    create policy own_membership on wayfinder_admins for select to authenticated using (user_id = auth.uid());
    insert into wayfinder_admins (user_id) values ('${ADMIN}');
    create function is_wayfinder_admin() returns boolean language sql stable security definer set search_path = '' as
      $$ select exists (select 1 from public.wayfinder_admins a where a.user_id = auth.uid() and a.is_active = true) $$;
    revoke all on function is_wayfinder_admin() from public;
    grant execute on function is_wayfinder_admin() to authenticated, service_role;

    create table places (id text primary key, kind text not null, name text not null,
      short_name text, floor int, parent_id text references places(id), status text not null,
      updated_at timestamptz not null default now());
    insert into places (id, kind, name, short_name, floor, parent_id, status) values
      ('test-bldg', 'building', 'Test Building', null, null, null, 'verified'),
      ('test-college', 'college', 'Test College', 'TC', null, null, 'verified'),
      ('test-office', 'office', 'Test Office', null, 1, 'test-bldg', 'verified');
    alter table places enable row level security;
    grant select on places to anon, authenticated;
    grant insert, update on places to authenticated;
    create policy public_places on places for select to anon, authenticated using (status = 'verified');
    create policy admin_places_read on places for select to authenticated using (is_wayfinder_admin());
    create policy admin_places_insert on places for insert to authenticated with check (is_wayfinder_admin());
    create policy admin_places_update on places for update to authenticated using (is_wayfinder_admin()) with check (is_wayfinder_admin());

    create table faculty_directory (
      id uuid not null default gen_random_uuid() constraint faculty_pkey primary key,
      full_name text not null constraint faculty_full_name_check check (btrim(full_name) <> ''),
      position_title text,
      college_id text constraint faculty_college_id_fkey references places(id) on delete set null,
      office_id text constraint faculty_office_id_fkey references places(id) on delete set null,
      official_email text,
      office_hours text,
      status text not null default 'unverified' constraint faculty_status_check check (status in ('demo', 'unverified', 'verified')),
      source text, verified_by text, verified_at timestamptz,
      constraint faculty_verified_requires_source check (
        status <> 'verified' or (nullif(btrim(source), '') is not null and nullif(btrim(verified_by), '') is not null and verified_at is not null)
      )
    );
    alter table faculty_directory enable row level security;
    grant select on faculty_directory to anon;
    grant select, insert, update on faculty_directory to authenticated;
    grant select, insert, update, delete on faculty_directory to service_role;
    create policy live_verified_1 on faculty_directory for select to anon, authenticated using (status = 'verified');
    create policy live_verified_2 on faculty_directory for select to anon, authenticated using (status = 'verified');
    create policy live_admin_read on faculty_directory for select to authenticated using (is_wayfinder_admin());
    create policy live_admin_insert on faculty_directory for insert to authenticated with check (is_wayfinder_admin());
    create policy live_admin_update on faculty_directory for update to authenticated using (is_wayfinder_admin()) with check (is_wayfinder_admin());

    insert into faculty_directory (id, full_name, position_title, college_id, office_id, official_email, office_hours,
      status, source, verified_by, verified_at)
    select ('00000000-0000-0000-0001-' || lpad(i::text, 12, '0'))::uuid, 'Synthetic Faculty ' || i,
      'Instructor', 'test-college', 'test-office', 'test-' || i || '@example.test', 'Monday',
      case when i <= 406 then 'verified' else 'unverified' end, 'Existing source',
      case when i <= 406 then 'original-reviewer' end,
      case when i <= 406 then '2026-01-01 00:00:00+00'::timestamptz end
    from generate_series(1, 407) i;
  `);
  originalRows = await snapshotRows();
  originalMembership = await snapshotMembership();
  originalAcl = await snapshotAcl();
});

afterAll(async () => { await db?.close(); });

async function as(role: "anon" | "authenticated" | "service_role", uid: string, query: string, args: unknown[] = []) {
  await db.exec(`set role ${role}; select set_config('test.uid', '${uid}', false);`);
  try { return (await db.query(query, args)).rows; } finally { await db.exec("reset role"); }
}

const saveSql = "select save_wayfinder_faculty($1, $2, $3, $4, $5, $6, $7, $8, $9) as id";
const payload = (id: string | null, status: string, source: string | null) =>
  [id, "Edited Test Profile", "Instructor", "test-college", "test-office", "demo@example.test", "Monday", status, source];

it("rehearses cutover and rollback on the inspected production shape", async () => {
  expect(originalRows).toHaveLength(407);
  expect(await as("anon", "", "select source from faculty_directory limit 1")).toHaveLength(1);
  expect(await as("authenticated", ADMIN, "select id from faculty_directory")).toHaveLength(407);
  await db.exec("create view old_faculty_view as select * from faculty_directory; grant select on old_faculty_view to anon");
  await expect(db.exec(patch)).rejects.toThrow(/additional faculty view or function/);
  await db.exec("rollback; drop view old_faculty_view");
  await db.exec(patch);

  expect(await snapshotRows()).toEqual(originalRows);
  expect(await snapshotMembership()).toEqual(originalMembership);
  expect((await db.query("select to_regclass('public.faculty') as duplicate")).rows).toEqual([{ duplicate: null }]);
  for (const [role, uid] of [["anon", ""], ["authenticated", STUDENT], ["authenticated", ADMIN]] as const) {
    expect(await as(role, uid, "select id from faculty_directory")).toHaveLength(406);
    expect(await as(role, uid, "select id from faculty_directory where status <> 'verified'")).toEqual([]);
    await expect(as(role, uid, "select source, verified_by, verified_at from faculty_directory")).rejects.toThrow(/permission denied/);
    await expect(as(role, uid, "select id from faculty_directory where source = 'Existing source'")).rejects.toThrow(/permission denied/);
    await expect(as(role, uid, "select * from faculty_directory")).rejects.toThrow(/permission denied/);
    await expect(as(role, uid, "insert into faculty_directory (full_name) values ('Blocked')")).rejects.toThrow(/permission denied/);
    await expect(as(role, uid, "update faculty_directory set full_name = 'Blocked'")).rejects.toThrow(/permission denied/);
    await expect(as(role, uid, "delete from faculty_directory")).rejects.toThrow(/permission denied/);
  }
  await expect(as("anon", "", "select * from wayfinder_admin_faculty")).rejects.toThrow(/permission denied/);
  expect(await as("authenticated", STUDENT, "select * from wayfinder_admin_faculty")).toEqual([]);
  expect(await as("authenticated", ADMIN, "select id from wayfinder_admin_faculty")).toHaveLength(407);
  expect(await as("service_role", "", "select id, verified_by from faculty_directory")).toHaveLength(407);
  await expect(as("anon", "", saveSql, payload(null, "unverified", null))).rejects.toThrow(/permission denied/);
  await expect(as("authenticated", STUDENT, saveSql, payload(null, "verified", "School directory"))).rejects.toThrow(/administrator access/);

  const id = rowId(1);
  expect(await as("authenticated", ADMIN, saveSql, payload(id, "verified", "Existing source"))).toEqual([{ id }]);
  expect(await as("authenticated", ADMIN, `select verified_by, college_id, office_id from wayfinder_admin_faculty where id = '${id}'`))
    .toEqual([{ verified_by: "original-reviewer", college_id: "test-college", office_id: "test-office" }]);
  expect(await as("authenticated", ADMIN, saveSql, payload(id, "demo", null))).toEqual([{ id }]);
  expect(await as("authenticated", ADMIN, `select id from faculty_directory where id = '${id}'`)).toEqual([]);
  expect(await as("authenticated", ADMIN, saveSql, payload(id, "unverified", null))).toEqual([{ id }]);
  await expect(as("authenticated", ADMIN, saveSql, payload(id, "verified", null))).rejects.toThrow(/faculty_verified_requires_source/);
  expect(await as("authenticated", ADMIN, saveSql, payload(id, "verified", "New source"))).toEqual([{ id }]);
  expect(await as("authenticated", ADMIN, `select verified_by, verified_at is not null as stamped from wayfinder_admin_faculty where id = '${id}'`))
    .toEqual([{ verified_by: ADMIN, stamped: true }]);
  expect(await as("authenticated", ADMIN, "update places set name = 'Changed Building' where id = 'test-bldg' returning id"))
    .toEqual([{ id: "test-bldg" }]);

  await db.exec("update wayfinder_admins set is_active = false");
  expect(await as("authenticated", ADMIN, "select id from wayfinder_admin_faculty")).toEqual([]);
  await expect(as("authenticated", ADMIN, saveSql, payload(null, "verified", "New source"))).rejects.toThrow(/administrator access/);
  await db.exec("update wayfinder_admins set is_active = true");

  const editedRows = await snapshotRows();
  await db.exec(rollback);
  expect(await snapshotAcl()).toEqual(originalAcl);
  expect(await snapshotRows()).toEqual(editedRows);
  expect(await snapshotMembership()).toEqual(originalMembership);
  expect(await as("authenticated", ADMIN, "select id from faculty_directory")).toHaveLength(407);
  expect((await db.query("select to_regclass('public.wayfinder_admin_faculty') as view")).rows).toEqual([{ view: null }]);
});

it("stops before making changes when the reviewed faculty counts have drifted", async () => {
  await db.exec(`update faculty_directory set status = 'demo' where id = '${rowId(407)}'`);
  await expect(db.exec(patch)).rejects.toThrow(/407\/406\/1 baseline/);
  await db.exec("rollback");
  expect(await snapshotAcl()).toEqual(originalAcl);
  expect(await snapshotMembership()).toEqual(originalMembership);
  expect((await db.query("select to_regclass('public.wayfinder_admin_faculty') as view")).rows).toEqual([{ view: null }]);
});
