-- Clears application rows so seed_full.sql can be the only demo data.
-- Keeps dosage forms, selling units, and the FDA portal link.

alter table public.audit_records disable trigger audit_records_locked;
alter table public.audit_records disable trigger audit_records_no_truncate;
alter table public.activity_log disable trigger activity_log_locked;
alter table public.activity_log disable trigger activity_log_no_truncate;
alter table public.verification_checks disable trigger verification_checks_locked;

update public.branches set claimed_osm_listing_id = null;
update public.osm_listings set replaced_by_branch_id = null;

truncate table
  public.notifications,
  public.reservation_status_history,
  public.reservation_items,
  public.pickup_codes,S
  public.reservation_prescriptions,
  public.reservations,
  public.cart_items,
  public.cart_prescription_files,
  public.carts,
  public.inventory_import_rows,
  public.inventory_import_batches,
  public.medicine_requests,
  public.lto_renewals,
  public.branch_documents,
  public.inventory_items,
  public.verification_checks,
  public.activity_log,
  public.audit_records,
  public.ai_daily_usage,
  public.auth_attempts,
  public.customer_saved_addresses,
  public.customer_notification_preferences,
  public.customer_profiles,
  public.admins,
  public.staff_members,
  public.branch_hours,
  public.osm_listings,
  public.branches,
  public.medicines,
  public.drug_registrations,
  public.accounts,
  public.daily_counters
restart identity;

do $$
declare
  auth_table text;
begin
  foreach auth_table in array array['refresh_tokens', 'sessions', 'mfa_amr_claims', 'mfa_challenges', 'mfa_factors', 'one_time_tokens', 'identities']
  loop
    begin
      execute format('delete from auth.%I', auth_table);
    exception
      when undefined_table then null;
    end;
  end loop;
  delete from auth.users;
end
$$;

select setval('public.customer_display_seq', 1, false);
select setval('public.branch_display_seq', 1, false);
select setval('public.staff_display_seq', 1, false);
select setval('public.medicine_display_seq', 1, false);
select setval('public.inventory_display_seq', 1, false);
select setval('public.audit_display_seq', 1, false);
select setval('public.notification_display_seq', 1, false);
select setval('public.request_display_seq', 1, false);
select setval('public.prescription_display_seq', 1, false);

alter table public.audit_records enable trigger audit_records_locked;
alter table public.audit_records enable trigger audit_records_no_truncate;
alter table public.activity_log enable trigger activity_log_locked;
alter table public.activity_log enable trigger activity_log_no_truncate;
alter table public.verification_checks enable trigger verification_checks_locked;
