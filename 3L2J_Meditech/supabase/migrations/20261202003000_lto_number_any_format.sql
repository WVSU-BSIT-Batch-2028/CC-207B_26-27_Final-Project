-- FDA license numbers are no longer only LTO- plus 13 digits.
-- Owners can enter the number printed on the license, including letters and dashes.

create or replace function public.submit_lto_renewal(p jsonb)
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  my_branch uuid := public.my_branch_id();
  b public.branches%rowtype;
  owner_name text;
  new_id uuid;
  lto text := trim(p->>'lto_number');
begin
  if my_branch is null or public.my_staff_role() is distinct from 'owner' then
    raise exception 'NOT_ALLOWED';
  end if;
  select * into b from public.branches where id = my_branch;
  if b.status <> 'inactive' then
    raise exception 'NOT_INACTIVE';
  end if;

  if length(lto) < 3 or length(lto) > 40
     or lto !~ '^[A-Za-z0-9][A-Za-z0-9\-/]*$' then
    raise exception 'LTO_FORMAT';
  end if;

  if (p->>'lto_expiry')::date < public.app_today() then
    raise exception 'LTO_EXPIRED';
  end if;
  if split_part(p->>'storage_path', '/', 1) <> my_branch::text then
    raise exception 'BAD_DOCUMENT_PATH';
  end if;

  select first_name || ' ' || last_name into owner_name
  from public.staff_members where account_id = auth.uid();

  insert into public.lto_renewals
    (branch_id, lto_number, lto_expiry, storage_path, mime_type, size_bytes, submitted_by)
  values
    (my_branch, lto, (p->>'lto_expiry')::date, p->>'storage_path',
     p->>'mime_type', (p->>'size_bytes')::int, auth.uid())
  returning id into new_id;

  insert into public.notifications (recipient_id, type, title, body, dedupe_key)
  select a.account_id, 'lto_renewal', 'Renewed LTO received',
         b.pharmacy_name || ' – ' || b.branch_name || ' sent a renewed License to Operate.',
         'lto_renewal:' || my_branch::text || ':' || a.account_id::text
  from public.admins a where a.is_active
  on conflict (dedupe_key) do update
    set title = excluded.title,
        body = excluded.body,
        read_at = null,
        created_at = now();

  perform public.log_audit(auth.uid(), owner_name, 'owner', 'pharmacy_application',
    'Sent a renewed LTO', b.display_id);

  return new_id;
end
$$;
