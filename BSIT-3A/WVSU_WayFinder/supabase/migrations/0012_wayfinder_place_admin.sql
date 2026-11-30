-- Canonical Stage C.1 SQL for fresh installs and manually configured projects.
-- See docs/admin-place-deployment.md before applying it to an existing project.
begin;
set local search_path = pg_catalog;
set local lock_timeout = '5s';

do $$
declare
  places_table regclass := to_regclass('public.places');
  membership_table regclass := to_regclass('public.wayfinder_admins');
  admin_helper regprocedure := to_regprocedure('public.is_wayfinder_admin()');
  place_trigger regprocedure := to_regprocedure('public.set_wayfinder_place_updated_at()');
  reference record;
  reference_table regclass;
begin
  if places_table is null or membership_table is null
     or to_regprocedure('auth.uid()') is null then
    raise exception 'Expected places, wayfinder_admins, and auth.uid() to exist.';
  end if;

  -- Check the actual FK columns, independently of constraint names in manual installs.
  for reference in select * from (values
    ('building_features', 'place_id', true), ('entrances', 'building_id', true),
    ('faculty_directory', 'college_id', false), ('faculty_directory', 'office_id', false),
    ('floor_plan_rooms', 'place_id', false), ('floor_plans', 'building_id', true),
    ('process_steps', 'office_place_id', false), ('room_code_prefixes', 'building_id', true)
  ) as expected(table_name, column_name, checks_publication) loop
    reference_table := to_regclass(format('public.%I', reference.table_name));
    if not exists (
      select 1 from pg_constraint c
      join pg_attribute a on a.attrelid = c.conrelid and a.attname = reference.column_name
      join pg_attribute id on id.attrelid = c.confrelid and id.attname = 'id'
      where c.conrelid = reference_table and c.confrelid = places_table and c.contype = 'f'
        and c.convalidated and c.conkey = array[a.attnum] and c.confkey = array[id.attnum]
    ) or (reference.checks_publication and not exists (
      select 1 from pg_attribute a where a.attrelid = reference_table
        and a.attname = 'status' and a.atttypid = 'text'::regtype and not a.attisdropped
    )) then
      raise exception 'Unexpected places reference or status schema on public.%.%.',
        reference.table_name, reference.column_name;
    end if;
    if row_security_active(reference_table) or not has_table_privilege(reference_table, 'SELECT')
       or not has_table_privilege(reference_table, 'MAINTAIN, UPDATE, DELETE, TRUNCATE') then
      raise exception 'The migration role must be able to read all rows and lock public.%.', reference.table_name;
    end if;
  end loop;

  if row_security_active(places_table)
     or (select count(*) from pg_class where oid in (places_table, membership_table)
           and relkind = 'r' and relrowsecurity) <> 2 then
    raise exception 'Apply with owner-level access to the RLS-enabled places table and existing membership schema.';
  end if;
  if pg_has_role('anon', current_user, 'MEMBER') or pg_has_role('authenticated', current_user, 'MEMBER')
     or pg_has_role('service_role', current_user, 'MEMBER') then
    raise exception 'The Stage C.1 view and RPC must be owned by a role outside the API roles and their memberships.';
  end if;

  if exists (
    select 1
    from (values
      ('id', 'text'::regtype, true), ('kind', 'text', true), ('name', 'text', true),
      ('short_name', 'text', false), ('room_code', 'text', false), ('floor', 'integer', false),
      ('parent_id', 'text', false), ('lng', 'double precision', false), ('lat', 'double precision', false),
      ('status', 'text', false), ('source', 'text', false), ('verified_by', 'text', false),
      ('verified_at', 'timestamptz', false), ('description', 'text', false), ('photo_url', 'text', false),
      ('updated_at', 'timestamptz', true), ('room_label', 'text', false), ('room_type', 'text', false),
      ('aka', 'text[]', false), ('review_note', 'text', false)
    ) as expected(column_name, data_type, required)
    left join pg_attribute a on a.attrelid = places_table and a.attname = expected.column_name
      and a.attnum > 0 and not a.attisdropped
    where a.atttypid is distinct from expected.data_type::oid or (expected.required and not a.attnotnull)
  ) or not exists (
    select 1 from pg_attrdef d
    join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
    where d.adrelid = places_table and a.attname = 'updated_at' and pg_get_expr(d.adbin, d.adrelid) = 'now()'
  ) or not exists (
    select 1 from pg_attrdef d
    join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
    where d.adrelid = places_table and a.attname = 'status'
      and pg_get_expr(d.adbin, d.adrelid) = '''unverified''::text'
  ) then
    raise exception 'The places columns or required defaults differ from the expected schema.';
  end if;

  if not exists (
    select 1 from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attname = 'id'
    where c.conrelid = places_table and c.contype = 'p' and c.convalidated and c.conkey = array[a.attnum]
  ) or not exists (
    select 1 from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attname = 'room_code'
    where i.indrelid = places_table and i.indisunique and i.indisvalid and i.indisready
      and i.indnkeyatts = 1 and i.indkey[0] = a.attnum and i.indpred is null
  ) or not exists (
    select 1 from pg_constraint c
    join pg_attribute parent on parent.attrelid = c.conrelid and parent.attname = 'parent_id'
    join pg_attribute id on id.attrelid = c.confrelid and id.attname = 'id'
    where c.conrelid = places_table and c.confrelid = places_table and c.contype = 'f'
      and c.convalidated and c.conkey = array[parent.attnum] and c.confkey = array[id.attnum]
  ) or (
    select count(distinct a.attname) from pg_constraint c
    join pg_attribute a on a.attrelid = c.conrelid and c.conkey = array[a.attnum]
    where c.conrelid = places_table and c.contype = 'c' and c.convalidated
      and a.attname in ('kind', 'status')
  ) <> 2 then
    raise exception 'Expected the existing place primary key, unique room code, parent FK, and kind/status checks.';
  end if;

  if (select count(*) from pg_attribute a where a.attrelid = membership_table and a.attnum > 0
        and not a.attisdropped and ((a.attname = 'user_id' and a.atttypid = 'uuid'::regtype)
                                   or (a.attname = 'is_active' and a.atttypid = 'boolean'::regtype))) <> 2
     or not exists (select 1 from pg_proc where oid = 'auth.uid()'::regprocedure and prorettype = 'uuid'::regtype)
     or admin_helper is null or not exists (
    select 1 from pg_proc p where p.oid = admin_helper and p.prosecdef
      and p.provolatile = 's' and p.prorettype = 'boolean'::regtype
      and 'search_path=""' = any(p.proconfig)
  ) or has_function_privilege('anon', admin_helper, 'EXECUTE')
     or not has_function_privilege('authenticated', admin_helper, 'EXECUTE') then
    raise exception 'Expected the existing guarded is_wayfinder_admin() function and its browser grants.';
  end if;

  -- tgtype 19 is a row-level BEFORE UPDATE trigger.
  if not exists (
    select 1 from pg_trigger t where t.tgrelid = places_table and t.tgfoid = place_trigger
      and t.tgname = 'trg_wayfinder_places_updated_at' and not t.tgisinternal
      and t.tgenabled in ('O', 'A') and t.tgtype = 19 and t.tgqual is null and t.tgattr = ''::int2vector
  ) then
    raise exception 'Expected the existing places updated_at trigger to run on every update.';
  end if;

  if to_regclass('public.wayfinder_admin_places') is not null
     or exists (
       select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public' and p.proname = 'save_wayfinder_place'
     ) then
    raise exception 'The Stage C.1 place interface already exists. Review before applying.';
  end if;
end;
$$;

create view public.wayfinder_admin_places with (security_barrier = true, security_invoker = false) as
select p.id, p.kind, p.name, p.short_name, p.room_code, p.floor, p.parent_id,
  p.lng, p.lat, p.status, p.source, p.description, p.photo_url, p.updated_at, p.verified_by, p.verified_at
from public.places p
where (select auth.uid()) is not null and (select public.is_wayfinder_admin());

revoke all on public.wayfinder_admin_places from public, anon, authenticated, service_role;
grant select on public.wayfinder_admin_places to authenticated;

create function public.save_wayfinder_place(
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

  -- Use a fresh snapshot after serializing writes, including edits to other rows in a parent chain.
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
    -- A missing key keeps the existing value. A JSON null clears a nullable field.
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

  -- Hold these references stable until the places update commits. Ordinary edits need only the places lock.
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

revoke all on function public.save_wayfinder_place(text, jsonb, timestamptz)
  from public, anon, authenticated, service_role;
grant execute on function public.save_wayfinder_place(text, jsonb, timestamptz) to authenticated;

do $$
begin
  if exists (
    select 1 from (values ('anon'), ('service_role')) as caller(role_name)
    where has_any_column_privilege(role_name, 'public.wayfinder_admin_places', 'SELECT, INSERT, UPDATE, REFERENCES')
       or has_table_privilege(role_name, 'public.wayfinder_admin_places', 'DELETE, TRUNCATE, TRIGGER')
       or has_function_privilege(role_name, 'public.save_wayfinder_place(text,jsonb,timestamptz)', 'EXECUTE')
  )
     or has_any_column_privilege('authenticated', 'public.wayfinder_admin_places', 'INSERT, UPDATE')
     or has_table_privilege('authenticated', 'public.wayfinder_admin_places', 'DELETE, TRUNCATE, TRIGGER') then
    raise exception 'Inherited privileges prevent the new place interface from enforcing its intended grants.';
  end if;
end;
$$;

notify pgrst, 'reload schema';
commit;
