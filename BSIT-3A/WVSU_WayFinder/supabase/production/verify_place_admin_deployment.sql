-- Save the output before deployment, then compare the "baseline" rows after
-- deployment and after a rollback. "interface" rows must be ABSENT before
-- deployment and after rollback, and PASS after deploying 0013.
-- This reads catalogs only, including metadata for timetable tables.
begin transaction read only;
set local search_path = pg_catalog;

with baseline_relations(schema_name, relation_name) as (
  values ('public', 'places'), ('public', 'wayfinder_admins'), ('public', 'building_features'),
    ('public', 'entrances'), ('public', 'faculty_directory'), ('public', 'floor_plan_rooms'),
    ('public', 'floor_plans'), ('public', 'process_steps'), ('public', 'room_code_prefixes'),
    ('public', 'wayfinder_admin_faculty'), ('public', 'class_sessions'), ('public', 'schedule_uploads'),
    ('storage', 'objects')
), baseline_routines(signature) as (
  values ('auth.uid()'), ('public.is_wayfinder_admin()'), ('public.set_wayfinder_place_updated_at()'),
    ('public.save_wayfinder_faculty(uuid,text,text,text,text,text,text,text,text)'),
    ('public.import_student_timetable(uuid,uuid,text,jsonb)'), ('public.set_timetable_professor(uuid,uuid[],text)')
), endpoints as (
  select to_regclass('public.wayfinder_admin_places') as view_id,
    to_regprocedure('public.save_wayfinder_place(text,jsonb,timestamptz)') as rpc_id,
    (select oid from pg_roles where rolname = 'authenticated') as authenticated,
    (select oid from pg_roles where rolname = current_user) as operator
), unexpected_rpc_names as (
  select count(*) as overloads
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'save_wayfinder_place'
), interface(item, present, passed, observed) as (
  select 'wayfinder_admin_places', c.oid is not null,
         c.relkind = 'v' and c.relowner = e.operator
           and c.reloptions @> array['security_barrier=true', 'security_invoker=false']
           and has_table_privilege(e.authenticated, c.oid, 'SELECT')
           and not has_any_column_privilege(e.authenticated, c.oid, 'INSERT, UPDATE, REFERENCES')
           and not has_table_privilege(e.authenticated, c.oid, 'DELETE, TRUNCATE, TRIGGER, MAINTAIN')
           and not exists (
             select 1 from (values ('anon'), ('service_role')) r(role_name)
             where has_any_column_privilege(r.role_name, c.oid, 'SELECT, INSERT, UPDATE, REFERENCES')
                or has_table_privilege(r.role_name, c.oid, 'DELETE, TRUNCATE, TRIGGER, MAINTAIN'))
           and not exists (
             select 1 from aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) g
             where g.grantee <> c.relowner and
               (g.grantee is distinct from e.authenticated or g.privilege_type <> 'SELECT' or g.is_grantable))
           and not exists (select 1 from pg_attribute a where a.attrelid = c.oid and a.attacl is not null),
         jsonb_build_object('owner', pg_get_userbyid(c.relowner), 'options', c.reloptions, 'acl', c.relacl,
           'definition', case when c.relkind = 'v' then pg_get_viewdef(c.oid, true) end)
  from endpoints e left join pg_class c on c.oid = e.view_id
  union all
  select 'save_wayfinder_place', names.overloads <> 0,
         names.overloads = 1 and p.proowner = e.operator and p.prosecdef
           and p.prorettype = 'text'::regtype
           and p.proargnames = array['p_id', 'p_values', 'p_expected_updated_at']
           and p.proconfig @> array['search_path=""', 'lock_timeout=5s', 'row_security=off']
           and has_function_privilege(e.authenticated, p.oid, 'EXECUTE')
           and not has_function_privilege('anon', p.oid, 'EXECUTE')
           and not has_function_privilege('service_role', p.oid, 'EXECUTE')
           and not exists (
             select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) g
             where g.grantee <> p.proowner and (g.grantee is distinct from e.authenticated or g.is_grantable)),
         jsonb_build_object('name_matches', names.overloads, 'owner', pg_get_userbyid(p.proowner),
           'settings', p.proconfig, 'security_definer', p.prosecdef, 'acl', p.proacl,
           'definition_fingerprint', md5(pg_get_functiondef(p.oid)))
  from endpoints e cross join unexpected_rpc_names names left join pg_proc p on p.oid = e.rpc_id
), baseline(item, observed) as (
  select r.schema_name || '.' || r.relation_name,
         jsonb_build_object('exists', c.oid is not null, 'owner', pg_get_userbyid(c.relowner), 'acl', c.relacl,
           'rls', c.relrowsecurity, 'force_rls', c.relforcerowsecurity,
           'view_definition', case when c.relkind = 'v' then pg_get_viewdef(c.oid, true) end,
           'column_acls', (select jsonb_object_agg(a.attname, a.attacl) from pg_attribute a
             where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped and a.attacl is not null),
           'policies', (select jsonb_agg(to_jsonb(p) order by p.policyname) from pg_policies p
             where p.schemaname = r.schema_name and p.tablename = r.relation_name),
           'triggers', (select jsonb_agg(jsonb_build_object('enabled', t.tgenabled,
             'definition', pg_get_triggerdef(t.oid)) order by t.tgname)
             from pg_trigger t where t.tgrelid = c.oid and not t.tgisinternal))
  from baseline_relations r left join pg_class c on c.oid = to_regclass(format('%I.%I', r.schema_name, r.relation_name))
  union all
  select r.signature, jsonb_build_object('exists', p.oid is not null, 'owner', pg_get_userbyid(p.proowner),
           'acl', p.proacl, 'definition_fingerprint', md5(pg_get_functiondef(p.oid)))
  from baseline_routines r left join pg_proc p on p.oid = to_regprocedure(r.signature)
)
select 'interface' as area, item,
       case when not present then 'ABSENT' when passed is true then 'PASS' else 'FAIL' end as result, observed
from interface
union all
select 'baseline', item, 'COMPARE', observed from baseline
order by area, item;

rollback;
