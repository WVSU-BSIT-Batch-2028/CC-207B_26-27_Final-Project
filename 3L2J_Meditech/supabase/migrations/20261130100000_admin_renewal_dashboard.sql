-- Admin overview + notifications for pending LTO renewals and PRC license updates.

create or replace function public.admin_overview()
returns jsonb
language sql stable security definer
set search_path = ''
as $$
  select case when not public.is_admin() then null else jsonb_build_object(
    'pending_applications', (select count(*) from public.branches where status = 'pending_approval'),
    'active_pharmacies', (select count(*) from public.branches where status = 'active'),
    'inactive_pharmacies', (select count(*) from public.branches where status = 'inactive'),
    'medicines_pending_review', (select count(*) from public.medicines where status = 'draft'),
    'active_medicines', (select count(*) from public.medicines where status = 'active'),
    'open_requests', (select count(*) from public.medicine_requests where status = 'open'),
    'lto_expiring_soon', (select count(*) from public.branches
                          where status = 'active'
                            and lto_expiry <= public.app_today() + 60),
    'pending_lto_renewals', (select count(*) from public.lto_renewals where status = 'pending'),
    'pending_prc_renewals', (
      select count(*)
      from public.staff_members sm
      join public.branches b on b.id = sm.branch_id
      where sm.license_status = 'pending'
        and sm.role = 'pharmacist'
        and sm.is_active
        and b.status = 'active'
    ),

    'todo', coalesce((
      select jsonb_agg(item order by item->>'since')
      from (
        select item from (
          select jsonb_build_object(
                   'kind', 'lto_renewal', 'id', r.branch_id,
                   'title', b.pharmacy_name || ' · ' || b.branch_name,
                   'detail', 'Renewed LTO waiting for review',
                   'since', r.created_at) as item
          from public.lto_renewals r
          join public.branches b on b.id = r.branch_id
          where r.status = 'pending'
          union all
          select jsonb_build_object(
                   'kind', 'prc_renewal', 'id', sm.branch_id,
                   'title', sm.first_name || ' ' || sm.last_name || ' · ' || b.pharmacy_name,
                   'detail', 'PRC license pending verification',
                   'since', sm.updated_at) as item
          from public.staff_members sm
          join public.branches b on b.id = sm.branch_id
          where sm.license_status = 'pending'
            and sm.role = 'pharmacist'
            and sm.is_active
            and b.status = 'active'
          union all
          select jsonb_build_object(
                   'kind', 'application', 'id', b.id,
                   'title', b.pharmacy_name || ' · ' || b.branch_name,
                   'detail', 'New pharmacy application',
                   'since', b.submitted_at) as item
          from public.branches b where b.status = 'pending_approval'
          union all
          select jsonb_build_object(
                   'kind', 'request', 'id', r.id,
                   'title', r.generic_name,
                   'detail', 'Requested by ' || b.pharmacy_name,
                   'since', r.created_at) as item
          from public.medicine_requests r
          join public.branches b on b.id = r.branch_id
          where r.status = 'open'
          union all
          select jsonb_build_object(
                   'kind', 'medicine', 'id', m.id,
                   'title', m.brand_name || ' ' || m.strength,
                   'detail', 'Medicine waiting for an FDA check',
                   'since', m.created_at) as item
          from public.medicines m where m.status = 'draft'
          union all
          select jsonb_build_object(
                   'kind', 'lto_expiring', 'id', b.id,
                   'title', b.pharmacy_name || ' · ' || b.branch_name,
                   'detail', 'LTO expires ' || to_char(b.lto_expiry, 'Mon DD, YYYY'),
                   'since', b.lto_expiry) as item
          from public.branches b
          where b.status = 'active' and b.lto_expiry <= public.app_today() + 60
        ) all_items
        order by item->>'since'
        limit 12
      ) first_items
    ), '[]'::jsonb)
  ) end
$$;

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

  if lto !~ '^LTO-[0-9]{13}$' then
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

create or replace function public.update_my_prc_license(
  p_prc_license_no text,
  p_prc_license_expiry date
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_emp public.staff_members%rowtype;
  v_no text := trim(coalesce(p_prc_license_no, ''));
  v_status public.license_status;
  v_branch public.branches%rowtype;
  v_owner uuid;
begin
  perform set_config('meditech.prc_license_update', '1', true);

  if public.my_account_type() <> 'staff' then
    raise exception 'Only pharmacy staff can update a license';
  end if;

  if not exists (
    select 1
    from public.branches b
    join public.staff_members sm on sm.branch_id = b.id and sm.account_id = v_uid
    where b.status = 'active' and sm.is_active
  ) then
    raise exception 'Your pharmacy must be active to update your license';
  end if;

  select * into v_emp
  from public.staff_members
  where account_id = v_uid
  for update;

  if v_emp.role <> 'pharmacist' then
    raise exception 'Only pharmacists submit a PRC license on Profile. Owners update under Profile or Employees.';
  end if;

  if v_no !~ '^[0-9]{7}$' then
    raise exception 'PRC license number must be exactly 7 digits';
  end if;

  if p_prc_license_expiry is null then
    raise exception 'License expiry date is required';
  end if;

  if p_prc_license_expiry < public.app_today() then
    v_status := 'expired';
  else
    v_status := 'pending';
  end if;

  update public.staff_members
  set prc_license_no = v_no,
      prc_license_expiry = p_prc_license_expiry,
      license_status = v_status,
      license_verified_by = null,
      license_verified_at = null
  where account_id = v_uid;

  if v_status <> 'pending' then
    return;
  end if;

  select * into v_branch from public.branches where id = v_emp.branch_id;

  select sm.account_id into v_owner
  from public.staff_members sm
  where sm.branch_id = v_emp.branch_id and sm.role = 'owner' and sm.is_active
  limit 1;

  if v_owner is not null then
    insert into public.notifications (recipient_id, type, title, body, dedupe_key)
    values (
      v_owner,
      'prc_renewal_pending',
      'Pharmacist PRC needs verification',
      v_emp.first_name || ' ' || v_emp.last_name
        || ' submitted a renewed PRC license. Verify it under Employees.',
      'prc_renewal_owner:' || v_uid::text || ':' || v_owner::text
    )
    on conflict (dedupe_key) do update
      set title = excluded.title,
          body = excluded.body,
          read_at = null,
          created_at = now();
  end if;

  insert into public.notifications (recipient_id, type, title, body, dedupe_key)
  select a.account_id,
         'prc_renewal_pending',
         'PRC license submitted',
         v_emp.first_name || ' ' || v_emp.last_name || ' at '
           || v_branch.pharmacy_name || ' submitted a renewed PRC license.',
         'prc_renewal:' || v_emp.branch_id::text || ':' || v_uid::text || ':' || a.account_id::text
  from public.admins a
  where a.is_active
  on conflict (dedupe_key) do update
    set title = excluded.title,
        body = excluded.body,
        read_at = null,
        created_at = now();
end;
$$;

create or replace function public.update_employee_license(
  p_employee_id uuid,
  p_prc_license_no text,
  p_prc_license_expiry date,
  p_mark_verified boolean default false,
  p_owner_confirmed boolean default false
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_id uuid := auth.uid();
  v_branch_id uuid := public.my_branch_id();
  v_emp record;
  v_no text := trim(coalesce(p_prc_license_no, ''));
  v_status public.license_status;
  v_label text;
  v_branch public.branches%rowtype;
begin
  perform set_config('meditech.prc_license_update', '1', true);

  if public.my_account_type() <> 'staff' or public.my_staff_role() <> 'owner' then
    raise exception 'Only the pharmacy owner can update employee licenses';
  end if;

  if not exists (
    select 1 from public.branches where id = v_branch_id and status = 'active'
  ) then
    raise exception 'Your pharmacy must be active to manage employees';
  end if;

  select * into v_emp
  from public.staff_members
  where account_id = p_employee_id and branch_id = v_branch_id
  for update;

  if v_emp is null then
    raise exception 'Employee not found';
  end if;

  if v_emp.role = 'staff' then
    raise exception 'Change the employee role to pharmacist before adding a license';
  end if;

  if v_no !~ '^[0-9]{7}$' then
    raise exception 'PRC license number must be exactly 7 digits';
  end if;

  if p_prc_license_expiry is null then
    raise exception 'License expiry date is required';
  end if;

  if p_employee_id = v_actor_id and not p_owner_confirmed then
    raise exception 'Confirm your own PRC license details before saving';
  end if;

  if p_mark_verified then
    if p_prc_license_expiry < public.app_today() then
      raise exception 'Cannot verify an expired PRC license';
    end if;
    v_status := 'verified';
  elsif p_prc_license_expiry < public.app_today() then
    v_status := 'expired';
  else
    v_status := 'pending';
  end if;

  update public.staff_members
  set prc_license_no = v_no,
      prc_license_expiry = p_prc_license_expiry,
      license_status = v_status,
      license_verified_by = case when p_mark_verified then v_actor_id else null end,
      license_verified_at = case when p_mark_verified then now() else null end
  where account_id = p_employee_id;

  if p_mark_verified and p_employee_id <> v_actor_id then
    insert into public.notifications (recipient_id, type, title, body)
    values (p_employee_id, 'license_verified',
            'Your PRC license was verified',
            'You can now confirm and release reservations.');
  end if;

  if not p_mark_verified and v_status = 'pending' and p_employee_id <> v_actor_id then
    select * into v_branch from public.branches where id = v_branch_id;
    insert into public.notifications (recipient_id, type, title, body, dedupe_key)
    select a.account_id,
           'prc_renewal_pending',
           'PRC license updated',
           v_emp.first_name || ' ' || v_emp.last_name || ' at '
             || v_branch.pharmacy_name || ' has a PRC license awaiting verification.',
           'prc_renewal:' || v_branch_id::text || ':' || p_employee_id::text || ':' || a.account_id::text
    from public.admins a
    where a.is_active
    on conflict (dedupe_key) do update
      set title = excluded.title,
          body = excluded.body,
          read_at = null,
          created_at = now();
  end if;

  v_label := public._staff_label(v_actor_id);
  perform public.log_activity(
    v_branch_id, v_actor_id, coalesce(v_label, 'Owner'), 'owner',
    case when p_mark_verified then 'Verified employee license' else 'Updated employee license' end,
    'employee', v_emp.display_id,
    jsonb_build_object('status', v_status::text, 'expires', p_prc_license_expiry)
  );
end;
$$;