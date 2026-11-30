-- Run in the target SQL Editor as the role that will apply 0013.
-- Every automatic check must pass. Review the REVIEW rows against the runbook.
-- This reads catalogs and session settings only.
begin transaction read only;
set local search_path = pg_catalog;

with objects as (
  select to_regclass('public.places') as places, to_regclass('public.wayfinder_admins') as membership,
         to_regprocedure('auth.uid()') as uid, to_regprocedure('public.is_wayfinder_admin()') as helper,
         to_regprocedure('public.set_wayfinder_place_updated_at()') as timestamp_function
), api_roles as (
  select expected.name, r.oid
  from (values ('anon'), ('authenticated'), ('service_role')) as expected(name)
  left join pg_roles r on r.rolname = expected.name
), place_columns(column_name, data_type, required, default_expression) as (
  values
    ('id', 'text'::regtype, true, null), ('kind', 'text', true, null), ('name', 'text', true, null),
    ('short_name', 'text', false, null), ('room_code', 'text', false, null), ('floor', 'integer', false, null),
    ('parent_id', 'text', false, null), ('lng', 'double precision', false, null), ('lat', 'double precision', false, null),
    ('status', 'text', false, '''unverified''::text'), ('source', 'text', false, null),
    ('verified_by', 'text', false, null), ('verified_at', 'timestamptz', false, null),
    ('description', 'text', false, null), ('photo_url', 'text', false, null),
    ('updated_at', 'timestamptz', true, 'now()'), ('room_label', 'text', false, null),
    ('room_type', 'text', false, null), ('aka', 'text[]', false, null), ('review_note', 'text', false, null)
), references_to_places(table_name, column_name, checks_publication) as (
  values
    ('building_features', 'place_id', true), ('entrances', 'building_id', true),
    ('faculty_directory', 'college_id', false), ('faculty_directory', 'office_id', false),
    ('floor_plan_rooms', 'place_id', false), ('floor_plans', 'building_id', true),
    ('process_steps', 'office_place_id', false), ('room_code_prefixes', 'building_id', true)
), inbound as (
  select e.*, to_regclass(format('public.%I', e.table_name)) as relation
  from references_to_places e
), place_constraints as (
  select c.*, a.attname as column_name
  from objects o join pg_constraint c on c.conrelid = o.places
  join pg_attribute a on a.attrelid = c.conrelid and c.conkey = array[a.attnum]
), checks(area, item, passed, observed) as (
  select 'target', 'database, SQL operator, version',
         current_database() = 'postgres' and current_user = 'postgres'
           and current_setting('server_version_num')::int = 170011,
         jsonb_build_object('database', current_database(), 'role', current_user,
           'version', current_setting('server_version'), 'default_isolation', current_setting('default_transaction_isolation'))
  union all
  select 'target', 'manual deployment baseline',
         to_regclass('supabase_migrations.schema_migrations') is null
           and to_regclass('public.wayfinder_admin_places') is null
           and not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                           where n.nspname = 'public' and p.proname = 'save_wayfinder_place'),
         jsonb_build_object('ledger', to_regclass('supabase_migrations.schema_migrations'),
           'place_view', to_regclass('public.wayfinder_admin_places'),
           'place_rpc_overloads', (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                                   where n.nspname = 'public' and p.proname = 'save_wayfinder_place'))
  union all
  select 'ownership', name, oid is not null and not pg_has_role(oid, current_user, 'MEMBER'),
         jsonb_build_object('role_exists', oid is not null, 'member_of_operator', pg_has_role(oid, current_user, 'MEMBER'))
  from api_roles
  union all
  select 'operator access', 'create in public, resolve auth.uid(), and call membership helper',
         has_schema_privilege(to_regnamespace('public'), 'USAGE') and has_schema_privilege(to_regnamespace('public'), 'CREATE')
           and has_schema_privilege(to_regnamespace('auth'), 'USAGE') and has_function_privilege(uid, 'EXECUTE')
           and has_function_privilege(helper, 'EXECUTE') and has_language_privilege('plpgsql', 'USAGE'),
         jsonb_build_object('public_create', has_schema_privilege(to_regnamespace('public'), 'CREATE'),
           'auth_usage', has_schema_privilege(to_regnamespace('auth'), 'USAGE'), 'uid_execute', has_function_privilege(uid, 'EXECUTE'),
           'helper_execute', has_function_privilege(helper, 'EXECUTE'))
  from objects
  union all
  select 'relation', r.name,
         c.relkind = 'r' and c.relrowsecurity and
           (r.name <> 'places' or (not row_security_active(r.relation) and has_table_privilege(r.relation, 'SELECT')
              and has_table_privilege(r.relation, 'INSERT') and has_table_privilege(r.relation, 'UPDATE'))),
         jsonb_build_object('owner', pg_get_userbyid(c.relowner), 'rls', c.relrowsecurity,
           'force_rls', c.relforcerowsecurity, 'rls_active_for_operator', row_security_active(r.relation), 'acl', c.relacl)
  from objects o cross join lateral (values ('places', o.places), ('wayfinder_admins', o.membership)) r(name, relation)
  left join pg_class c on c.oid = r.relation
  union all
  select 'places column', e.column_name,
         a.atttypid = e.data_type and (not e.required or a.attnotnull)
           and (e.default_expression is null or pg_get_expr(d.adbin, d.adrelid) = e.default_expression),
         jsonb_build_object('type', format_type(a.atttypid, a.atttypmod), 'not_null', a.attnotnull,
           'default', pg_get_expr(d.adbin, d.adrelid))
  from objects o cross join place_columns e
  left join pg_attribute a on a.attrelid = o.places and a.attname = e.column_name and a.attnum > 0 and not a.attisdropped
  left join pg_attrdef d on d.adrelid = o.places and d.adnum = a.attnum
  union all
  select 'places constraint', e.item,
         exists (select 1 from place_constraints c where c.column_name = e.column_name and c.contype = e.constraint_type
                   and c.convalidated and (e.constraint_type <> 'f' or (c.confrelid = o.places and
                     c.confkey = array[(select attnum from pg_attribute where attrelid = o.places and attname = 'id')]))),
         (select jsonb_agg(pg_get_constraintdef(c.oid) order by c.conname) from place_constraints c
            where c.column_name = e.column_name and c.contype = e.constraint_type)
  from objects o cross join (values ('id', 'p', 'primary key'), ('parent_id', 'f', 'parent_id references places.id'),
    ('kind', 'c', 'kind check'), ('status', 'c', 'status check')) e(column_name, constraint_type, item)
  union all
  select 'places constraint', 'unique room code', count(*) > 0,
         jsonb_agg(pg_get_indexdef(i.indexrelid) order by i.indexrelid)
  from objects o join pg_index i on i.indrelid = o.places
  join pg_attribute a on a.attrelid = o.places and a.attname = 'room_code' and i.indkey[0] = a.attnum
  where i.indisunique and i.indisvalid and i.indisready and i.indnkeyatts = 1 and i.indpred is null
  union all
  select 'inbound FK', i.table_name || '.' || i.column_name,
         f.validated_fk and (not i.checks_publication or exists (select 1 from pg_attribute a where a.attrelid = i.relation
           and a.attname = 'status' and a.atttypid = 'text'::regtype and not a.attisdropped)),
         jsonb_build_object('foreign_keys', f.definitions, 'text_status_required', i.checks_publication)
  from objects o cross join inbound i cross join lateral (
    select coalesce(bool_or(c.convalidated), false) as validated_fk,
           jsonb_agg(pg_get_constraintdef(c.oid) order by c.conname) as definitions
    from pg_constraint c
    join pg_attribute a on a.attrelid = i.relation and a.attname = i.column_name and c.conkey = array[a.attnum]
    join pg_attribute id on id.attrelid = o.places and id.attname = 'id' and c.confkey = array[id.attnum]
    where c.conrelid = i.relation and c.confrelid = o.places and c.contype = 'f'
  ) f
  union all
  select 'inbound access', i.table_name,
         not row_security_active(i.relation) and has_table_privilege(i.relation, 'SELECT')
           and has_table_privilege(i.relation, 'MAINTAIN, UPDATE, DELETE, TRUNCATE'),
         jsonb_build_object('owner', pg_get_userbyid(c.relowner), 'rls_active_for_operator', row_security_active(i.relation),
           'select', has_table_privilege(i.relation, 'SELECT'),
           'lock_privilege', has_table_privilege(i.relation, 'MAINTAIN, UPDATE, DELETE, TRUNCATE'))
  from (select distinct table_name, relation from inbound) i left join pg_class c on c.oid = i.relation
  union all
  select 'membership column', e.name, a.atttypid = e.data_type,
         jsonb_build_object('type', format_type(a.atttypid, a.atttypmod), 'not_null', a.attnotnull)
  from objects o cross join (values ('user_id', 'uuid'::regtype), ('is_active', 'boolean'::regtype)) e(name, data_type)
  left join pg_attribute a on a.attrelid = o.membership and a.attname = e.name and a.attnum > 0 and not a.attisdropped
  union all
  select 'helper', 'auth.uid()', p.prorettype = 'uuid'::regtype, to_jsonb(pg_get_functiondef(p.oid))
  from objects o left join pg_proc p on p.oid = o.uid
  union all
  select 'helper', 'is_wayfinder_admin()',
         p.prosecdef and p.provolatile = 's' and p.prorettype = 'boolean'::regtype and 'search_path=""' = any(p.proconfig)
           and not has_function_privilege((select oid from api_roles where name = 'anon'), p.oid, 'EXECUTE')
           and has_function_privilege((select oid from api_roles where name = 'authenticated'), p.oid, 'EXECUTE'),
         jsonb_build_object('owner', pg_get_userbyid(p.proowner), 'acl', p.proacl, 'definition', pg_get_functiondef(p.oid))
  from objects o left join pg_proc p on p.oid = o.helper
  union all
  select 'trigger', 'trg_wayfinder_places_updated_at',
         exists (select 1 from pg_trigger t where t.tgrelid = o.places and t.tgfoid = o.timestamp_function
                   and t.tgname = 'trg_wayfinder_places_updated_at' and not t.tgisinternal
                   and t.tgenabled in ('O', 'A') and t.tgtype = 19 and t.tgqual is null and t.tgattr = ''::int2vector),
         jsonb_build_object('function', pg_get_functiondef(o.timestamp_function),
           'places_triggers', (select jsonb_agg(jsonb_build_object('enabled', t.tgenabled,
             'definition', pg_get_triggerdef(t.oid)) order by t.tgname)
             from pg_trigger t where t.tgrelid = o.places and not t.tgisinternal))
  from objects o
  union all
  select 'compatibility', 'faculty interface present',
         to_regclass('public.wayfinder_admin_faculty') is not null
           and to_regprocedure('public.save_wayfinder_faculty(uuid,text,text,text,text,text,text,text,text)') is not null,
         jsonb_build_object('view', to_regclass('public.wayfinder_admin_faculty'),
           'write_rpc', to_regprocedure('public.save_wayfinder_faculty(uuid,text,text,text,text,text,text,text,text)'))
), manual(item, observed) as (
  select 'operator default grants on relations and functions',
         coalesce(jsonb_agg(jsonb_build_object('scope', coalesce(n.nspname, 'database-wide'),
           'object_type', d.defaclobjtype, 'acl', d.defaclacl) order by n.nspname, d.defaclobjtype), '[]'::jsonb)
  from pg_default_acl d left join pg_namespace n on n.oid = d.defaclnamespace
  where d.defaclrole = (select oid from pg_roles where rolname = current_user)
    and (d.defaclnamespace = 0 or n.nspname = 'public') and d.defaclobjtype in ('r', 'f')
  union all
  select 'PostgREST schema exposure and isolation settings',
         jsonb_build_object('sql_session_db_schemas', current_setting('pgrst.db_schemas', true),
           'stored_overrides', (select jsonb_agg(jsonb_build_object('role', r.rolname, 'setting', config.value)
             order by r.rolname, config.value)
             from pg_db_role_setting s left join pg_roles r on r.oid = s.setrole
             cross join lateral unnest(s.setconfig) as config(value)
             where (s.setdatabase = 0 or s.setdatabase = (select oid from pg_database where datname = current_database()))
               and split_part(config.value, '=', 1) in ('pgrst.db_schemas', 'default_transaction_isolation')))
  union all
  select 'actual kind/status checks, helper bodies, and additional triggers',
         to_jsonb('Compare the definitions above with 0010 and the reviewed live schema. Confirm active membership behavior through the Data API.'::text)
)
select area, item, case when passed is true then 'PASS' else 'FAIL' end as result, observed from checks
union all
select 'manual review', item, 'REVIEW', observed from manual
order by area, item;

rollback;
