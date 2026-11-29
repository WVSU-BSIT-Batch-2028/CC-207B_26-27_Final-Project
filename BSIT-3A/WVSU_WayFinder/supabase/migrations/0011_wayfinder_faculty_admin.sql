begin;

-- Fresh installations only. Existing projects use the reviewed production patch.
create policy "wayfinder admins can read faculty"
  on public.faculty_directory for select to authenticated using (public.is_wayfinder_admin());
create policy "wayfinder admins can insert faculty"
  on public.faculty_directory for insert to authenticated with check (public.is_wayfinder_admin());
create policy "wayfinder admins can update faculty"
  on public.faculty_directory for update to authenticated
  using (public.is_wayfinder_admin()) with check (public.is_wayfinder_admin());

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

commit;
