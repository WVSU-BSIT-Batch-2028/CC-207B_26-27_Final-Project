begin;

-- Both operations use the import lock and the caller's existing row-level policies.
create or replace function public.replace_student_timetable(
  expected_user uuid, import_upload uuid, original_path text, meetings jsonb
) returns integer
language plpgsql security invoker set search_path = ''
as $$
declare owner uuid := auth.uid(); result integer;
begin
  if owner is null or expected_user is distinct from owner then
    raise exception 'Sign in to the same account before replacing.' using errcode = '42501';
  end if;
  if jsonb_typeof(meetings) is distinct from 'array' or jsonb_array_length(meetings) not between 1 and 500 then
    raise exception 'Choose between 1 and 500 meetings.';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(owner::text, 0));
  delete from public.class_sessions where user_id = owner;
  result := public.import_student_timetable(expected_user, import_upload, original_path, meetings);
  if result = 0 then raise exception 'No classes were saved. Your previous timetable is preserved.'; end if;
  return result;
end;
$$;

create or replace function public.edit_timetable_class(
  expected_user uuid, meeting_ids uuid[], target_meeting uuid, new_subject text, new_room text,
  new_professor text default null, change_professor boolean default false
) returns void
language plpgsql security invoker set search_path = ''
as $$
declare owner uuid := auth.uid(); changed integer;
begin
  if owner is null or expected_user is distinct from owner then
    raise exception 'Sign in to the same account before editing.' using errcode = '42501';
  end if;
  if coalesce(cardinality(meeting_ids), 0) not between 1 and 500
    or target_meeting is null or not (target_meeting = any(meeting_ids))
    or new_subject is null or btrim(new_subject) = '' then
    raise exception 'Choose a saved subject and enter a description.';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(owner::text, 0));
  update public.class_sessions
    set subject = btrim(new_subject),
        professor_name = case when change_professor then nullif(btrim(new_professor), '') else professor_name end,
        room_code_raw = case when id = target_meeting then coalesce(btrim(new_room), '') else room_code_raw end,
        room_place_id = case when id = target_meeting then null else room_place_id end,
        updated_at = now()
    where user_id = owner and id = any(meeting_ids);
  get diagnostics changed = row_count;
  if changed <> cardinality(meeting_ids) then
    raise exception 'The timetable changed. Reload before editing.';
  end if;
end;
$$;

revoke all on function public.replace_student_timetable(uuid, uuid, text, jsonb) from public, anon;
revoke all on function public.edit_timetable_class(uuid, uuid[], uuid, text, text, text, boolean) from public, anon;
grant execute on function public.replace_student_timetable(uuid, uuid, text, jsonb) to authenticated;
grant execute on function public.edit_timetable_class(uuid, uuid[], uuid, text, text, text, boolean) to authenticated;
notify pgrst, 'reload schema';
commit;
