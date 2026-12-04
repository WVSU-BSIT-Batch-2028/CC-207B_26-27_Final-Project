-- WVSU WayFinder: complete Admin CRUD RPCs, verification provenance fixes, direct-write hardening,
-- missing FK indexes, and RLS initialization plan optimizations.

begin;
set local search_path = pg_catalog;
set local lock_timeout = '5s';

-- 1. Place deletion RPC (refuses locations still referenced by children, faculty, processes, or blueprints).
create function public.delete_wayfinder_place(
  p_id text
) returns text
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
set row_security = off
as $$
declare
  actor uuid := auth.uid();
  existing public.places%rowtype;
  deleted_id text;
begin
  if actor is null or public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;

  if p_id is null or p_id !~ '[^[:space:]]' then
    raise invalid_parameter_value using message = 'A place ID is required.';
  end if;

  if current_setting('transaction_isolation') <> 'read committed' then
    raise feature_not_supported using message = 'Place deletion requires the default read committed transaction isolation.';
  end if;

  lock table public.places in share row exclusive mode;
  lock table public.building_features, public.entrances, public.faculty_directory, public.floor_plan_rooms,
    public.floor_plans, public.process_steps, public.room_code_prefixes in share mode;

  if public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;

  select p.* into existing from public.places p where p.id = p_id;
  if not found then
    raise no_data_found using message = 'Location not found. Refresh the directory and try again.';
  end if;

  if exists (select 1 from public.places child where child.parent_id = p_id) then
    raise invalid_parameter_value using message = 'Remove or reassign locations inside this place before deleting it, or archive it instead.';
  end if;

  if exists (select 1 from public.faculty_directory f where f.college_id = p_id or f.office_id = p_id) then
    raise invalid_parameter_value using message = 'Remove or reassign faculty profiles linked to this location before deleting it, or archive it instead.';
  end if;

  if exists (select 1 from public.process_steps s where s.office_place_id = p_id) then
    raise invalid_parameter_value using message = 'Unlink or archive process guides using this office before deleting it, or archive it instead.';
  end if;

  if exists (select 1 from public.floor_plans f where f.building_id = p_id)
     or exists (select 1 from public.floor_plan_rooms r where r.place_id = p_id)
     or exists (select 1 from public.entrances e where e.building_id = p_id)
     or exists (select 1 from public.building_features b where b.place_id = p_id)
     or exists (select 1 from public.room_code_prefixes pfx where pfx.building_id = p_id) then
    raise invalid_parameter_value using message = 'Remove or reassign linked floor plans, entrances, map polygons, or room-code prefixes before deleting this location, or archive it instead.';
  end if;

  delete from public.places as p where p.id = p_id returning p.id into deleted_id;
  if deleted_id is distinct from p_id then
    raise sqlstate 'PT409' using message = 'The location deletion could not be confirmed.';
  end if;
  return deleted_id;
end;
$$;

revoke all on function public.delete_wayfinder_place(text) from public, anon, authenticated, service_role;
grant execute on function public.delete_wayfinder_place(text) to authenticated;

-- 2. Administrator role assignment RPC (prevents self-demotion and removing the last active administrator).
create function public.wayfinder_admin_set_user_role(
  p_user_id uuid,
  p_is_admin boolean
) returns boolean
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
as $$
declare
  desired boolean := coalesce(p_is_admin, false);
begin
  if not public.is_wayfinder_admin() then
    raise exception 'WayFinder administrator access required.' using errcode = '42501';
  end if;

  if p_user_id is null then
    raise exception 'User ID is required.' using errcode = '22023';
  end if;

  if not exists (select 1 from auth.users as u where u.id = p_user_id) then
    raise exception 'Account not found.' using errcode = 'P0002';
  end if;

  lock table public.wayfinder_admins in share row exclusive mode;

  if not desired and p_user_id = auth.uid() then
    raise exception 'You cannot remove administrator access from the account you are currently signed in with.' using errcode = 'P0001';
  end if;

  if not desired and exists (
    select 1 from public.wayfinder_admins as a where a.user_id = p_user_id and a.is_active = true
  ) and (
    select count(*) from public.wayfinder_admins as a where a.is_active = true
  ) <= 1 then
    raise exception 'Cannot revoke the last active WayFinder administrator.' using errcode = 'P0001';
  end if;

  insert into public.wayfinder_admins as a (user_id, is_active)
  values (p_user_id, desired)
  on conflict (user_id) do update set is_active = excluded.is_active;

  return desired;
end;
$$;

revoke all on function public.wayfinder_admin_set_user_role(uuid, boolean) from public, anon, authenticated, service_role;
grant execute on function public.wayfinder_admin_set_user_role(uuid, boolean) to authenticated;

-- 3. Harden account deletion concurrency and purge user schedule files in Storage.
create or replace function public.wayfinder_admin_delete_user(
  p_user_id uuid
) returns uuid
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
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

  lock table public.wayfinder_admins in share row exclusive mode;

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

  if to_regclass('storage.objects') is not null then
    execute 'delete from storage.objects where bucket_id = ''schedule-images'' and (storage.foldername(name))[1] = $1'
      using p_user_id::text;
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

-- 4. Draft process deletion RPC (published/previously-published guides must be archived instead).
create function public.wayfinder_admin_delete_process(
  p_id text
) returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  existing public.processes%rowtype;
  deleted_id text;
begin
  if actor is null or public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;

  if p_id is null or p_id !~ '^[a-zA-Z0-9_-]+$' then
    raise invalid_parameter_value using message = 'Invalid process ID.';
  end if;

  perform pg_advisory_xact_lock(hashtext(p_id));

  select p.* into existing from public.processes as p where p.id = p_id for update;
  if not found then
    raise no_data_found using message = 'Process guide not found. Refresh the list and try again.';
  end if;

  if existing.published_once or existing.is_published then
    raise invalid_parameter_value using message = 'Published process guides cannot be deleted because student progress may reference them. Archive the guide instead.';
  end if;

  delete from public.process_steps where process_id = p_id;
  delete from public.process_requirements where process_id = p_id;
  delete from public.processes where id = p_id returning id into deleted_id;

  return deleted_id;
end;
$$;

revoke all on function public.wayfinder_admin_delete_process(text) from public, anon, authenticated, service_role;
grant execute on function public.wayfinder_admin_delete_process(text) to authenticated;

-- 5. Re-stamp verified_by and verified_at on any material faculty edit, and validate inputs explicitly.
create or replace function public.save_wayfinder_faculty(
  p_id uuid, p_full_name text, p_position_title text, p_college_id text, p_office_id text,
  p_official_email text, p_office_hours text, p_status text, p_source text
) returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  existing public.faculty_directory%rowtype;
  verifier text;
  verified_time timestamptz;
  material_change boolean := true;
  saved_id uuid;
begin
  if actor is null or public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;

  if p_full_name is null or p_full_name !~ '[^[:space:]]' then
    raise invalid_parameter_value using message = 'Enter the faculty member''s full name.';
  end if;

  if p_status is null or p_status not in ('demo', 'unverified', 'verified') then
    raise invalid_parameter_value using message = 'Choose a supported faculty status.';
  end if;

  if p_id is not null then
    select f.* into existing from public.faculty_directory f where f.id = p_id for update;
    if not found then
      raise no_data_found using message = 'Faculty record not found. Refresh the directory and try again.';
    end if;
    material_change := row(
      p_full_name, p_position_title, p_college_id, p_office_id, p_official_email, p_office_hours, p_source
    ) is distinct from row(
      existing.full_name, existing.position_title, existing.college_id, existing.office_id,
      existing.official_email, existing.office_hours, existing.source
    );
  end if;

  if p_status = 'verified' and (p_source is null or p_source !~ '[^[:space:]]') then
    raise invalid_parameter_value using message = 'Add an information source before publishing this faculty record.';
  end if;

  if p_id is not null and p_status = 'verified' and existing.status = 'verified'
     and not material_change
     and existing.verified_by is not null and existing.verified_by ~ '[^[:space:]]'
     and existing.verified_at is not null then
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

-- 6. Enforce https:// scheme for photo_url in save_wayfinder_place.
create or replace function public.save_wayfinder_place(
  p_id text, p_values jsonb, p_expected_updated_at timestamptz
) returns text
language plpgsql
security definer
set search_path = ''
set lock_timeout = '5s'
set row_security = off
as $$
declare
  actor uuid := auth.uid();
  previous public.places%rowtype;
  proposed public.places%rowtype;
  parent_kind text;
  parent_status text;
  creating boolean := p_expected_updated_at is null;
  needs_verification boolean;
  material_change boolean;
  kind_changed boolean;
  withdrawing_building boolean;
  saved_id text;
  saved_updated_at timestamptz;
begin
  if actor is null or public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;

  if p_id is null or p_id !~ '[^[:space:]]' or jsonb_typeof(p_values) is distinct from 'object' then
    raise invalid_parameter_value using message = 'A place ID and an object containing editable fields are required.';
  end if;
  if exists (
    select 1 from jsonb_each(p_values) as field(key, value)
    where case
      when key in ('floor', 'lng', 'lat') then jsonb_typeof(value) not in ('number', 'null')
      when key in ('kind', 'name', 'short_name', 'room_code', 'parent_id', 'status',
                   'source', 'description', 'photo_url') then jsonb_typeof(value) not in ('string', 'null')
      else true
    end
  ) then
    raise invalid_parameter_value using message = 'The place contains an unsupported field or value type.';
  end if;

  if current_setting('transaction_isolation') <> 'read committed' then
    raise feature_not_supported using message = 'Place saves require the default read committed transaction isolation.';
  end if;
  lock table public.places in share row exclusive mode;
  if public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;

  select p.* into previous from public.places p where p.id = p_id;
  if creating and found then
    raise unique_violation using message = 'A place already exists with this ID. Refresh the directory and try again.';
  elsif not creating and (not found or previous.updated_at is distinct from p_expected_updated_at) then
    raise sqlstate 'PT409' using message = 'This place changed or was removed. Refresh the directory and reopen the editor.';
  end if;

  begin
    proposed := jsonb_populate_record(previous, p_values);
  exception when invalid_text_representation or numeric_value_out_of_range then
    raise invalid_parameter_value using message = 'Enter a whole-number floor and valid numeric coordinates.';
  end;
  if creating and not (p_values ? 'status') then
    proposed.status := 'unverified';
  end if;

  if proposed.kind is null or proposed.kind not in ('building', 'room', 'office', 'college', 'unit', 'landmark')
     or proposed.status is null or proposed.status not in ('verified', 'unverified', 'demo', 'archived') then
    raise invalid_parameter_value using message = 'Choose a supported kind and publication status.';
  end if;
  if proposed.name is null or proposed.name !~ '[^[:space:]]' then
    raise invalid_parameter_value using message = 'Enter a location name.';
  end if;
  if proposed.photo_url is not null and (
    proposed.photo_url !~ '[^[:space:]]' or proposed.photo_url !~* '^https://[^[:space:]]+$'
  ) then
    raise invalid_parameter_value using message = 'Card photo URL must begin with https://.';
  end if;
  if proposed.room_code is not null and proposed.room_code is distinct from previous.room_code then
    proposed.room_code := regexp_replace(upper(proposed.room_code collate "C"), '[^A-Z0-9]', '', 'g');
    if proposed.room_code = '' then
      raise invalid_parameter_value using message = 'Enter a room code containing letters or numbers, or clear the field.';
    end if;
    if exists (select 1 from public.places p where p.room_code = proposed.room_code and p.id <> p_id) then
      raise unique_violation using message = 'This room code is already used by another place.';
    end if;
  end if;

  material_change := row(proposed.kind, proposed.name, proposed.short_name, proposed.room_code, proposed.floor,
      proposed.parent_id, proposed.lng, proposed.lat, proposed.source, proposed.description, proposed.photo_url)
    is distinct from row(previous.kind, previous.name, previous.short_name, previous.room_code, previous.floor,
      previous.parent_id, previous.lng, previous.lat, previous.source, previous.description, previous.photo_url);
  needs_verification := proposed.status = 'verified' and (
    previous.status is distinct from 'verified' or material_change
    or previous.verified_by is null or previous.verified_by !~ '[^[:space:]]' or previous.verified_at is null
  );

  if (creating or needs_verification or proposed.lat is distinct from previous.lat or proposed.lng is distinct from previous.lng)
     and ((proposed.lat is null) <> (proposed.lng is null)
          or proposed.lat not between -90 and 90 or proposed.lng not between -180 and 180) then
    raise invalid_parameter_value using message = 'Provide both latitude and longitude in range, or leave both blank.';
  end if;
  if creating or (needs_verification and proposed.kind in ('room', 'office', 'college', 'unit'))
     or proposed.parent_id is distinct from previous.parent_id
     or proposed.kind is distinct from previous.kind then
    if proposed.parent_id = p_id then
      raise invalid_parameter_value using message = 'A place cannot be its own parent.';
    end if;
    if proposed.parent_id is not null then
      select p.kind, p.status into parent_kind, parent_status from public.places p where p.id = proposed.parent_id;
      if not found then
        raise invalid_parameter_value using message = 'The selected parent place does not exist.';
      end if;
      if exists (
        with recursive ancestors(id, parent_id) as (
          select p.id, p.parent_id from public.places p where p.id = proposed.parent_id
          union
          select p.id, p.parent_id from public.places p join ancestors a on p.id = a.parent_id
        )
        select 1 from ancestors where id = p_id
      ) then
        raise invalid_parameter_value using message = 'This parent would create a cycle.';
      end if;
    end if;
    if proposed.kind in ('room', 'office') and parent_kind is distinct from 'building' then
      raise invalid_parameter_value using message = 'Rooms and offices require a building parent.';
    end if;
    if needs_verification and proposed.kind in ('room', 'office') and parent_status is distinct from 'verified' then
      raise invalid_parameter_value using message = 'Publish the parent building before verifying this room or office.';
    end if;
    if proposed.parent_id is not null
       and (proposed.kind in ('building', 'landmark')
            or (proposed.kind in ('college', 'unit') and parent_kind not in ('building', 'college', 'unit'))) then
      raise invalid_parameter_value using message = 'This kind of place cannot use the selected parent.';
    end if;
  end if;

  kind_changed := not creating and proposed.kind is distinct from previous.kind;
  withdrawing_building := previous.kind is not distinct from 'building' and previous.status is not distinct from 'verified'
    and proposed.status <> 'verified';

  if kind_changed then
    lock table public.building_features, public.entrances, public.faculty_directory, public.floor_plan_rooms,
      public.floor_plans, public.process_steps, public.room_code_prefixes in share mode;
  elsif withdrawing_building then
    lock table public.building_features, public.entrances, public.floor_plans, public.room_code_prefixes in share mode;
  end if;
  if (kind_changed or withdrawing_building) and public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;

  if withdrawing_building and (
    exists (select 1 from public.places p where p.parent_id = p_id and p.kind in ('room', 'office') and p.status = 'verified')
    or exists (select 1 from public.building_features f where f.place_id = p_id and f.status = 'verified')
    or exists (select 1 from public.entrances e where e.building_id = p_id and e.status = 'verified')
    or exists (select 1 from public.floor_plans f where f.building_id = p_id and f.status = 'verified')
    or exists (select 1 from public.room_code_prefixes r where r.building_id = p_id and r.status = 'verified')
  ) then
    raise invalid_parameter_value using message = 'Resolve the verified rooms, offices, floor plans, entrances, map features, and room-code prefixes linked to this building before unpublishing it.';
  end if;

  if kind_changed and exists (
    select 1 from public.places child where child.parent_id = p_id
      and ((child.kind in ('room', 'office') and previous.kind = 'building' and proposed.kind <> 'building')
           or (child.kind in ('college', 'unit') and previous.kind in ('building', 'college', 'unit')
               and proposed.kind not in ('building', 'college', 'unit')))
  ) then
    raise invalid_parameter_value using message = 'This kind change would invalidate the parent of another place.';
  end if;
  if kind_changed and (
    (previous.kind in ('college', 'unit') and proposed.kind not in ('college', 'unit')
      and exists (select 1 from public.faculty_directory f where f.college_id = p_id))
    or (previous.kind in ('room', 'office') and proposed.kind not in ('room', 'office') and (
      exists (select 1 from public.faculty_directory f where f.office_id = p_id)
      or exists (select 1 from public.floor_plan_rooms f where f.place_id = p_id)
      or exists (select 1 from public.process_steps s where s.office_place_id = p_id)
    ))
    or (previous.kind = 'building' and proposed.kind <> 'building' and (
      exists (select 1 from public.floor_plans f where f.building_id = p_id)
      or exists (select 1 from public.room_code_prefixes r where r.building_id = p_id)
    ))
    or (previous.kind in ('building', 'landmark') and proposed.kind not in ('building', 'landmark') and (
      exists (select 1 from public.entrances e where e.building_id = p_id)
      or exists (select 1 from public.building_features f where f.place_id = p_id)
    ))
  ) then
    raise invalid_parameter_value using message = 'This kind change would invalidate a linked faculty, process, floor plan, or map record. Review its references first.';
  end if;

  if proposed.status <> 'verified' then
    proposed.verified_by := null;
    proposed.verified_at := null;
  else
    if proposed.source is null or proposed.source !~ '[^[:space:]]' then
      raise invalid_parameter_value using message = 'Add an information source before publishing this place.';
    end if;
    if needs_verification then
      if not (p_values ? 'status') then
        raise invalid_parameter_value using message = 'Review the changes and explicitly save as published, or choose Needs review.';
      end if;
      proposed.verified_by := actor::text;
      proposed.verified_at := clock_timestamp();
    end if;
  end if;

  if creating then
    insert into public.places (
      id, kind, name, short_name, room_code, floor, parent_id, lng, lat, status,
      source, description, photo_url, verified_by, verified_at
    ) values (
      p_id, proposed.kind, proposed.name, proposed.short_name, proposed.room_code, proposed.floor,
      proposed.parent_id, proposed.lng, proposed.lat, proposed.status, proposed.source, proposed.description,
      proposed.photo_url, proposed.verified_by, proposed.verified_at
    ) returning id into saved_id;
  elsif material_change or proposed.status is distinct from previous.status
        or proposed.verified_by is distinct from previous.verified_by
        or proposed.verified_at is distinct from previous.verified_at then
    update public.places set kind = proposed.kind, name = proposed.name, short_name = proposed.short_name,
      room_code = proposed.room_code, floor = proposed.floor, parent_id = proposed.parent_id, lng = proposed.lng,
      lat = proposed.lat, status = proposed.status, source = proposed.source, description = proposed.description,
      photo_url = proposed.photo_url, verified_by = proposed.verified_by, verified_at = proposed.verified_at
    where id = p_id returning id, updated_at into saved_id, saved_updated_at;
    if saved_updated_at is not distinct from previous.updated_at then
      raise sqlstate 'PT409' using message = 'The place update timestamp did not advance. Retry in a new request.';
    end if;
  else
    return previous.id;
  end if;
  if saved_id is distinct from p_id then
    raise sqlstate 'PT409' using message = 'The saved place ID could not be confirmed.';
  end if;
  return saved_id;
end;
$$;

-- 7. Never return NULL email strings in wayfinder_admin_list_users.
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
      coalesce(u.email, '')::text,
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

-- 8. Direct write lock-down + view security_invoker + RLS policy consolidation & performance.
alter view public.wayfinder_admin_places set (security_invoker = true);

revoke insert, update, delete, truncate, references, trigger
  on public.places, public.faculty_directory, public.processes
  from public, anon, authenticated;

drop policy if exists "wayfinder admins can insert places" on public.places;
drop policy if exists "wayfinder admins can update places" on public.places;
drop policy if exists "wayfinder public can read verified places" on public.places;
drop policy if exists "public read verified places" on public.places;
drop policy if exists "wayfinder admins can read all places" on public.places;
create policy "anon read verified places" on public.places
  for select to anon using (status = 'verified');
create policy "authenticated read places" on public.places
  for select to authenticated using (status = 'verified' or (select public.is_wayfinder_admin()));

drop policy if exists "wayfinder admins can insert faculty" on public.faculty_directory;
drop policy if exists "wayfinder admins can update faculty" on public.faculty_directory;
drop policy if exists "wayfinder admins can read faculty" on public.faculty_directory;
drop policy if exists "wayfinder admins can read all faculty" on public.faculty_directory;
drop policy if exists "wayfinder public can read verified faculty" on public.faculty_directory;
drop policy if exists "public read verified faculty" on public.faculty_directory;
create policy "public read verified faculty" on public.faculty_directory
  for select to anon, authenticated using (status = 'verified');

-- Fix auth_rls_initplan warnings via scalar subselects.
drop policy if exists "wayfinder admins can read own membership" on public.wayfinder_admins;
create policy "wayfinder admins can read own membership" on public.wayfinder_admins
  for select to authenticated using (user_id = (select auth.uid()));

drop policy if exists "own uploads" on public.schedule_uploads;
create policy "own uploads" on public.schedule_uploads
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

drop policy if exists "own classes" on public.class_sessions;
create policy "own classes" on public.class_sessions
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (
    user_id = (select auth.uid()) and
    (upload_id is null or exists (
      select 1 from public.schedule_uploads as upload
      where upload.id = class_sessions.upload_id and upload.user_id = (select auth.uid())
    ))
  );

do $$
begin
  if to_regclass('public.profiles') is not null then
    execute 'drop policy if exists "own profile read" on public.profiles';
    execute 'create policy "own profile read" on public.profiles for select to authenticated using (id = (select auth.uid()))';
    execute 'drop policy if exists "own profile insert" on public.profiles';
    execute 'create policy "own profile insert" on public.profiles for insert to authenticated with check (id = (select auth.uid()))';
    execute 'drop policy if exists "own profile update" on public.profiles';
    execute 'create policy "own profile update" on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()))';
  end if;
end;
$$;

-- 9. Covering indexes for foreign keys reported by Supabase performance advisors.
create index if not exists class_sessions_room_place_id_idx on public.class_sessions(room_place_id);
create index if not exists class_sessions_upload_id_idx on public.class_sessions(upload_id);
create index if not exists entrances_building_id_idx on public.entrances(building_id);
create index if not exists entrances_node_id_idx on public.entrances(node_id);
create index if not exists floor_plans_building_id_idx on public.floor_plans(building_id);
create index if not exists process_steps_office_place_id_idx on public.process_steps(office_place_id);
create index if not exists room_code_prefixes_building_id_idx on public.room_code_prefixes(building_id);
create index if not exists schedule_uploads_user_id_idx on public.schedule_uploads(user_id);
create index if not exists walk_edges_from_node_idx on public.walk_edges(from_node);
create index if not exists walk_edges_to_node_idx on public.walk_edges(to_node);

notify pgrst, 'reload schema';
commit;
