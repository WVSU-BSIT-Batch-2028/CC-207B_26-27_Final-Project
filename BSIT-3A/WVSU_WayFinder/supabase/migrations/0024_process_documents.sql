-- Sample and template documents for process guides.
-- Administrators upload a file (any common form, template or sample) to the process-documents bucket and attach it to a
-- saved guide. Students read the attached files of published, verified guides only.
-- Requires 0004 (processes), 0010 (is_wayfinder_admin), 0021 (save RPC). The audit trigger is attached only when 0022 exists.
-- Uploads never change processes.revision, so an open editor can still save its draft.
begin;

create table if not exists public.process_documents (
  id           uuid primary key default gen_random_uuid(),
  process_id   text not null references public.processes(id) on delete cascade,
  position     integer not null check (position > 0),
  label        text not null check (nullif(btrim(label), '') is not null),
  storage_path text not null unique,
  file_name    text not null check (nullif(btrim(file_name), '') is not null),
  mime_type    text not null,
  size_bytes   bigint not null check (size_bytes > 0 and size_bytes <= 10485760),
  created_by   uuid,
  created_at   timestamptz not null default now(),
  unique (process_id, position)
);

alter table public.process_documents enable row level security;
revoke insert, update, delete, truncate on public.process_documents from anon, authenticated;
grant select on public.process_documents to anon, authenticated;

drop policy if exists "read documents of visible processes" on public.process_documents;
create policy "read documents of visible processes" on public.process_documents for select to anon, authenticated
  using (exists (select 1 from public.processes p where p.id = process_id and p.is_published and p.status = 'verified'));

drop policy if exists "administrators read all process documents" on public.process_documents;
create policy "administrators read all process documents" on public.process_documents for select to authenticated
  using (public.is_wayfinder_admin());

-- Audit every change, as the other administrator tables are audited. Skipped if 0022 has not been applied.
do $$ begin
  if to_regprocedure('public.wayfinder_capture_audit()') is not null then
    execute 'create trigger wayfinder_audit after insert or update or delete on public.process_documents
      for each row execute function public.wayfinder_capture_audit()';
  end if;
end $$;

-- Storage bucket: public reads (students download by URL), administrator-only writes.
do $$
begin
  if to_regclass('storage.buckets') is null then
    return;
  end if;

  execute $sql$
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('process-documents', 'process-documents', true, 10485760, array[
      'application/pdf', 'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/vnd.ms-excel',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'application/vnd.ms-powerpoint',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'image/png', 'image/jpeg', 'image/webp'])
    on conflict (id) do update
      set public = true,
          file_size_limit = 10485760,
          allowed_mime_types = excluded.allowed_mime_types
  $sql$;

  if not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects'
                 and policyname = 'wayfinder admins can read process document records') then
    execute 'create policy "wayfinder admins can read process document records" on storage.objects for select to authenticated
      using (bucket_id = ''process-documents'' and public.is_wayfinder_admin())';
  end if;

  if not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects'
                 and policyname = 'wayfinder admins can add process documents') then
    execute 'create policy "wayfinder admins can add process documents" on storage.objects for insert to authenticated
      with check (bucket_id = ''process-documents'' and public.is_wayfinder_admin())';
  end if;

  if not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects'
                 and policyname = 'wayfinder admins can remove process documents') then
    execute 'create policy "wayfinder admins can remove process documents" on storage.objects for delete to authenticated
      using (bucket_id = ''process-documents'' and public.is_wayfinder_admin())';
  end if;
end $$;

-- Attaches an uploaded file to a guide that has already been saved. The storage path must sit in that guide's folder.
create or replace function public.wayfinder_admin_add_process_document(
  p_process_id text, p_storage_path text, p_file_name text, p_mime_type text, p_size_bytes bigint, p_label text
) returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  clean_name text := nullif(btrim(p_file_name), '');
  next_position integer;
  new_id uuid;
begin
  if actor is null or public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;
  if p_process_id is null or p_process_id !~ '^[a-zA-Z0-9_-]+$' then
    raise invalid_parameter_value using message = 'Invalid process ID.';
  end if;
  perform pg_advisory_xact_lock(hashtext(p_process_id));
  if not exists (select 1 from public.processes where id = p_process_id) then
    raise no_data_found using message = 'Save the guide as a draft before attaching documents.';
  end if;
  if p_storage_path is null or left(p_storage_path, length(p_process_id) + 1) <> p_process_id || '/' then
    raise invalid_parameter_value using message = 'The document path does not belong to this process.';
  end if;
  if clean_name is null then
    raise invalid_parameter_value using message = 'The document needs a file name.';
  end if;
  if p_mime_type is null or p_mime_type not in (
    'application/pdf', 'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'image/png', 'image/jpeg', 'image/webp') then
    raise invalid_parameter_value using message = 'Unsupported document type.';
  end if;
  if p_size_bytes is null or p_size_bytes <= 0 or p_size_bytes > 10485760 then
    raise invalid_parameter_value using message = 'Choose a document smaller than 10 MB.';
  end if;

  select coalesce(max(position), 0) + 1 into next_position from public.process_documents where process_id = p_process_id;
  insert into public.process_documents (process_id, position, label, storage_path, file_name, mime_type, size_bytes, created_by)
  values (p_process_id, next_position, coalesce(nullif(btrim(p_label), ''), clean_name), p_storage_path, clean_name, p_mime_type, p_size_bytes, actor)
  returning id into new_id;

  return new_id;
end;
$$;

revoke all on function public.wayfinder_admin_add_process_document(text, text, text, text, bigint, text) from public, anon, authenticated, service_role;
grant execute on function public.wayfinder_admin_add_process_document(text, text, text, text, bigint, text) to authenticated;

-- Removes a document record and returns its storage path so the caller can delete the file.
create or replace function public.wayfinder_admin_delete_process_document(p_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  removed_path text;
begin
  if actor is null or public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;
  delete from public.process_documents where id = p_id returning storage_path into removed_path;
  if removed_path is null then
    raise no_data_found using message = 'Document not found. Refresh the guide and try again.';
  end if;
  return removed_path;
end;
$$;

revoke all on function public.wayfinder_admin_delete_process_document(uuid) from public, anon, authenticated, service_role;
grant execute on function public.wayfinder_admin_delete_process_document(uuid) to authenticated;

commit;
