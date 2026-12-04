begin;
-- Refuse cascades and SET NULL side effects when permanently removing records.
create function public.wayfinder_assert_unreferenced(p_table regclass,p_key text) returns void
language plpgsql security definer set search_path='' as $$
declare c record; found_ref boolean;
begin
 for c in select conrelid::regclass as child,ca.attname as child_col,pa.attname as parent_col from pg_constraint k
 join pg_attribute ca on ca.attrelid=k.conrelid and ca.attnum=k.conkey[1]
 join pg_attribute pa on pa.attrelid=k.confrelid and pa.attnum=k.confkey[1]
 where k.contype='f' and k.confrelid=p_table loop
 execute format('select exists(select 1 from %s where %I::text=$1)',c.child,c.child_col) into found_ref using p_key;
 if found_ref then raise exception 'This record is referenced by %. Remove or reassign those links first; no records were deleted.',c.child; end if;
 end loop;
end; $$;
revoke all on function public.wayfinder_assert_unreferenced(regclass,text) from public,anon,authenticated,service_role;
create function public.wayfinder_admin_delete_place(p_id text,p_updated_at timestamptz) returns text
language plpgsql security definer set search_path='' as $$
declare current_row public.places;
begin
 if public.is_wayfinder_admin() is not true then raise insufficient_privilege using message='Active administrator access required.'; end if;
 select * into current_row from public.places where id=p_id for update;
 if not found then raise exception 'Location no longer exists.'; end if;
 if current_row.updated_at is distinct from p_updated_at then raise exception 'Location changed. Refresh before deleting.'; end if;
 perform public.wayfinder_assert_unreferenced('public.places',p_id);
 delete from public.places where id=p_id;
 return p_id;
end; $$;
revoke all on function public.wayfinder_admin_delete_place(text,timestamptz) from public,anon,authenticated,service_role;
grant execute on function public.wayfinder_admin_delete_place(text,timestamptz) to authenticated;
create function public.wayfinder_admin_set_role(p_user_id uuid,p_active boolean) returns uuid
language plpgsql security definer set search_path='' as $$
begin
 lock table public.wayfinder_admins in share row exclusive mode;
 if public.is_wayfinder_admin() is not true then raise insufficient_privilege using message='Active administrator access required.'; end if;
 if p_active is null then raise exception 'Choose an administrator role.'; end if;
 if p_user_id=auth.uid() then raise exception 'You cannot change your own administrator access.'; end if;
 perform 1 from auth.users where id=p_user_id for update;
 if not found then raise exception 'Account not found.'; end if;
 if not p_active and exists(select 1 from public.wayfinder_admins where user_id=p_user_id and is_active)
 and (select count(*) from public.wayfinder_admins where is_active)<=1 then raise exception 'Cannot revoke the last active administrator.'; end if;
 insert into public.wayfinder_admins(user_id,is_active) values(p_user_id,p_active)
 on conflict(user_id) do update set is_active=excluded.is_active;
 return p_user_id;
end; $$;
revoke all on function public.wayfinder_admin_set_role(uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function public.wayfinder_admin_set_role(uuid,boolean) to authenticated;

alter table public.building_features add column geometry jsonb;
alter table public.building_features add constraint building_geometry_type check(geometry is null or (geometry->>'type'='Polygon' and jsonb_typeof(geometry->'coordinates')='array'));
create function public.wayfinder_map_key(p_table text) returns text language plpgsql immutable set search_path='' as $$
begin
 if p_table not in ('floor_plans','floor_plan_rooms','building_features','walk_nodes','walk_edges','entrances','room_code_prefixes') or p_table is null then raise exception 'Unsupported map table.'; end if;
 return case p_table when 'building_features' then 'feature_id' when 'room_code_prefixes' then 'prefix' else 'id' end;
end; $$;
revoke all on function public.wayfinder_map_key(text) from public,anon,authenticated,service_role;
create function public.wayfinder_admin_map_list(p_table text,p_after text default null) returns setof jsonb
language plpgsql stable security definer set search_path='' as $$
declare pk text;
begin
 if public.is_wayfinder_admin() is not true then raise insufficient_privilege using message='Active administrator access required.'; end if;
 pk:=public.wayfinder_map_key(p_table);
 return query execute format('select to_jsonb(t) from public.%I t where ($1 is null or %I::text>$1) order by %I::text limit 500',p_table,pk,pk) using p_after;
end; $$;
create function public.wayfinder_admin_map_save(p_table text,p_key text,p_before jsonb,p_values jsonb,p_delete boolean default false) returns text
language plpgsql security definer set search_path='' as $$
declare pk text; current_row jsonb; cols text; vals text; assignments text; v jsonb; point jsonb; ring jsonb; ref text;
begin
 if public.is_wayfinder_admin() is not true then raise insufficient_privilege using message='Active administrator access required.'; end if;
 pk:=public.wayfinder_map_key(p_table);
 perform pg_advisory_xact_lock(hashtext(p_table||':'||p_key));
 execute format('select to_jsonb(t) from public.%I t where %I::text=$1 for update',p_table,pk) into current_row using p_key;
 if current_row is distinct from p_before then raise exception 'Record changed. Refresh before saving.'; end if;
 if p_delete then
  if current_row is null then raise exception 'Record not found.'; end if;
  perform public.wayfinder_assert_unreferenced(format('public.%I',p_table)::regclass,p_key);
  execute format('delete from public.%I where %I::text=$1',p_table,pk) using p_key;
  return p_key;
 end if;
 if p_values is null or jsonb_typeof(p_values)<>'object' or nullif(trim(p_key),'') is null then raise exception 'Record values and ID are required.'; end if;
 v:=coalesce(current_row,'{}'::jsonb)||p_values||jsonb_build_object(pk,p_key);
 if v ? 'lng' and ((v->>'lng')::float8 not between -180 and 180 or (v->>'lat')::float8 not between -90 and 90) then raise exception 'Invalid longitude or latitude.'; end if;
 if p_table in ('floor_plans','entrances','room_code_prefixes') and nullif(v->>'building_id','') is not null then
  if not exists(select 1 from public.places where id=v->>'building_id' and kind='building' and (v->>'status'<>'verified' or status='verified')) then raise exception 'Select a building; publishing requires a verified building.'; end if;
 end if;
 if p_table='floor_plans' and v->>'image_url' !~ '^(https?://|/)' then raise exception 'Use an image URL or a root-relative image path.'; end if;
 if p_table='building_features' then
  if not exists(select 1 from public.places where id=v->>'place_id' and kind='building' and (v->>'status'<>'verified' or status='verified')) then raise exception 'Select a valid building.'; end if;
  if v->'geometry' is not null and v->'geometry'<>'null'::jsonb then
   ring:=v->'geometry'->'coordinates'->0;
   if jsonb_typeof(ring) is distinct from 'array' or jsonb_array_length(ring)<4 or ring->0 is distinct from ring->(jsonb_array_length(ring)-1) then raise exception 'Draw a closed polygon with at least three vertices.'; end if;
   for point in select value from jsonb_array_elements(ring) loop
    if jsonb_array_length(point)<>2 or jsonb_typeof(point->0) is distinct from 'number' or jsonb_typeof(point->1) is distinct from 'number' or (point->>0)::float8 not between -180 and 180 or (point->>1)::float8 not between -90 and 90 then raise exception 'Invalid polygon coordinate.'; end if;
   end loop;
  end if;
 end if;
 if p_table='walk_edges' then
  if v->>'from_node'=v->>'to_node' then raise exception 'Choose two different nodes.'; end if;
  if v->>'status'='verified' and ((select count(*) from public.walk_nodes where id in (v->>'from_node',v->>'to_node') and status='verified')<>2 or nullif(trim(v->>'pedestrian_evidence'),'') is null or coalesce(v->>'pedestrian_access','unknown')='unknown') then raise exception 'Verified edges need two verified nodes, access and survey evidence.'; end if;
 end if;
 if p_table='floor_plan_rooms' then
  if not exists(select 1 from public.floor_plans f join public.places p on p.parent_id=f.building_id where f.id=v->>'floor_plan_id' and p.id=v->>'place_id' and p.kind in ('room','office') and (v->>'status'<>'verified' or (p.status='verified' and f.status='verified'))) then raise exception 'Select a room and a floor plan in the same building.'; end if;
  if v->>'shape'='rect' and ((v->>'x')::float8+(v->>'w')::float8>1 or (v->>'y')::float8+(v->>'h')::float8>1) then raise exception 'Room rectangle must stay inside the plan.'; end if;
  if v->>'shape'='polygon' then
   if jsonb_typeof(v->'points') is distinct from 'array' or jsonb_array_length(v->'points')<3 then raise exception 'Draw at least three room vertices.'; end if;
   for point in select value from jsonb_array_elements(v->'points') loop
    if jsonb_array_length(point)<>2 or jsonb_typeof(point->0) is distinct from 'number' or jsonb_typeof(point->1) is distinct from 'number' or (point->>0)::float8 not between 0 and 1 or (point->>1)::float8 not between 0 and 1 then raise exception 'Room polygon must stay inside the plan.'; end if;
   end loop;
  end if;
 end if;
 if p_table='entrances' and v->>'status'='verified' and nullif(v->>'node_id','') is not null and not exists(select 1 from public.walk_nodes where id=v->>'node_id' and status='verified') then raise exception 'Choose a verified walking node.'; end if;
 select string_agg(format('%I',a.attname),','),string_agg(format('r.%I',a.attname),','),string_agg(format('%I=excluded.%I',a.attname,a.attname),',') into cols,vals,assignments
 from pg_attribute a where a.attrelid=format('public.%I',p_table)::regclass and a.attnum>0 and not a.attisdropped and v ? a.attname;
 execute format('insert into public.%I (%s) select %s from jsonb_populate_record(null::public.%I,$1) r on conflict(%I) do update set %s',p_table,cols,vals,p_table,pk,assignments) using v;
 return p_key;
end; $$;
revoke all on function public.wayfinder_admin_map_list(text,text),public.wayfinder_admin_map_save(text,text,jsonb,jsonb,boolean) from public,anon,authenticated,service_role;
grant execute on function public.wayfinder_admin_map_list(text,text),public.wayfinder_admin_map_save(text,text,jsonb,jsonb,boolean) to authenticated;
do $$ declare t text; begin
 foreach t in array array['floor_plans','floor_plan_rooms','building_features','walk_nodes','walk_edges','entrances','room_code_prefixes'] loop
 execute format('create trigger wayfinder_audit after insert or update or delete on public.%I for each row execute function public.wayfinder_capture_audit()',t);
 end loop;
end $$;
create or replace function public.wayfinder_capture_audit() returns trigger
language plpgsql security definer set search_path='' as $$
declare b jsonb; a jsonb; r jsonb; actor uuid := auth.uid(); who text; verb text; rid text;
begin
 b := case when TG_OP='INSERT' then null else to_jsonb(old) end;
 a := case when TG_OP='DELETE' then null else to_jsonb(new) end;
 -- Never retain credentials, tokens, authentication metadata or student personal data.
 if TG_TABLE_SCHEMA='auth' then
   b := jsonb_build_object('id',b->'id','email',b->'email'); a := null;
 end if;
 if TG_OP='UPDATE' and (a - 'updated_at') is not distinct from (b - 'updated_at') then return new; end if;
 r := coalesce(a,b);
 rid := coalesce(r->>'id',r->>'process_id',r->>'user_id',r->>'feature_id',r->>'prefix','unknown');
 if r ? 'process_id' then rid := (r->>'process_id') || ':' || (r->>'position'); end if;
 select coalesce(to_jsonb(u)->>'email',u.id::text) into who from auth.users u where u.id=actor;
 verb := case TG_OP when 'INSERT' then 'created' when 'DELETE' then 'deleted' else 'updated' end;
 if TG_OP='UPDATE' then
   if (a->>'archived'='true' and b->>'archived' is distinct from 'true') or (a->>'status'='archived' and b->>'status' is distinct from 'archived') then verb:='archived';
   elsif (a->>'is_published'='true' and b->>'is_published' is distinct from 'true') or (a->>'status'='verified' and b->>'status' is distinct from 'verified') then verb:='published';
   elsif (b->>'is_published'='true' and a->>'is_published'='false') or (b->>'status'='verified' and a->>'status'='unverified') then verb:='unpublished'; end if;
 end if;
 insert into public.wayfinder_audit_log(actor_id,actor_label,entity,record_id,record_label,action,before_data,after_data)
 values(actor,coalesce(who,actor::text,'System / database'),TG_TABLE_NAME,rid,coalesce(r->>'name',r->>'full_name',r->>'title',r->>'email',rid),verb,b,a);
 if TG_OP='DELETE' then return old; end if;
 return new;
end; $$;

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
  lock table public.wayfinder_admins in share row exclusive mode;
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

notify pgrst,'reload schema';
commit;
