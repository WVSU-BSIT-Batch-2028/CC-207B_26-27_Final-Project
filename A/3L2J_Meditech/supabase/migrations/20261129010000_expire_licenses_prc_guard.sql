-- Allow the nightly expire_licenses() job to mark expired PRC licenses past
-- staff_members_guard_prc (introduced in 20261127220000_prc_workflow_guards.sql).

create or replace function public.expire_licenses()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_staff record;
  v_count int := 0;
begin
  perform set_config('meditech.prc_license_update', '1', true);

  for v_staff in
    select sm.account_id, sm.branch_id, sm.first_name, sm.last_name,
           sm.prc_license_expiry, sm.display_id
    from public.staff_members sm
    where sm.license_status = 'verified'
      and sm.prc_license_expiry < public.app_today()
    for update skip locked
  loop
    update public.staff_members
    set license_status = 'expired'
    where account_id = v_staff.account_id;

    -- Tell the staff member
    insert into public.notifications (recipient_id, type, title, body, dedupe_key)
    values (v_staff.account_id, 'license_expired',
            'Your PRC license has expired',
            'Your license expired on ' || v_staff.prc_license_expiry
              || '. Ask your owner to update it before you can confirm reservations again.',
            'license-expired:' || v_staff.account_id || ':' || v_staff.prc_license_expiry)
    on conflict (dedupe_key) do nothing;

    -- Tell the owner (unless the owner is the one who expired)
    insert into public.notifications (recipient_id, type, title, body, dedupe_key)
    select o.account_id, 'license_expired',
           'A team license has expired',
           v_staff.first_name || ' ' || v_staff.last_name || ' (' || v_staff.display_id
             || ') has an expired PRC license.',
           'license-expired-owner:' || v_staff.account_id || ':' || v_staff.prc_license_expiry
    from public.staff_members o
    where o.branch_id = v_staff.branch_id
      and o.role = 'owner'
      and o.is_active
      and o.account_id <> v_staff.account_id
    on conflict (dedupe_key) do nothing;

    perform public.log_activity(
      v_staff.branch_id, null, 'System', 'system',
      'License marked expired', 'staff', v_staff.display_id,
      jsonb_build_object('expired_on', v_staff.prc_license_expiry)
    );

    v_count := v_count + 1;
  end loop;

  return v_count;
end
$$;

revoke execute on function public.expire_licenses() from public, anon, authenticated;
