// @vitest-environment node
import { PGlite } from "@electric-sql/pglite";
import { readFileSync } from "node:fs";
import { beforeAll,afterAll,it,expect,vi } from "vitest";
vi.setConfig({testTimeout:30000,hookTimeout:45000});
let db:PGlite;
beforeAll(async()=>{
 db=new PGlite();
 await db.exec(`create role anon; create role authenticated; create role service_role; create schema auth;
 create table auth.users(id uuid primary key,email text,encrypted_password text);
 create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('test.uid',true),'')::uuid$$;
 create function public.is_wayfinder_admin() returns boolean language sql stable as $$select auth.uid()='00000000-0000-0000-0000-000000000001'::uuid$$;
 insert into auth.users values('00000000-0000-0000-0000-000000000001','admin@test','secret'),('00000000-0000-0000-0000-000000000002','student@test','secret');
 create table places(id text primary key,name text,status text);
 create table faculty_directory(id text primary key,full_name text);
 create table processes(id text primary key,name text,is_published boolean,archived boolean);
 create table process_steps(process_id text,position int,title text);
 create table process_requirements(process_id text,position int,text text);
 create table wayfinder_admins(user_id uuid,is_active boolean);
 select set_config('test.uid','00000000-0000-0000-0000-000000000001',false);`);
 await db.exec(readFileSync('supabase/migrations/0022_wayfinder_audit_log.sql','utf8'));
});
afterAll(async()=>{await db.close();});
it('captures edits, publishing and account deletion without secrets',async()=>{
 await db.exec(`insert into places values('office','Office','unverified'); update places set name='Registrar',status='verified' where id='office'; delete from auth.users where email='student@test';`);
 const {rows}=await db.query<any>('select * from wayfinder_admin_audit()');
 expect(rows.map(r=>r.action)).toEqual(['deleted','published','created']);
 expect(rows[0].before_data).toEqual({id:'00000000-0000-0000-0000-000000000002',email:'student@test'});
 expect(rows[1].before_data.name).toBe('Office'); expect(rows[1].after_data.name).toBe('Registrar');
 expect(rows[1].actor_label).toBe('admin@test');
});
it('does not log no-op or rolled-back changes and supports filters and cursors',async()=>{
 await db.exec(`update places set name=name; begin; update places set name='Rollback'; rollback;`);
 expect((await db.query('select * from wayfinder_admin_audit()')).rows).toHaveLength(3);
 const filtered=await db.query<any>("select * from wayfinder_admin_audit(null,'Registrar','places','published')");
 expect(filtered.rows).toHaveLength(1);
 expect((await db.query('select * from wayfinder_admin_audit($1)',[filtered.rows[0].id])).rows).toHaveLength(1);
});
it('denies client changes and non-admin reads',async()=>{
 await db.exec('set role authenticated');
 await expect(db.exec('delete from wayfinder_audit_log')).rejects.toThrow();
 await db.exec("select set_config('test.uid','',false)");
 await expect(db.query('select * from wayfinder_admin_audit()')).rejects.toThrow();
 await db.exec('reset role');
});
