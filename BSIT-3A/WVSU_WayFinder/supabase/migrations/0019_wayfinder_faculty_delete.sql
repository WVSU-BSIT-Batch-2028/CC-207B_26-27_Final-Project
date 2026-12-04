-- WVSU WayFinder: allow active administrators to delete faculty records from Admin -> Faculty.
-- Requires 0002 (faculty_directory) and 0010 (is_wayfinder_admin).

create or replace function public.delete_wayfinder_faculty(
  p_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  deleted_id uuid;
begin
  if actor is null or public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;

  if p_id is null then
    raise exception 'Faculty record ID is required.' using errcode = '22023';
  end if;

  delete from public.faculty_directory as f
  where f.id = p_id
  returning f.id into deleted_id;

  if deleted_id is null then
    raise no_data_found using message = 'Faculty record not found. Refresh the directory and try again.';
  end if;

  return deleted_id;
end;
$$;

revoke all on function public.delete_wayfinder_faculty(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.delete_wayfinder_faculty(uuid)
  to authenticated;
