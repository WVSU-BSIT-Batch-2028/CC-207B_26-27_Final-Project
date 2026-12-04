-- WVSU WayFinder: allow active administrators to delete an Auth account from Admin -> Users.
-- Requires 0010 (wayfinder_admins and is_wayfinder_admin) and Supabase Auth's auth.users.

create or replace function public.wayfinder_admin_delete_user(
  p_user_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  deleted_id uuid;
begin
  if not public.is_wayfinder_admin() then
    raise exception 'WayFinder administrator access required.' using errcode = '42501';
  end if;

  if p_user_id is null then
    raise exception 'User ID is required.' using errcode = '22023';
  end if;

  if p_user_id = auth.uid() then
    raise exception 'You cannot delete the administrator account you are currently signed in with.' using errcode = 'P0001';
  end if;

  if exists (
    select 1
    from public.wayfinder_admins as a
    where a.user_id = p_user_id
      and a.is_active = true
  ) and (
    select count(*)
    from public.wayfinder_admins as a
    where a.is_active = true
  ) <= 1 then
    raise exception 'Cannot delete the last active WayFinder administrator.' using errcode = 'P0001';
  end if;

  delete from auth.users as u
  where u.id = p_user_id
  returning u.id into deleted_id;

  if deleted_id is null then
    raise exception 'Account not found.' using errcode = 'P0002';
  end if;

  return deleted_id;
end;
$$;

revoke all on function public.wayfinder_admin_delete_user(uuid) from public;
revoke all on function public.wayfinder_admin_delete_user(uuid) from anon;
grant execute on function public.wayfinder_admin_delete_user(uuid) to authenticated;
