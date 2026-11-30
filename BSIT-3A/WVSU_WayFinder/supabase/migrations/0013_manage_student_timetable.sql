begin;

create function public.replace_student_timetable(
  expected_user uuid, import_upload uuid, original_path text, meetings jsonb
) returns integer
language plpgsql security invoker set search_path = ''
as $$
declare
  owner uuid := auth.uid();
begin
  if owner is null or expected_user is distinct from owner then
    raise exception 'Sign in to the same account before replacing your timetable.' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(owner::text, 0));
  delete from public.class_sessions where user_id = owner;
  return public.import_student_timetable(expected_user, import_upload, original_path, meetings);
end;
$$;

create function public.edit_timetable_class(
  expected_user uuid, meeting_ids uuid[], room_meeting uuid, description text, classroom text
) returns void
language plpgsql security invoker set search_path = ''
as $$
declare
  owner uuid := auth.uid();
  changed integer;
begin
  if owner is null or expected_user is distinct from owner then
    raise exception 'Sign in to the same account before editing.' using errcode = '42501';
  end if;
  if coalesce(cardinality(meeting_ids), 0) not between 1 and 500
      or room_meeting is null or not (room_meeting = any(meeting_ids))
      or nullif(btrim(description), '') is null or classroom is null then
    raise exception 'Choose a saved class and enter a description.';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(owner::text, 0));
  update public.class_sessions
  set subject = btrim(description),
      room_code_raw = case when id = room_meeting then btrim(classroom) else room_code_raw end,
      room_place_id = case when id = room_meeting and room_code_raw <> btrim(classroom)
                           then null else room_place_id end,
      updated_at = now()
  where user_id = owner and id = any(meeting_ids);
  get diagnostics changed = row_count;
  if changed <> cardinality(meeting_ids) then
    raise exception 'The schedule changed. Reload it before editing.' using errcode = '42501';
  end if;
end;
$$;

revoke all on function public.replace_student_timetable(uuid, uuid, text, jsonb) from public, anon;
revoke all on function public.edit_timetable_class(uuid, uuid[], uuid, text, text) from public, anon;
grant execute on function public.replace_student_timetable(uuid, uuid, text, jsonb) to authenticated;
grant execute on function public.edit_timetable_class(uuid, uuid[], uuid, text, text) to authenticated;

commit;
