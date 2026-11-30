-- Run this entire read-only inspection as the SQL Editor operator.
-- Compare the results with migrations 0003_schedule.sql and 0012_student_timetable.sql.
-- The only application metadata row read here is the schedule-images bucket configuration.
begin transaction read only;

with relations(schema_name, relation_name, oid) as (
  values
    ('public', 'class_sessions', to_regclass('public.class_sessions')),
    ('public', 'schedule_uploads', to_regclass('public.schedule_uploads')),
    ('storage', 'objects', to_regclass('storage.objects'))
), routines(signature, oid) as (
  values
    ('import_student_timetable(uuid,uuid,text,jsonb)',
     to_regprocedure('public.import_student_timetable(uuid,uuid,text,jsonb)')),
    ('set_timetable_professor(uuid,uuid[],text)',
     to_regprocedure('public.set_timetable_professor(uuid,uuid[],text)'))
), browser_roles(role_name) as (
  values ('anon'), ('authenticated')
)
select 'bucket' as area, 'schedule-images' as object, coalesce((
  select jsonb_build_object('name', name, 'public', public, 'file_size_limit', file_size_limit,
                            'allowed_mime_types', allowed_mime_types)
  from storage.buckets where id = 'schedule-images'
), 'null'::jsonb) as details
union all
select 'relation', schema_name || '.' || relation_name,
       jsonb_build_object('exists', c.oid is not null, 'owner', pg_get_userbyid(c.relowner),
                          'rls', c.relrowsecurity, 'forced_rls', c.relforcerowsecurity, 'acl', c.relacl)
from relations r left join pg_class c on c.oid = r.oid
union all
select 'columns', relation_name,
       coalesce(jsonb_agg(jsonb_build_object('name', a.attname, 'type', format_type(a.atttypid, a.atttypmod),
                  'not_null', a.attnotnull, 'default', pg_get_expr(d.adbin, d.adrelid)) order by a.attnum)
                filter (where a.attname is not null), '[]'::jsonb)
from relations r
left join pg_attribute a on a.attrelid = r.oid and a.attnum > 0 and not a.attisdropped
left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
where schema_name = 'public'
group by relation_name
union all
select 'constraints', relation_name,
       coalesce(jsonb_agg(jsonb_build_object('name', c.conname, 'validated', c.convalidated,
                  'definition', pg_get_constraintdef(c.oid)) order by c.conname)
                filter (where c.oid is not null), '[]'::jsonb)
from relations r left join pg_constraint c on c.conrelid = r.oid
where schema_name = 'public'
group by relation_name
union all
select 'indexes', relation_name,
       coalesce(jsonb_agg(pg_get_indexdef(i.indexrelid) order by pg_get_indexdef(i.indexrelid))
                filter (where i.indisvalid), '[]'::jsonb)
from relations r left join pg_index i on i.indrelid = r.oid
where schema_name = 'public'
group by relation_name
union all
select 'policies', schema_name || '.' || relation_name,
       coalesce(jsonb_agg(to_jsonb(p) order by p.policyname) filter (where p.policyname is not null), '[]'::jsonb)
from relations r left join pg_policies p on p.schemaname = r.schema_name and p.tablename = r.relation_name
group by schema_name, relation_name
union all
select 'effective privileges', schema_name || '.' || relation_name || ' / ' || role_name,
       jsonb_build_object(
         'schema_usage', has_schema_privilege(role_name, schema_name, 'USAGE'),
         'role_bypasses_rls', (select rolbypassrls or rolsuper from pg_roles where rolname = role_name),
         'inherits_owner', pg_has_role(role_name, c.relowner, 'USAGE'),
         'select', has_table_privilege(role_name, r.oid, 'SELECT'),
         'insert', has_table_privilege(role_name, r.oid, 'INSERT'),
         'update', has_table_privilege(role_name, r.oid, 'UPDATE'),
         'delete', has_table_privilege(role_name, r.oid, 'DELETE'),
         'truncate', has_table_privilege(role_name, r.oid, 'TRUNCATE'),
         'any_select_column', has_any_column_privilege(role_name, r.oid, 'SELECT'),
         'any_insert_column', has_any_column_privilege(role_name, r.oid, 'INSERT'),
         'any_update_column', has_any_column_privilege(role_name, r.oid, 'UPDATE'))
from relations r cross join browser_roles left join pg_class c on c.oid = r.oid
union all
select 'routine', signature,
       jsonb_build_object('exists', p.oid is not null, 'owner', pg_get_userbyid(p.proowner),
                          'security_definer', p.prosecdef, 'settings', p.proconfig, 'acl', p.proacl,
                          'anon_execute', has_function_privilege('anon', p.oid, 'EXECUTE'),
                          'authenticated_execute', has_function_privilege('authenticated', p.oid, 'EXECUTE'),
                          'definition', pg_get_functiondef(p.oid))
from routines r left join pg_proc p on p.oid = r.oid
order by area, object;

rollback;
