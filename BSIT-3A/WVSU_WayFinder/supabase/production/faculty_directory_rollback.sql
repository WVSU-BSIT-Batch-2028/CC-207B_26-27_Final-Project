-- Review before use. This restores the prior ACL, including its original metadata visibility.
begin;
set local lock_timeout = '5s';
lock table public.faculty_directory in share row exclusive mode;

do $$
declare
  snapshot jsonb;
  grant_entry jsonb;
  privilege text;
  grantee text;
  column_name text;
begin
  if current_user <> 'postgres' then
    raise exception 'Run rollback from the postgres role.';
  end if;
  select obj_description(oid, 'pg_policy')::jsonb into snapshot from pg_policy
  where polrelid = 'public.faculty_directory'::regclass and polname = 'wayfinder faculty verified API reads';
  if snapshot->>'patch' is distinct from 'faculty_directory_compatibility_v1'
     or jsonb_typeof(snapshot->'original_grants') is distinct from 'array' then
    raise exception 'The original faculty grant snapshot is missing. Use the reviewed pre-change ACL export.';
  end if;

  revoke select (id, full_name, position_title, college_id, office_id, official_email, office_hours, status)
    on public.faculty_directory from anon, authenticated;

  for grant_entry in select value from jsonb_array_elements(snapshot->'original_grants') loop
    privilege := grant_entry->>'privilege_type';
    grantee := grant_entry->>'rolname';
    column_name := grant_entry->>'column_name';
    if grantee not in ('anon', 'authenticated')
       or privilege not in ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'TRIGGER')
       or (column_name is not null and privilege not in ('SELECT', 'INSERT', 'UPDATE')) then
      raise exception 'Invalid entry in the original faculty grant snapshot.';
    end if;
    execute format('grant %s%s on public.faculty_directory to %I%s', privilege,
      case when column_name is null then '' else format(' (%I)', column_name) end,
      grantee, case when (grant_entry->>'is_grantable')::boolean then ' with grant option' else '' end);
  end loop;
end;
$$;

drop function public.save_wayfinder_faculty(uuid, text, text, text, text, text, text, text, text);
drop view public.wayfinder_admin_faculty;
drop policy "wayfinder faculty verified API reads" on public.faculty_directory;

notify pgrst, 'reload schema';
commit;
