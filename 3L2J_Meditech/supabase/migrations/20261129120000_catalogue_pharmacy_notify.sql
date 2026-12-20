-- Notify active pharmacy owners when catalogue medicines are added or activated.

create or replace function public.admin_save_medicine(p jsonb)
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  med_id uuid := (p->>'id')::uuid;
  reg public.drug_registrations%rowtype;
  med public.medicines%rowtype;
  label text;
begin
  if not public.is_admin() then
    raise exception 'NOT_ALLOWED';
  end if;

  select * into reg from public.drug_registrations where id = (p->>'registration_id')::uuid;
  if not found then
    raise exception 'NEEDS_REGISTRATION';
  end if;

  if med_id is null then
    insert into public.medicines
      (registration_id, brand_name, generic_name, strength, dosage_form_id, unit_sold_id,
       pack_description, is_rx, status, image_path)
    values
      (reg.id, coalesce(nullif(trim(p->>'brand_name'), ''), reg.brand_name, reg.generic_name),
       reg.generic_name, reg.strength, reg.dosage_form_id, (p->>'unit_sold_id')::smallint,
       nullif(trim(p->>'pack_description'), ''), reg.is_rx, 'draft',
       nullif(trim(p->>'image_path'), ''))
    returning id into med_id;

    select * into med from public.medicines where id = med_id;
    label := coalesce(nullif(trim(med.brand_name), ''), med.generic_name);

    insert into public.notifications (recipient_id, type, title, body, dedupe_key)
    select sm.account_id,
           'catalogue_medicine_added',
           'New medicine in catalogue',
           label || ' (' || med.display_id || ') was added to the MediTech catalogue. '
             || 'You can add it to inventory once an administrator activates it.',
           'catalogue_added:' || med.id::text || ':' || sm.account_id::text
    from public.staff_members sm
    join public.branches b on b.id = sm.branch_id
    where sm.role = 'owner'
      and b.status = 'active'
    on conflict (dedupe_key) do nothing;
  else
    update public.medicines set
      registration_id = reg.id,
      brand_name = coalesce(nullif(trim(p->>'brand_name'), ''), reg.brand_name, reg.generic_name),
      generic_name = reg.generic_name,
      strength = reg.strength,
      dosage_form_id = reg.dosage_form_id,
      unit_sold_id = (p->>'unit_sold_id')::smallint,
      pack_description = nullif(trim(p->>'pack_description'), ''),
      is_rx = reg.is_rx,
      image_path = case
        when p ? 'image_path' then nullif(trim(p->>'image_path'), '')
        else image_path
      end
    where id = med_id;
  end if;

  perform public.log_audit(auth.uid(), public.my_admin_name(), 'admin', 'admin_action',
    'Saved catalogue medicine', med_id::text);
  return med_id;
end
$$;

create or replace function public.set_medicine_status(
  p_medicine_id uuid,
  p_status public.medicine_status,
  p_reason text default null
)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  med public.medicines%rowtype;
  reason text := trim(coalesce(p_reason, ''));
  label text;
begin
  if not public.is_admin() then
    raise exception 'NOT_ALLOWED';
  end if;

  select * into med from public.medicines where id = p_medicine_id for update;
  if not found then
    raise exception 'NOT_FOUND';
  end if;

  if p_status = 'active' then
    if med.registration_id is null or not public.registration_has_current_match(med.registration_id) then
      raise exception 'NEEDS_FDA_CHECK';
    end if;
    update public.medicines set status = 'active', deactivation_reason = null where id = med.id;

    label := coalesce(nullif(trim(med.brand_name), ''), med.generic_name);

    insert into public.notifications (recipient_id, type, title, body, dedupe_key)
    select sm.account_id,
           'catalogue_medicine_active',
           'Catalogue medicine ready',
           label || ' (' || med.display_id || ') is now active in the MediTech catalogue. '
             || 'You can add it to your branch inventory.',
           'catalogue_active:' || med.id::text || ':' || sm.account_id::text
    from public.staff_members sm
    join public.branches b on b.id = sm.branch_id
    where sm.role = 'owner'
      and b.status = 'active'
    on conflict (dedupe_key) do nothing;

  elsif p_status = 'inactive' then
    if length(reason) not between 5 and 200 then
      raise exception 'REASON_LENGTH';
    end if;
    update public.medicines set status = 'inactive', deactivation_reason = reason where id = med.id;
  else
    raise exception 'BAD_STATUS';
  end if;

  perform public.log_audit(auth.uid(), public.my_admin_name(), 'admin', 'admin_action',
    'Set medicine ' || p_status::text, med.display_id,
    case when reason <> '' then jsonb_build_object('reason', reason) else '{}'::jsonb end);
end
$$;