-- Review and rehearse on a restored copy before running on the existing project.
-- This patch uses the existing faculty_directory table, policies, membership and role helper.
begin;
set local lock_timeout = '5s';
lock table public.faculty_directory, public.wayfinder_admins in share row exclusive mode;

do $$
declare
  faculty_table regclass := 'public.faculty_directory'::regclass;
  total integer;
  published integer;
  drafts integer;
  grants jsonb;
begin
  if current_user <> 'postgres' or row_security_active(faculty_table) then
    raise exception 'Run from the postgres role with owner-level access to faculty_directory.';
  end if;
  if not (select relrowsecurity from pg_class where oid = faculty_table) then
    raise exception 'Expected RLS to be enabled on faculty_directory.';
  end if;
  if to_regclass('public.faculty') is not null or to_regclass('public.wayfinder_admin_faculty') is not null
     or to_regprocedure('public.save_wayfinder_faculty(uuid,text,text,text,text,text,text,text,text)') is not null then
    raise exception 'An unexpected faculty table, admin view, or save function already exists. Review the live schema.';
  end if;
  if not has_function_privilege('authenticated', 'public.is_wayfinder_admin()', 'EXECUTE')
     or has_function_privilege('anon', 'public.is_wayfinder_admin()', 'EXECUTE') then
    raise exception 'The grants on the existing administrator helper differ from the inspected grants.';
  end if;

  -- An older owner-rights API view or function could bypass the table's new protections.
  if exists (
    with recursive related(oid) as (
      select faculty_table::oid
      union
      select r.ev_class from related base
      join pg_depend d on d.refobjid = base.oid and d.refclassid = 'pg_class'::regclass
      join pg_rewrite r on r.oid = d.objid and d.classid = 'pg_rewrite'::regclass
    )
    select 1 from related
    where oid <> faculty_table
      and (has_any_column_privilege('anon', oid, 'SELECT') or has_any_column_privilege('authenticated', oid, 'SELECT'))
  ) or exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prosecdef and p.prosrc ilike '%faculty_directory%'
      and (has_function_privilege('anon', p.oid, 'EXECUTE') or has_function_privilege('authenticated', p.oid, 'EXECUTE'))
  ) then
    raise exception 'An additional faculty view or function has browser access. Review it before proceeding.';
  end if;

  if (select count(*) from pg_constraint where conrelid = faculty_table and convalidated
      and conname in ('faculty_pkey', 'faculty_college_id_fkey', 'faculty_office_id_fkey',
                     'faculty_full_name_check', 'faculty_status_check', 'faculty_verified_requires_source')) <> 6
     or exists (select 1 from pg_trigger where tgrelid = faculty_table and not tgisinternal) then
    raise exception 'Faculty constraints or triggers differ from the inspected schema.';
  end if;

  select count(*), count(*) filter (where status = 'verified'), count(*) filter (where status = 'unverified')
    into total, published, drafts from public.faculty_directory;
  if (total, published, drafts) is distinct from (407, 406, 1) then
    raise exception 'Faculty counts differ from the reviewed 407/406/1 baseline.';
  end if;
  if (select count(*) from public.wayfinder_admins) <> 1
     or not exists (select 1 from public.wayfinder_admins a join auth.users u on u.id = a.user_id) then
    raise exception 'The reviewed membership must still be present and reference an existing Auth user.';
  end if;

  perform set_config('wayfinder.faculty_before',
    (select md5(jsonb_agg(to_jsonb(f) order by f.id)::text) from public.faculty_directory f), true);
  perform set_config('wayfinder.membership_before',
    (select md5(jsonb_agg(to_jsonb(a) order by a.user_id)::text) from public.wayfinder_admins a), true);

  -- Save the grants this patch can change so rollback can reconstruct them exactly.
  with affected_grants as (
    select acl.grantor, role.rolname, acl.privilege_type, acl.is_grantable, null::name as column_name
    from pg_class c cross join lateral aclexplode(c.relacl) acl
    join pg_roles role on role.oid = acl.grantee
    where c.oid = faculty_table and role.rolname in ('anon', 'authenticated')
      and acl.privilege_type in ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'TRIGGER')
    union all
    select acl.grantor, role.rolname, acl.privilege_type, acl.is_grantable, a.attname
    from pg_attribute a cross join lateral aclexplode(a.attacl) acl
    join pg_roles role on role.oid = acl.grantee
    where a.attrelid = faculty_table and a.attnum > 0 and not a.attisdropped
      and role.rolname in ('anon', 'authenticated') and acl.privilege_type in ('SELECT', 'INSERT', 'UPDATE')
  )
  select coalesce(jsonb_agg(to_jsonb(g)), '[]') into grants from affected_grants g;
  if exists (select 1 from jsonb_array_elements(grants) g
             where (g->>'grantor')::oid <> (select oid from pg_roles where rolname = current_user)) then
    raise exception 'An affected grant belongs to a different grantor. Review the ACL before proceeding.';
  end if;
  perform set_config('wayfinder.faculty_grants_before', grants::text, true);
end;
$$;

-- Revoke browser roles' broad grants, leaving service_role and existing permissive policies intact.
revoke select, insert, update, delete, truncate, trigger on public.faculty_directory from anon, authenticated;
revoke select (id, full_name, position_title, college_id, office_id, official_email, office_hours, status, source, verified_by, verified_at),
       insert (id, full_name, position_title, college_id, office_id, official_email, office_hours, status, source, verified_by, verified_at),
       update (id, full_name, position_title, college_id, office_id, official_email, office_hours, status, source, verified_by, verified_at)
  on public.faculty_directory from anon, authenticated;
grant select (id, full_name, position_title, college_id, office_id, official_email, office_hours, status)
  on public.faculty_directory to anon, authenticated;

-- The direct table endpoint is public-facing even with a signed-in administrator's token.
create policy "wayfinder faculty verified API reads" on public.faculty_directory as restrictive
  for select to anon, authenticated using (status = 'verified');

create view public.wayfinder_admin_faculty with (security_barrier = true) as
select f.id, f.full_name, f.position_title, f.college_id, f.office_id, f.official_email, f.office_hours,
  f.status, f.source, f.verified_by, f.verified_at,
  c.name as college_name, c.short_name as college_short_name,
  o.name as office_name, o.floor as office_floor, b.name as office_building_name
from public.faculty_directory f
left join public.places c on c.id = f.college_id
left join public.places o on o.id = f.office_id
left join public.places b on b.id = o.parent_id
where public.is_wayfinder_admin();

revoke all on public.wayfinder_admin_faculty from public, anon, authenticated, service_role;
grant select on public.wayfinder_admin_faculty to authenticated;

-- Only this authenticated RPC can write through the browser API. The UUID is never reassigned.
create function public.save_wayfinder_faculty(
  p_id uuid, p_full_name text, p_position_title text, p_college_id text, p_office_id text,
  p_official_email text, p_office_hours text, p_status text, p_source text
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  existing public.faculty_directory%rowtype;
  verifier text;
  verified_time timestamptz;
  saved_id uuid;
begin
  if actor is null or public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;

  if p_id is not null then
    select f.* into existing from public.faculty_directory f where f.id = p_id for update;
    if not found then
      raise no_data_found using message = 'Faculty record not found. Refresh the directory and try again.';
    end if;
  end if;

  if p_id is not null and p_status = existing.status
     and (p_status <> 'verified' or p_source is not distinct from existing.source) then
    verifier := existing.verified_by;
    verified_time := existing.verified_at;
  elsif p_status = 'verified' then
    verifier := actor::text;
    verified_time := statement_timestamp();
  end if;

  if p_id is null then
    insert into public.faculty_directory (
      full_name, position_title, college_id, office_id, official_email, office_hours,
      status, source, verified_by, verified_at
    ) values (
      p_full_name, p_position_title, p_college_id, p_office_id, p_official_email, p_office_hours,
      p_status, p_source, verifier, verified_time
    ) returning id into saved_id;
  else
    update public.faculty_directory set
      full_name = p_full_name, position_title = p_position_title, college_id = p_college_id,
      office_id = p_office_id, official_email = p_official_email, office_hours = p_office_hours,
      status = p_status, source = p_source, verified_by = verifier, verified_at = verified_time
    where id = p_id returning id into saved_id;
  end if;
  return saved_id;
end;
$$;

revoke all on function public.save_wayfinder_faculty(uuid, text, text, text, text, text, text, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.save_wayfinder_faculty(uuid, text, text, text, text, text, text, text, text)
  to authenticated;

do $$
declare
  browser_role text;
begin
  foreach browser_role in array array['anon', 'authenticated'] loop
    if has_table_privilege(browser_role, 'public.faculty_directory', 'INSERT, UPDATE, DELETE, TRUNCATE, TRIGGER')
       or has_any_column_privilege(browser_role, 'public.faculty_directory', 'INSERT, UPDATE')
       or exists (select 1 from unnest(array['source', 'verified_by', 'verified_at']) as private(column_name)
                  where has_column_privilege(browser_role, 'public.faculty_directory', private.column_name, 'SELECT')) then
      raise exception 'Unexpected effective faculty privileges for %. Check PUBLIC or inherited grants.', browser_role;
    end if;
  end loop;

  if current_setting('wayfinder.faculty_before') is distinct from
      (select md5(jsonb_agg(to_jsonb(f) order by f.id)::text) from public.faculty_directory f)
     or current_setting('wayfinder.membership_before') is distinct from
      (select md5(jsonb_agg(to_jsonb(a) order by a.user_id)::text) from public.wayfinder_admins a) then
    raise exception 'Faculty rows or administrator membership changed during the patch.';
  end if;

  execute format('comment on policy %I on public.faculty_directory is %L',
    'wayfinder faculty verified API reads', jsonb_build_object(
      'patch', 'faculty_directory_compatibility_v1',
      'original_grants', current_setting('wayfinder.faculty_grants_before')::jsonb)::text);
end;
$$;

notify pgrst, 'reload schema';
commit;
