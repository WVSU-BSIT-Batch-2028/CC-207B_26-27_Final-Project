-- Administrator read-only user directory.
-- Requires 0010 (wayfinder_admins and is_wayfinder_admin) and Supabase Auth's auth.users.
-- Returns explicit columns only. Raw user metadata is never returned, because it can hold student profile data.

create or replace function public.wayfinder_admin_list_users(
  p_search text default null,
  p_limit integer default 500,
  p_after_id uuid default null
)
returns table (
  id uuid,
  email text,
  created_at timestamp with time zone,
  last_sign_in_at timestamp with time zone,
  email_confirmed_at timestamp with time zone,
  provider text,
  is_admin boolean,
  is_active boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_wayfinder_admin() then
    raise exception 'Only an active wayfinder administrator can view users.' using errcode = '42501';
  end if;

  return query
    select
      u.id,
      u.email::text,
      u.created_at,
      u.last_sign_in_at,
      u.email_confirmed_at,
      coalesce(u.raw_app_meta_data ->> 'provider', 'email')::text as provider,
      (a.user_id is not null) as is_admin,
      coalesce(a.is_active, false) as is_active
    from auth.users as u
    left join public.wayfinder_admins as a on a.user_id = u.id
    where (p_after_id is null or u.id > p_after_id)
      and (
        nullif(p_search, '') is null
        or strpos(lower(coalesce(u.email, '')), lower(p_search)) > 0
      )
    order by u.id
    limit least(greatest(coalesce(p_limit, 500), 1), 500);
end;
$$;

revoke all on function public.wayfinder_admin_list_users(text, integer, uuid) from public, anon;
grant execute on function public.wayfinder_admin_list_users(text, integer, uuid) to authenticated;
