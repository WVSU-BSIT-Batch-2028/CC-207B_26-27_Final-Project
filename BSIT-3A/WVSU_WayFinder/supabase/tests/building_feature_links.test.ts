// @vitest-environment node
import { PGlite } from "@electric-sql/pglite";
import { readFileSync, readdirSync } from "node:fs";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 45_000 });

const migrationFile = "0017_building_feature_links.sql";
const migration = readFileSync(`supabase/migrations/${migrationFile}`, "utf8");
let db: PGlite;

// Verified in the live database; one is deliberately left unverified to prove it gets no link.
const verifiedBuildings = [
  "bldg-new-academic-building", "bldg-cop-building", "bldg-college-of-dentistry",
  "bldg-college-of-business-and-management", "bldg-cict-building", "bldg-rizal-hall",
  "bldg-administration", "bldg-college-of-communication", "bldg-center-for-foreign-languages",
  "bldg-coop-building", "bldg-college-of-medicine-roxas-hall", "bldg-psfw-building-college-of-medicine-annex-1",
];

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
    create schema storage;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text, owner uuid);
    alter table storage.objects enable row level security;
    create function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name, '/') $$;
  `);
  const files = readdirSync("supabase/migrations").filter(file => file.endsWith(".sql")).sort();
  for (const file of files.filter(file => file < migrationFile)) {
    await db.exec(readFileSync(`supabase/migrations/${file}`, "utf8"));
  }
  await db.exec(`
    insert into places (id, kind, name, status) values
      ${verifiedBuildings.map(id => `('${id}', 'building', '${id}', 'verified')`).join(",\n      ")},
      ('bldg-college-of-nursing', 'building', 'College of Nursing', 'unverified'),
      ('bldg-quezon-hall', 'building', 'Quezon Hall', 'verified');
    insert into building_features (feature_id, place_id, status) values (10, 'bldg-quezon-hall', 'verified')
      on conflict do nothing;
  `);
  await db.exec(migration);
});

afterAll(async () => { await db?.close(); });

describe("building feature links", () => {
  it("links each verified inventory building to its map polygon", async () => {
    const rows = (await db.query<{ feature_id: number; place_id: string; status: string }>(
      "select feature_id, place_id, status from building_features where place_id <> 'bldg-quezon-hall' order by feature_id",
    )).rows;
    expect(rows.every(row => row.status === "verified")).toBe(true);
    expect(rows).toHaveLength(12);
    expect(rows.find(row => row.feature_id === 31)?.place_id).toBe("bldg-administration");
    expect(rows.find(row => row.feature_id === 19)?.place_id).toBe("bldg-cict-building");
  });

  it("skips the unverified building and leaves the existing Quezon Hall link alone", async () => {
    const nursing = (await db.query("select * from building_features where place_id = 'bldg-college-of-nursing'")).rows;
    expect(nursing).toHaveLength(0);
    const quezon = (await db.query<{ place_id: string }>("select place_id from building_features where feature_id = 10")).rows;
    expect(quezon).toEqual([{ place_id: "bldg-quezon-hall" }]);
  });

  it("can be re-run without duplicating or changing links", async () => {
    await db.exec(migration);
    const [{ count }] = (await db.query<{ count: number }>("select count(*)::int as count from building_features")).rows;
    expect(count).toBe(13);
  });
});
