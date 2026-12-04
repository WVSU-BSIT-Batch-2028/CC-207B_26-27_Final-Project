-- Read-only admin access to the process guides already stored by migration 0004.
-- Uses the active administrator membership check from migration 0010.
begin;

create or replace function public.wayfinder_admin_list_processes(
  p_limit integer default 500,
  p_after_id text default null
)
returns table (
  id text,
  name text,
  summary text,
  before_you_start text,
  source text,
  status text,
  is_published boolean,
  requirements jsonb,
  steps jsonb
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;

  return query
    select p.id, p.name, p.summary, p.before_you_start, p.source, p.status, p.is_published,
      coalesce((
        select jsonb_agg(jsonb_build_object('position', r.position, 'kind', r.kind, 'text', r.text) order by r.position)
        from public.process_requirements r
        where r.process_id = p.id
      ), '[]'::jsonb),
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'position', s.position, 'title', s.title, 'action', s.action, 'office_place_id', s.office_place_id
        ) order by s.position)
        from public.process_steps s
        where s.process_id = p.id
      ), '[]'::jsonb)
    from public.processes p
    where p_after_id is null or p.id > p_after_id
    order by p.id
    limit least(greatest(coalesce(p_limit, 500), 1), 500);
end;
$$;

revoke all on function public.wayfinder_admin_list_processes(integer, text) from public, anon, authenticated, service_role;
grant execute on function public.wayfinder_admin_list_processes(integer, text) to authenticated;

notify pgrst, 'reload schema';
commit;
