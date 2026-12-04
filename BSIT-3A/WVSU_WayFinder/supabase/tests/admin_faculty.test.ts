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


describe("admin management safeguards",()=>{
 it("guards role changes and prevents changing your own role",async()=>{
  await expect(authenticated(STUDENT,`select wayfinder_admin_set_role('${INACTIVE}',true)`)).rejects.toThrow(/administrator access/);
  await expect(authenticated(ADMIN,`select wayfinder_admin_set_role('${ADMIN}',false)`)).rejects.toThrow(/own administrator/);
  await authenticated(ADMIN,`select wayfinder_admin_set_role('${INACTIVE}',true)`);
  expect(await authenticated(INACTIVE,"select is_wayfinder_admin() as allowed")).toEqual([{allowed:true}]);
  await authenticated(ADMIN,`select wayfinder_admin_set_role('${INACTIVE}',false)`);
  expect(await authenticated(INACTIVE,"select is_wayfinder_admin() as allowed")).toEqual([{allowed:false}]);
 });
 it("deletes only unreferenced places at the expected revision",async()=>{
  await db.exec("insert into places(id,kind,name,status) values('delete-parent','building','Delete parent','unverified'),('delete-child','room','Delete child','unverified'); update places set parent_id='delete-parent' where id='delete-child';");
  await expect(authenticated(ADMIN,"select wayfinder_admin_delete_place('delete-parent',null)")).rejects.toThrow(/changed/);
  await expect(authenticated(ADMIN,"select wayfinder_admin_delete_place(id,updated_at) from places where id='delete-parent'")).rejects.toThrow(/referenced/);
  await authenticated(ADMIN,"select wayfinder_admin_delete_place(id,updated_at) from places where id='delete-child'");
  await authenticated(ADMIN,"select wayfinder_admin_delete_place(id,updated_at) from places where id='delete-parent'");
  expect((await db.query("select id from places where id like 'delete-%'")).rows).toEqual([]);
 });
 it("saves map records with stale-write checks, validation, audit history and no cascades",async()=>{
  const save=(table:string,key:string,before:unknown,values:unknown)=>`select wayfinder_admin_map_save('${table}','${key}',${before===null?"null":"'"+JSON.stringify(before)+"'::jsonb"},'${JSON.stringify(values)}'::jsonb)`;
  await expect(authenticated(STUDENT,save('walk_nodes','new-node',null,{lng:122,lat:10,status:'unverified'}))).rejects.toThrow(/administrator access/);
  await expect(authenticated(ADMIN,save('places','bad',null,{}))).rejects.toThrow(/Unsupported/);
  await expect(authenticated(ADMIN,save('walk_nodes','new-node',null,{lng:222,lat:10,status:'unverified'}))).rejects.toThrow(/longitude/);
  await authenticated(ADMIN,save('walk_nodes','new-node',null,{lng:122,lat:10,status:'unverified'}));
  await expect(authenticated(ADMIN,save('walk_nodes','new-node',null,{lng:123,lat:10}))).rejects.toThrow(/changed/);
  const before=(await db.query("select * from walk_nodes where id='new-node'")).rows[0];
  await authenticated(ADMIN,save('walk_nodes','new-node',before,{lng:122.1}));
  const entries=await db.query("select action from wayfinder_audit_log where entity='walk_nodes' and record_id='new-node' order by id");expect(entries.rows).toEqual([{action:'created'},{action:'updated'}]);
  await expect(authenticated(ADMIN,save('walk_edges','bad-edge',null,{from_node:'new-node',to_node:'new-node',status:'unverified'}))).rejects.toThrow(/different nodes/);
 });
});

it("creates and edits every map resource and rejects unsafe references",async()=>{
 const save=async(table:string,key:string,values:Record<string,unknown>,before:unknown=null)=>authenticated(ADMIN,`select wayfinder_admin_map_save('${table}','${key}',${before===null?"null":"'"+JSON.stringify(before)+"'::jsonb"},'${JSON.stringify(values)}'::jsonb)`);
 await db.exec("insert into places(id,kind,name,status) values('map-building','building','Map building','verified'),('map-room','room','Map room','verified'); update places set parent_id='map-building' where id='map-room';");
 await save('floor_plans','test-plan',{building_id:'map-building',floor:1,image_url:'/plan.png',width_px:1000,height_px:800,status:'verified'});
 await save('floor_plan_rooms','test-spot',{floor_plan_id:'test-plan',place_id:'map-room',label:'Room',shape:'rect',x:0.2,y:0.2,w:0.1,h:0.1,status:'verified'});
 await expect(save('floor_plan_rooms','bad-spot',{floor_plan_id:'test-plan',place_id:'map-room',label:'Room',shape:'rect',x:0.9,y:0.9,w:0.2,h:0.2,status:'verified'})).rejects.toThrow(/inside/);
 await save('building_features','900001',{place_id:'map-building',status:'verified',geometry:{type:'Polygon',coordinates:[[[122,10],[122.1,10],[122.1,10.1],[122,10]]]}});
 await save('walk_nodes','map-a',{lng:122,lat:10,status:'verified'});await save('walk_nodes','map-b',{lng:122.1,lat:10.1,status:'verified'});
 await expect(save('walk_edges','bad-publish',{from_node:'map-a',to_node:'map-b',status:'verified'})).rejects.toThrow(/evidence/);
 await save('walk_edges','map-edge',{from_node:'map-a',to_node:'map-b',pedestrian_access:'both',pedestrian_evidence:'Survey',status:'verified'});
 await save('entrances','map-entry',{building_id:'map-building',name:'Main',lng:122,lat:10,node_id:'map-a',status:'verified'});
 await save('room_code_prefixes','TEST',{building_id:'map-building',status:'verified'});
 const node=(await db.query("select * from walk_nodes where id='map-a'")).rows[0];
 await expect(authenticated(ADMIN,`select wayfinder_admin_map_save('walk_nodes','map-a','${JSON.stringify(node)}'::jsonb,'{}'::jsonb,true)`)).rejects.toThrow(/referenced/);
 const rows=await authenticated(ADMIN,"select wayfinder_admin_map_list('floor_plans') as record");expect(rows.some((r:any)=>r.record.id==='test-plan')).toBe(true);
});
