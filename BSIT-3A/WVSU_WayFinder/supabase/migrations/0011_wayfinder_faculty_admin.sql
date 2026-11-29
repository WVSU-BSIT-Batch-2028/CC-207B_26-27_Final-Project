begin;

-- Keep existing department values and UUIDs. Dashboard edits and public reads share this table.
alter table public.faculty add column if not exists department text;
alter table public.faculty add column if not exists position_title text;
alter table public.faculty enable row level security;

grant select (department, position_title) on public.faculty to anon, authenticated;
grant insert (full_name, position_title, college_id, office_id, official_email, office_hours, status, source),
      update (full_name, position_title, college_id, office_id, official_email, office_hours, status, source)
  on public.faculty to authenticated;

create policy "wayfinder admins can read faculty"
  on public.faculty for select to authenticated using (public.is_wayfinder_admin());
create policy "wayfinder admins can insert faculty"
  on public.faculty for insert to authenticated with check (public.is_wayfinder_admin());
create policy "wayfinder admins can update faculty"
  on public.faculty for update to authenticated
  using (public.is_wayfinder_admin()) with check (public.is_wayfinder_admin());

-- Compute publication audit fields from the authenticated request. Database imports retain their own provenance.
create function public.set_wayfinder_faculty_verification()
returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user = 'authenticated' then
    if new.status = 'verified' then
      new.verified_by := auth.uid()::text;
      new.verified_at := now();
    else
      new.verified_by := null;
      new.verified_at := null;
    end if;
  end if;
  return new;
end;
$$;

create trigger trg_wayfinder_faculty_verification
before insert or update on public.faculty
for each row execute function public.set_wayfinder_faculty_verification();

-- Explicit projections keep private review columns out of the public API. The views run with
-- owner privileges and apply their own filters even if the caller has broader table access.
create view public.wayfinder_faculty with (security_barrier = true) as
select f.id, f.full_name, f.department, f.position_title, f.official_email, f.office_hours,
  c.name as college_name, c.short_name as college_code,
  o.id as office_id, o.name as office_name, o.floor as office_floor, o.lng as office_lng, o.lat as office_lat,
  b.id as office_parent_id, b.name as office_parent_name, b.lng as office_parent_lng, b.lat as office_parent_lat
from public.faculty f
left join public.places c on c.id = f.college_id and c.status = 'verified' and c.kind in ('college', 'unit')
left join public.places o on o.id = f.office_id and o.status = 'verified' and o.kind in ('office', 'room')
left join public.places b on b.id = o.parent_id and b.status = 'verified' and b.kind = 'building'
where f.status = 'verified';

create view public.wayfinder_admin_faculty with (security_barrier = true) as
select f.id, f.full_name, f.position_title, f.college_id, f.office_id, f.official_email, f.office_hours,
  f.status, f.source, f.verified_by, f.verified_at,
  c.name as college_name, c.short_name as college_short_name,
  o.name as office_name, o.floor as office_floor, b.name as office_building_name
from public.faculty f
left join public.places c on c.id = f.college_id
left join public.places o on o.id = f.office_id
left join public.places b on b.id = o.parent_id
where public.is_wayfinder_admin();

revoke all on public.wayfinder_faculty, public.wayfinder_admin_faculty from public, anon, authenticated;
grant select on public.wayfinder_faculty to anon, authenticated;
grant select on public.wayfinder_admin_faculty to authenticated;

commit;
