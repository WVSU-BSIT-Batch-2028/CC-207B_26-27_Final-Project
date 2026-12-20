begin;

update storage.buckets
set file_size_limit = 20971520,
    allowed_mime_types = array['image/jpeg','image/png','image/webp','application/pdf']
where id = 'schedule-images' and not public;

-- A class may refer only to an upload owned by the same signed-in student.
drop policy "own classes" on public.class_sessions;
create policy "own classes" on public.class_sessions for all to authenticated
  using (user_id = auth.uid())
  with check (
    user_id = auth.uid() and
    (upload_id is null or exists (
      select 1 from public.schedule_uploads as upload
      where upload.id = class_sessions.upload_id and upload.user_id = auth.uid()
    ))
  );

create function public.import_student_timetable(
  expected_user uuid, import_upload uuid, original_path text, meetings jsonb
) returns integer
language plpgsql security invoker set search_path = ''
as $$
declare
  owner uuid := auth.uid();
  row_data record;
  added integer := 0;
begin
  if owner is null or expected_user is distinct from owner then
    raise exception 'Sign in to the same account before saving.' using errcode = '42501';
  end if;
  if jsonb_typeof(meetings) is distinct from 'array' or jsonb_array_length(meetings) not between 1 and 500 then
    raise exception 'Choose between 1 and 500 meetings.';
  end if;

  -- Serialize confirmation/retry for this user. Other students can save independently.
  perform pg_advisory_xact_lock(hashtextextended(owner::text, 0));

  if import_upload is not null then
    if original_path is null or split_part(original_path, '/', 1) <> owner::text
      or split_part(original_path, '/', 2) !~ ('^' || import_upload::text || '[.](pdf|png|jpg|jpeg|webp)$')
      or split_part(original_path, '/', 3) <> '' then
      raise exception 'The original file must be in this account’s private folder.' using errcode = '42501';
    end if;
    insert into public.schedule_uploads (id, user_id, storage_path)
      values (import_upload, owner, original_path)
      on conflict (id) do nothing;
    if not exists (
      select 1 from public.schedule_uploads
      where id = import_upload and user_id = owner and storage_path = original_path
    ) then
      raise exception 'The file belongs to another import.' using errcode = '42501';
    end if;
  end if;

  for row_data in select * from jsonb_to_recordset(meetings) as m(
    id uuid, subject text, weekday integer, start_time time, end_time time,
    room_code_raw text, professor_name text
  ) loop
    if not exists (
      select 1 from public.class_sessions as existing
      where existing.user_id = owner
        and lower(btrim(existing.subject)) = lower(btrim(row_data.subject))
        and existing.weekday = row_data.weekday
        and existing.start_time = row_data.start_time and existing.end_time = row_data.end_time
        and upper(regexp_replace(existing.room_code_raw, '[[:space:]]+', '', 'g')) =
            upper(regexp_replace(row_data.room_code_raw, '[[:space:]]+', '', 'g'))
    ) then
      insert into public.class_sessions (
        id, user_id, upload_id, subject, weekday, start_time, end_time, room_code_raw, professor_name
      ) values (
        row_data.id, owner, import_upload, btrim(row_data.subject), row_data.weekday,
        row_data.start_time, row_data.end_time, btrim(row_data.room_code_raw),
        nullif(btrim(row_data.professor_name), '')
      );
      added := added + 1;
    end if;
  end loop;
  return added;
end;
$$;

create function public.set_timetable_professor(expected_user uuid, meeting_ids uuid[], professor text)
returns void
language plpgsql security invoker set search_path = ''
as $$
declare
  owner uuid := auth.uid();
  changed integer;
begin
  if owner is null or expected_user is distinct from owner then
    raise exception 'Sign in to the same account before editing.' using errcode = '42501';
  end if;
  if coalesce(cardinality(meeting_ids), 0) not between 1 and 500 then
    raise exception 'Choose a subject with saved meetings.';
  end if;

  update public.class_sessions
  set professor_name = nullif(btrim(professor), ''), updated_at = now()
  where user_id = owner and id = any(meeting_ids);
  get diagnostics changed = row_count;
  if changed <> cardinality(meeting_ids) then
    raise exception 'The schedule changed. Reload it before editing.' using errcode = '42501';
  end if;
end;
$$;

revoke all on function public.import_student_timetable(uuid, uuid, text, jsonb) from public, anon;
revoke all on function public.set_timetable_professor(uuid, uuid[], text) from public, anon;
grant execute on function public.import_student_timetable(uuid, uuid, text, jsonb) to authenticated;
grant execute on function public.set_timetable_professor(uuid, uuid[], text) to authenticated;

commit;
