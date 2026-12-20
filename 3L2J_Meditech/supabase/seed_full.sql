-- MediTech local demonstration data.
-- Every pharmacy is in Iloilo City. Every medicine is a Philippine brand.
-- Run only after all migrations, typically via `supabase db reset`.
-- Every demo password is Demo1234. Do not load this file on a hosted project.
--
-- The script is safe to rerun: it removes only the fixed demo ids below,
-- then inserts them again. Log tables block deletes, so those triggers are
-- turned off for the cleanup and turned back on before the new rows are added.

-- ===== Fixed demo ids =====
-- Accounts
--   10000000-0000-0000-0000-000000000001  demo_admin
--   20000000-0000-0000-0000-000000000001  demo_owner     Botica del Pueblo, La Paz
--   20000000-0000-0000-0000-000000000002  demo_pharma    La Paz pharmacist
--   20000000-0000-0000-0000-000000000003  demo_staff     La Paz staff
--   20000000-0000-0000-0000-000000000004  demo_pending   Molo, waiting for approval
--   20000000-0000-0000-0000-000000000005  demo_jaro      Generika Drugstore, Jaro
--   20000000-0000-0000-0000-000000000006  demo_renew     Southmed Pharmacy, offline for LTO renewal
--   30000000-0000-0000-0000-000000000001  juan@demo.meditech.dev
--   30000000-0000-0000-0000-000000000002  luke@demo.meditech.dev

-- ===== Remove the previous demo rows =====
alter table public.audit_records disable trigger audit_records_locked;
alter table public.audit_records disable trigger audit_records_no_truncate;
alter table public.activity_log disable trigger activity_log_locked;
alter table public.activity_log disable trigger activity_log_no_truncate;
alter table public.verification_checks disable trigger verification_checks_locked;

do $$
declare
  demo_users uuid[] := array[
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000003',
    '20000000-0000-0000-0000-000000000004',
    '20000000-0000-0000-0000-000000000005',
    '20000000-0000-0000-0000-000000000006',
    '30000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000002'
  ]::uuid[];
  demo_branches uuid[] := array[
    'b0000000-0000-0000-0000-000000000001',
    'b0000000-0000-0000-0000-000000000002',
    'b0000000-0000-0000-0000-000000000003',
    'b0000000-0000-0000-0000-000000000004'
  ]::uuid[];
  demo_meds uuid[] := array[
    '40000000-0000-0000-0000-000000000001',
    '40000000-0000-0000-0000-000000000002',
    '40000000-0000-0000-0000-000000000003',
    '40000000-0000-0000-0000-000000000004',
    '40000000-0000-0000-0000-000000000005',
    '40000000-0000-0000-0000-000000000006',
    '40000000-0000-0000-0000-000000000007',
    '40000000-0000-0000-0000-000000000008',
    '40000000-0000-0000-0000-000000000009',
    '40000000-0000-0000-0000-000000000010',
    '40000000-0000-0000-0000-000000000011',
    '40000000-0000-0000-0000-000000000012'
  ]::uuid[];
  demo_regs uuid[] := array[
    'd0000000-0000-0000-0000-000000000001',
    'd0000000-0000-0000-0000-000000000002',
    'd0000000-0000-0000-0000-000000000003',
    'd0000000-0000-0000-0000-000000000004',
    'd0000000-0000-0000-0000-000000000005',
    'd0000000-0000-0000-0000-000000000006',
    'd0000000-0000-0000-0000-000000000007',
    'd0000000-0000-0000-0000-000000000008',
    'd0000000-0000-0000-0000-000000000009',
    'd0000000-0000-0000-0000-000000000010',
    'd0000000-0000-0000-0000-000000000011',
    'd0000000-0000-0000-0000-000000000012'
  ]::uuid[];
begin
  delete from public.notifications where recipient_id = any (demo_users);
  delete from public.reservation_status_history
    where reservation_id in (
      select id from public.reservations
      where customer_id = any (demo_users) or branch_id = any (demo_branches)
    );
  delete from public.reservation_items
    where reservation_id in (
      select id from public.reservations
      where customer_id = any (demo_users) or branch_id = any (demo_branches)
    );
  delete from public.pickup_codes
    where reservation_id in (
      select id from public.reservations
      where customer_id = any (demo_users) or branch_id = any (demo_branches)
    );
  delete from public.reservation_prescriptions
    where reservation_id in (
      select id from public.reservations
      where customer_id = any (demo_users) or branch_id = any (demo_branches)
    );
  delete from public.reservations
    where customer_id = any (demo_users) or branch_id = any (demo_branches);

  delete from public.cart_items
    where customer_id = any (demo_users)
       or medicine_id = any (demo_meds)
       or customer_id in (select customer_id from public.carts where branch_id = any (demo_branches));
  delete from public.cart_prescription_files
    where customer_id = any (demo_users)
       or customer_id in (select customer_id from public.carts where branch_id = any (demo_branches));
  delete from public.carts
    where customer_id = any (demo_users) or branch_id = any (demo_branches);

  delete from public.inventory_import_rows
    where batch_id in (select id from public.inventory_import_batches where branch_id = any (demo_branches));
  delete from public.inventory_import_batches where branch_id = any (demo_branches);

  delete from public.medicine_requests where branch_id = any (demo_branches);
  delete from public.lto_renewals where branch_id = any (demo_branches);
  delete from public.branch_documents where branch_id = any (demo_branches);
  delete from public.inventory_items where branch_id = any (demo_branches) or medicine_id = any (demo_meds);
  delete from public.verification_checks
    where checked_by = any (demo_users)
       or (subject_type = 'branch' and subject_id = any (demo_branches))
       or (subject_type = 'drug_registration' and subject_id = any (demo_regs));
  delete from public.activity_log
    where branch_id = any (demo_branches) or actor_id = any (demo_users);
  delete from public.audit_records
    where actor_id = any (demo_users)
       or record_ref in ('demo_admin', 'demo_pharma', 'demo_staff', 'LTO-2024000001001');
  delete from public.reservation_status_history where actor_id = any (demo_users);
  delete from public.ai_daily_usage where account_id = any (demo_users);

  update public.branches set claimed_osm_listing_id = null where id = any (demo_branches);
  update public.osm_listings set replaced_by_branch_id = null
    where id in (
      'e0000000-0000-0000-0000-000000000001',
      'e0000000-0000-0000-0000-000000000002',
      'e0000000-0000-0000-0000-000000000003',
      'e0000000-0000-0000-0000-000000000004',
      'e0000000-0000-0000-0000-000000000005'
    )
    or replaced_by_branch_id = any (demo_branches)
    or osm_id in (
      'node/41892014', 'way/9823411', 'node/77312098', 'node/55120987', 'way/33219804'
    );
  delete from public.osm_listings
    where id in (
      'e0000000-0000-0000-0000-000000000001',
      'e0000000-0000-0000-0000-000000000002',
      'e0000000-0000-0000-0000-000000000003',
      'e0000000-0000-0000-0000-000000000004',
      'e0000000-0000-0000-0000-000000000005'
    )
    or osm_id in (
      'node/41892014', 'way/9823411', 'node/77312098', 'node/55120987', 'way/33219804'
    );

  -- Earlier demo catalogues used this pack note and random ids.
  delete from public.cart_items
    where medicine_id in (select id from public.medicines where pack_description = 'DEMO DATA');
  delete from public.reservation_items
    where medicine_id in (select id from public.medicines where pack_description = 'DEMO DATA');
  delete from public.inventory_items
    where medicine_id in (select id from public.medicines where pack_description = 'DEMO DATA');
  delete from public.inventory_import_rows
    where matched_medicine_id in (select id from public.medicines where pack_description = 'DEMO DATA');
  update public.medicine_requests set resolved_medicine_id = null
    where resolved_medicine_id in (select id from public.medicines where pack_description = 'DEMO DATA');
  delete from public.medicines where pack_description = 'DEMO DATA';

  delete from public.staff_members where account_id = any (demo_users) or branch_id = any (demo_branches);
  delete from public.branch_hours where branch_id = any (demo_branches);
  delete from public.branches where id = any (demo_branches);
  delete from public.medicines where id = any (demo_meds);
  delete from public.drug_registrations where id = any (demo_regs);

  -- Drop links from rows that belong to someone else, so the demo accounts can be replaced.
  update public.inventory_items set updated_by = null where updated_by = any (demo_users);
  update public.branch_documents set uploaded_by = null where uploaded_by = any (demo_users);
  update public.reservations set confirmed_by = null where confirmed_by = any (demo_users);
  update public.reservations set ready_by = null where ready_by = any (demo_users);
  update public.reservations set completed_by = null where completed_by = any (demo_users);
  update public.reservations set closed_by = null where closed_by = any (demo_users);
  update public.medicine_requests set resolved_by = null where resolved_by = any (demo_users);
  delete from public.medicine_requests where requested_by = any (demo_users);
  update public.lto_renewals set reviewed_by = null where reviewed_by = any (demo_users);
  delete from public.lto_renewals where submitted_by = any (demo_users);
  perform set_config('meditech.prc_license_update', '1', true);
  update public.staff_members
    set license_verified_by = null, license_verified_at = null
    where license_verified_by = any (demo_users)
      and account_id <> all (demo_users);

  delete from public.customer_saved_addresses where account_id = any (demo_users);
  delete from public.customer_notification_preferences where account_id = any (demo_users);
  delete from public.customer_profiles where account_id = any (demo_users);
  delete from public.admins where account_id = any (demo_users);
  delete from public.auth_attempts where account_id = any (demo_users);
  delete from public.accounts where id = any (demo_users);
end
$$;

do $$
declare
  demo_ids text[] := array[
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000003',
    '20000000-0000-0000-0000-000000000004',
    '20000000-0000-0000-0000-000000000005',
    '20000000-0000-0000-0000-000000000006',
    '30000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000002'
  ];
  auth_table text;
begin
  -- Session tables differ slightly between Supabase versions. Skip any that are absent.
  foreach auth_table in array array['refresh_tokens', 'sessions', 'mfa_factors', 'one_time_tokens']
  loop
    begin
      execute format('delete from auth.%I where user_id::text = any ($1)', auth_table)
        using demo_ids;
    exception
      when undefined_table or undefined_column then null;
    end;
  end loop;

  delete from auth.identities where user_id::text = any (demo_ids);
  delete from auth.users where id::text = any (demo_ids);
end
$$;

alter table public.audit_records enable trigger audit_records_locked;
alter table public.audit_records enable trigger audit_records_no_truncate;
alter table public.activity_log enable trigger activity_log_locked;
alter table public.activity_log enable trigger activity_log_no_truncate;
alter table public.verification_checks enable trigger verification_checks_locked;

-- ===== Sign-ins (password Demo1234) =====
create or replace function pg_temp.demo_user(p_id uuid, p_email text)
returns void
language plpgsql
as $$
begin
  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, recovery_token, email_change_token_new, email_change)
  values (
    '00000000-0000-0000-0000-000000000000', p_id, 'authenticated', 'authenticated', p_email,
    extensions.crypt('Demo1234', extensions.gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', '');

  insert into auth.identities (
    id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (
    gen_random_uuid(), p_id, p_id::text,
    jsonb_build_object('sub', p_id::text, 'email', p_email, 'email_verified', true),
    'email', now(), now(), now());
end
$$;

select pg_temp.demo_user('10000000-0000-0000-0000-000000000001', 'admin@demo.meditech.dev');
select pg_temp.demo_user('20000000-0000-0000-0000-000000000001', 'owner@demo.meditech.dev');
select pg_temp.demo_user('20000000-0000-0000-0000-000000000002', 'pharmacist@demo.meditech.dev');
select pg_temp.demo_user('20000000-0000-0000-0000-000000000003', 'staff@demo.meditech.dev');
select pg_temp.demo_user('20000000-0000-0000-0000-000000000004', 'pending.owner@demo.meditech.dev');
select pg_temp.demo_user('20000000-0000-0000-0000-000000000005', 'jaro.owner@demo.meditech.dev');
select pg_temp.demo_user('20000000-0000-0000-0000-000000000006', 'renew.owner@demo.meditech.dev');
select pg_temp.demo_user('30000000-0000-0000-0000-000000000001', 'juan@demo.meditech.dev');
select pg_temp.demo_user('30000000-0000-0000-0000-000000000002', 'luke@demo.meditech.dev');

-- ===== Accounts, roles, and customer profiles =====
insert into public.accounts (id, account_type, username, state) values
  ('10000000-0000-0000-0000-000000000001', 'admin', 'demo_admin', 'active'),
  ('20000000-0000-0000-0000-000000000001', 'staff', 'demo_owner', 'active'),
  ('20000000-0000-0000-0000-000000000002', 'staff', 'demo_pharma', 'active'),
  ('20000000-0000-0000-0000-000000000003', 'staff', 'demo_staff', 'active'),
  ('20000000-0000-0000-0000-000000000004', 'staff', 'demo_pending', 'pending_approval'),
  ('20000000-0000-0000-0000-000000000005', 'staff', 'demo_jaro', 'active'),
  ('20000000-0000-0000-0000-000000000006', 'staff', 'demo_renew', 'suspended'),
  ('30000000-0000-0000-0000-000000000001', 'customer', null, 'active'),
  ('30000000-0000-0000-0000-000000000002', 'customer', null, 'active');

insert into public.admins (account_id, display_name)
values ('10000000-0000-0000-0000-000000000001', 'Andrea Cruz');

insert into public.customer_profiles
  (account_id, first_name, middle_name, last_name, mobile, email, birthdate, consent_version)
values
  ('30000000-0000-0000-0000-000000000001', 'Juan', 'Reyes', 'Dela Cruz', '09170000001',
   'juan@demo.meditech.dev', '1995-06-15', 'v1'),
  ('30000000-0000-0000-0000-000000000002', 'Luke', 'Santos', 'Fernandez', '09170000002',
   'luke@demo.meditech.dev', '1998-02-03', 'v1');

insert into public.customer_saved_addresses
  (id, account_id, label, line1, line2, city, province, postal_code, is_default)
values
  ('a1000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001',
   'Home', '18 Huervana Street', 'La Paz', 'Iloilo City', 'Iloilo', '5000', true),
  ('a1000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000002',
   'Dorm', 'Unit 4B, Lopez Jaena Street', 'Jaro', 'Iloilo City', 'Iloilo', '5000', true);

insert into public.customer_notification_preferences (account_id, push_enabled, email_enabled, sms_enabled)
values
  ('30000000-0000-0000-0000-000000000001', true, true, false),
  ('30000000-0000-0000-0000-000000000002', true, false, false);

-- One wrong password on the staff account, not enough to lock sign-in.
insert into public.auth_attempts (account_id, failed_count, first_failed_at)
values ('20000000-0000-0000-0000-000000000003', 1, timestamptz '2026-11-27 08:12:00+00');

-- Juan has already asked the assistant a few questions today.
insert into public.ai_daily_usage (account_id, used_on, message_count)
values ('30000000-0000-0000-0000-000000000001', public.app_today(), 3);

-- ===== Pharmacies (Iloilo City only) =====
-- La Paz and Jaro are live. Molo is waiting for FDA approval.
-- Southmed in Mandurriao is offline so the owner can demonstrate LTO renewal.
insert into public.branches
  (id, pharmacy_name, branch_name, address, contact_number, email,
   latitude, longitude, lto_number, lto_expiry, status, approved_at,
   rejection_reason, deactivation_reason)
values
  ('b0000000-0000-0000-0000-000000000001', 'Botica del Pueblo', 'La Paz',
   '12 Rizal Street, La Paz, Iloilo City', '0333201101', 'lapaz@boticadelpueblo.ph',
   10.720200, 122.562100, 'LTO-2024000001001', '2028-12-31', 'active', timestamptz '2026-01-15 02:00:00+00',
   null, null),
  ('b0000000-0000-0000-0000-000000000002', 'Generika Drugstore', 'Jaro',
   '45 Lopez Jaena Street, Jaro, Iloilo City', '0333202202', 'jaro@generika.ph',
   10.727500, 122.557700, 'LTO-2024000001002', '2028-06-30', 'active', timestamptz '2026-02-02 02:00:00+00',
   null, null),
  ('b0000000-0000-0000-0000-000000000003', 'Molo Community Pharmacy', 'Molo',
   '8 Molo Plaza, Molo, Iloilo City', '0333373303', 'molo@communitypharmacy.ph',
   10.696900, 122.544600, 'LTO-2025000001003', '2028-09-30', 'pending_approval', null,
   null, null),
  ('b0000000-0000-0000-0000-000000000004', 'Southmed Pharmacy', 'Mandurriao',
   '21 Q. Abeto Street, Mandurriao, Iloilo City', '0333214404', 'mandurriao@southmed.ph',
   10.712800, 122.545900, 'LTO-2023000001004', '2026-10-31', 'inactive', timestamptz '2025-11-01 02:00:00+00',
   null, 'License to Operate expired on 31 Oct 2026.');

-- Open 7:00 AM to 9:00 PM, closed Sunday for La Paz. Jaro is open every day.
insert into public.branch_hours (branch_id, weekday, opens_at, closes_at, is_closed)
select 'b0000000-0000-0000-0000-000000000001', d,
       case when d = 0 then null else '07:00'::time end,
       case when d = 0 then null else '21:00'::time end,
       d = 0
from generate_series(0, 6) as d;

insert into public.branch_hours (branch_id, weekday, opens_at, closes_at, is_closed)
select b, d, '08:00', '21:00', false
from unnest(array[
  'b0000000-0000-0000-0000-000000000002',
  'b0000000-0000-0000-0000-000000000003',
  'b0000000-0000-0000-0000-000000000004'
]::uuid[]) as b,
     generate_series(0, 6) as d;

-- ===== Staff =====
insert into public.staff_members
  (account_id, branch_id, role, first_name, middle_name, last_name, mobile,
   prc_license_no, prc_license_expiry, license_status, license_verified_by, license_verified_at)
values
  ('20000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001',
   'owner', 'Maria', 'Lopez', 'Santos', '09181230001', null, null, 'none', null, null),
  ('20000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000001',
   'pharmacist', 'Jose', 'Rizal', 'Reyes', '09181230002', '0123456', '2030-12-31', 'verified',
   '20000000-0000-0000-0000-000000000001', timestamptz '2026-03-01 02:00:00+00'),
  ('20000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000001',
   'staff', 'Ana', 'Garcia', 'Lim', '09181230003', null, null, 'none', null, null),
  ('20000000-0000-0000-0000-000000000004', 'b0000000-0000-0000-0000-000000000003',
   'owner', 'Rosa', 'Diaz', 'Villareal', '09181230004', null, null, 'none', null, null),
  ('20000000-0000-0000-0000-000000000005', 'b0000000-0000-0000-0000-000000000002',
   'owner', 'Paolo', 'Mendez', 'Navarro', '09181230005', '7654321', '2029-08-15', 'verified',
   '20000000-0000-0000-0000-000000000005', timestamptz '2026-02-10 02:00:00+00'),
  ('20000000-0000-0000-0000-000000000006', 'b0000000-0000-0000-0000-000000000004',
   'owner', 'Elena', 'Torres', 'Bautista', '09181230006', null, null, 'none', null, null);

insert into public.branch_documents
  (id, branch_id, kind, storage_path, mime_type, size_bytes, uploaded_by)
values
  ('f0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001', 'lto',
   'b0000000-0000-0000-0000-000000000001/lto/lto-2024000001001.pdf', 'application/pdf', 248320,
   '20000000-0000-0000-0000-000000000001'),
  ('f0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000001', 'storefront',
   'b0000000-0000-0000-0000-000000000001/storefront/la-paz-front.jpg', 'image/jpeg', 410112,
   '20000000-0000-0000-0000-000000000001'),
  ('f0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000002', 'lto',
   'b0000000-0000-0000-0000-000000000002/lto/lto-2024000001002.pdf', 'application/pdf', 221184,
   '20000000-0000-0000-0000-000000000005');

-- ===== Catalogue: Philippine medicines customers can search =====
-- image_path is the object name inside the public medicine-images bucket.
-- The picture file itself is not stored in git; the card still has a stable path.
insert into public.drug_registrations
  (id, registration_number, generic_name, brand_name, strength, dosage_form_id, manufacturer, is_rx)
select v.id, v.reg_no, v.generic, v.brand, v.strength, f.id, v.maker, v.rx
from (values
  ('d0000000-0000-0000-0000-000000000001'::uuid, 'DR-XY45821', 'Paracetamol', 'Biogesic', '500 mg', 'Tablet', 'Unilab', false),
  ('d0000000-0000-0000-0000-000000000002'::uuid, 'DR-XY12904', 'Amoxicillin', 'Himox', '500 mg', 'Capsule', 'Unilab', true),
  ('d0000000-0000-0000-0000-000000000003'::uuid, 'DR-XY33017', 'Losartan', 'Lifezar', '50 mg', 'Tablet', 'Unilab', true),
  ('d0000000-0000-0000-0000-000000000004'::uuid, 'DR-XY77410', 'Cetirizine', 'Alnix', '10 mg', 'Tablet', 'Unilab', false),
  ('d0000000-0000-0000-0000-000000000005'::uuid, 'DR-XY22088', 'Metformin', 'Glumet', '500 mg', 'Tablet', 'Unilab', true),
  ('d0000000-0000-0000-0000-000000000006'::uuid, 'DR-XY66125', 'Mefenamic Acid', 'Dolfenal', '500 mg', 'Tablet', 'Unilab', false),
  ('d0000000-0000-0000-0000-000000000007'::uuid, 'DR-XY90833', 'Amlodipine', 'Amvasc', '5 mg', 'Tablet', 'Therapharma', true),
  ('d0000000-0000-0000-0000-000000000008'::uuid, 'DR-XY44102', 'Ibuprofen + Paracetamol', 'Alaxan FR', '200 mg/325 mg', 'Tablet', 'Unilab', false),
  ('d0000000-0000-0000-0000-000000000009'::uuid, 'DR-XY55219', 'Phenylephrine + Chlorphenamine + Paracetamol', 'Neozep Forte', '10 mg/2 mg/500 mg', 'Tablet', 'Unilab', false),
  ('d0000000-0000-0000-0000-000000000010'::uuid, 'DR-XY11876', 'Paracetamol', 'Biogesic', '120 mg/5 mL', 'Syrup', 'Unilab', false),
  ('d0000000-0000-0000-0000-000000000011'::uuid, 'DR-XY67340', 'Carbocisteine', 'Solmux', '500 mg', 'Capsule', 'Unilab', false),
  ('d0000000-0000-0000-0000-000000000012'::uuid, 'DR-XY30051', 'Salbutamol', 'Asmalin', '2 mg/5 mL', 'Syrup', 'Pediatrica', true)
) as v(id, reg_no, generic, brand, strength, form, maker, rx)
join public.dosage_forms f on f.name = v.form;

insert into public.medicines
  (id, registration_id, brand_name, generic_name, strength, dosage_form_id, unit_sold_id,
   pack_description, is_rx, status, image_path, deactivation_reason)
select v.id, v.reg_id, r.brand_name, r.generic_name, r.strength, r.dosage_form_id, u.id,
       v.pack, r.is_rx, v.status::public.medicine_status, v.image_path, v.reason
from (values
  ('40000000-0000-0000-0000-000000000001'::uuid, 'd0000000-0000-0000-0000-000000000001'::uuid, 'tablet', 'Box of 20 tablets', 'active', 'catalogue/biogesic-500-tablet.jpg', null),
  ('40000000-0000-0000-0000-000000000002'::uuid, 'd0000000-0000-0000-0000-000000000002'::uuid, 'capsule', 'Box of 21 capsules', 'active', 'catalogue/himox-500-capsule.jpg', null),
  ('40000000-0000-0000-0000-000000000003'::uuid, 'd0000000-0000-0000-0000-000000000003'::uuid, 'tablet', 'Box of 30 tablets', 'active', 'catalogue/lifezar-50-tablet.jpg', null),
  ('40000000-0000-0000-0000-000000000004'::uuid, 'd0000000-0000-0000-0000-000000000004'::uuid, 'tablet', 'Box of 10 tablets', 'active', 'catalogue/alnix-10-tablet.jpg', null),
  ('40000000-0000-0000-0000-000000000005'::uuid, 'd0000000-0000-0000-0000-000000000005'::uuid, 'tablet', 'Box of 30 tablets', 'active', 'catalogue/glumet-500-tablet.jpg', null),
  ('40000000-0000-0000-0000-000000000006'::uuid, 'd0000000-0000-0000-0000-000000000006'::uuid, 'tablet', 'Box of 20 tablets', 'active', 'catalogue/dolfenal-500-tablet.jpg', null),
  ('40000000-0000-0000-0000-000000000007'::uuid, 'd0000000-0000-0000-0000-000000000007'::uuid, 'tablet', 'Box of 30 tablets', 'active', 'catalogue/amvasc-5-tablet.jpg', null),
  ('40000000-0000-0000-0000-000000000008'::uuid, 'd0000000-0000-0000-0000-000000000008'::uuid, 'tablet', 'Box of 20 tablets', 'active', 'catalogue/alaxan-fr-tablet.jpg', null),
  ('40000000-0000-0000-0000-000000000009'::uuid, 'd0000000-0000-0000-0000-000000000009'::uuid, 'tablet', 'Box of 20 tablets', 'active', 'catalogue/neozep-forte-tablet.jpg', null),
  ('40000000-0000-0000-0000-000000000010'::uuid, 'd0000000-0000-0000-0000-000000000010'::uuid, 'bottle', '60 mL bottle', 'active', 'catalogue/biogesic-syrup-60ml.jpg', null),
  ('40000000-0000-0000-0000-000000000011'::uuid, 'd0000000-0000-0000-0000-000000000011'::uuid, 'capsule', 'Box of 10 capsules', 'inactive', 'catalogue/solmux-500-capsule.jpg', 'Manufacturer asked pharmacies to hold this pack.'),
  ('40000000-0000-0000-0000-000000000012'::uuid, 'd0000000-0000-0000-0000-000000000012'::uuid, 'bottle', '60 mL bottle', 'draft', 'catalogue/asmalin-syrup-60ml.jpg', null)
) as v(id, reg_id, unit, pack, status, image_path, reason)
join public.drug_registrations r on r.id = v.reg_id
join public.units u on u.name = v.unit;

-- FDA checks that let the admin screen show a current match for live pharmacies and medicines.
insert into public.verification_checks
  (id, subject_type, subject_id, checked_number, checked_details, result, notes, checked_by, checked_by_label, checked_at)
values
  ('c0000000-0000-0000-0000-000000000001', 'branch', 'b0000000-0000-0000-0000-000000000001',
   'LTO-2024000001001',
   jsonb_build_object('pharmacy_name', 'Botica del Pueblo', 'address', '12 Rizal Street, La Paz, Iloilo City', 'lto_expiry', '2028-12-31'),
   'matched', 'Checked against the FDA portal on 15 Jan 2026.',
   '10000000-0000-0000-0000-000000000001', 'Andrea Cruz', timestamptz '2026-01-15 03:10:00+00'),
  ('c0000000-0000-0000-0000-000000000002', 'branch', 'b0000000-0000-0000-0000-000000000002',
   'LTO-2024000001002',
   jsonb_build_object('pharmacy_name', 'Generika Drugstore', 'address', '45 Lopez Jaena Street, Jaro, Iloilo City', 'lto_expiry', '2028-06-30'),
   'matched', 'Checked against the FDA portal on 2 Feb 2026.',
   '10000000-0000-0000-0000-000000000001', 'Andrea Cruz', timestamptz '2026-02-02 03:20:00+00'),
  ('c0000000-0000-0000-0000-000000000003', 'branch', 'b0000000-0000-0000-0000-000000000004',
   'LTO-2023000001004',
   jsonb_build_object('pharmacy_name', 'Southmed Pharmacy', 'address', '21 Q. Abeto Street, Mandurriao, Iloilo City', 'lto_expiry', '2026-10-31'),
   'expired', 'The License to Operate on file has expired.',
   '10000000-0000-0000-0000-000000000001', 'Andrea Cruz', timestamptz '2026-11-02 03:00:00+00');

insert into public.verification_checks
  (subject_type, subject_id, checked_number, checked_details, result, notes, checked_by, checked_by_label, checked_at)
select 'drug_registration', r.id, r.registration_number,
       jsonb_build_object('generic_name', r.generic_name, 'strength', r.strength, 'dosage_form_id', r.dosage_form_id),
       'matched', 'Registration details match the FDA record.',
       '10000000-0000-0000-0000-000000000001', 'Andrea Cruz', timestamptz '2026-03-12 04:00:00+00'
from public.drug_registrations r
where r.id in (
  'd0000000-0000-0000-0000-000000000001',
  'd0000000-0000-0000-0000-000000000002',
  'd0000000-0000-0000-0000-000000000003',
  'd0000000-0000-0000-0000-000000000004',
  'd0000000-0000-0000-0000-000000000005',
  'd0000000-0000-0000-0000-000000000006',
  'd0000000-0000-0000-0000-000000000007',
  'd0000000-0000-0000-0000-000000000008',
  'd0000000-0000-0000-0000-000000000009',
  'd0000000-0000-0000-0000-000000000010',
  'd0000000-0000-0000-0000-000000000011'
);

-- ===== Stock =====
-- La Paz shows every customer label: available, low, unavailable, unconfirmed, and expiring.
insert into public.inventory_items
  (id, branch_id, medicine_id, stock_quantity, held_quantity, price_per_unit, low_stock_threshold,
   nearest_expiry, out_of_stock_flag, stock_confirmed_at, updated_by)
values
  ('50000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001',
   240, 0, 4.50, 20, date '2027-08-26', false, now(), '20000000-0000-0000-0000-000000000003'),
  ('50000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000002',
   96, 21, 12.00, 20, date '2027-03-15', false, now(), '20000000-0000-0000-0000-000000000002'),
  ('50000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000003',
   50, 0, 18.00, 10, date '2027-06-30', false, now(), '20000000-0000-0000-0000-000000000003'),
  ('50000000-0000-0000-0000-000000000004', 'b0000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000004',
   60, 0, 7.00, 10, date '2027-01-20', false, now() - interval '10 days', '20000000-0000-0000-0000-000000000003'),
  ('50000000-0000-0000-0000-000000000005', 'b0000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000005',
   8, 0, 6.00, 10, date '2027-05-01', true, now(), '20000000-0000-0000-0000-000000000003'),
  ('50000000-0000-0000-0000-000000000006', 'b0000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000006',
   300, 8, 3.00, 20, date '2027-09-10', false, now(), '20000000-0000-0000-0000-000000000003'),
  ('50000000-0000-0000-0000-000000000007', 'b0000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000007',
   15, 0, 9.50, 20, date '2027-04-12', false, now(), '20000000-0000-0000-0000-000000000003'),
  ('50000000-0000-0000-0000-000000000008', 'b0000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000008',
   40, 0, 8.00, 20, current_date + 30, false, now(), '20000000-0000-0000-0000-000000000003');

-- Jaro prices differ so patients can compare the same medicine.
insert into public.inventory_items
  (id, branch_id, medicine_id, stock_quantity, held_quantity, price_per_unit, low_stock_threshold,
   nearest_expiry, stock_confirmed_at, updated_by)
values
  ('50000000-0000-0000-0000-000000000011', 'b0000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000001',
   18, 0, 4.25, 20, date '2027-07-01', now(), '20000000-0000-0000-0000-000000000005'),
  ('50000000-0000-0000-0000-000000000012', 'b0000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000002',
   140, 0, 11.50, 20, date '2027-04-18', now(), '20000000-0000-0000-0000-000000000005'),
  ('50000000-0000-0000-0000-000000000013', 'b0000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000009',
   200, 0, 6.50, 20, date '2027-11-02', now(), '20000000-0000-0000-0000-000000000005'),
  ('50000000-0000-0000-0000-000000000014', 'b0000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000010',
   40, 0, 110.00, 5, date '2027-02-28', now(), '20000000-0000-0000-0000-000000000005');

-- One spreadsheet import still in review, and one that was published.
insert into public.inventory_import_batches
  (id, branch_id, created_by, file_name, file_type, file_size_bytes, status,
   total_rows, valid_rows, error_rows, published_at)
values
  ('91000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001',
   '20000000-0000-0000-0000-000000000003', 'la-paz-november-count.csv', 'csv', 1840,
   'reviewing', 2, 1, 1, null),
  ('91000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000002',
   '20000000-0000-0000-0000-000000000005', 'jaro-opening-stock.xlsx', 'xlsx', 6240,
   'published', 2, 2, 0, timestamptz '2026-02-03 06:00:00+00');

insert into public.inventory_import_rows
  (batch_id, source_row_number, raw_data, medicine_label, stock_quantity, price_per_unit,
   low_stock_threshold, nearest_expiry, matched_medicine_id, errors, warnings)
values
  ('91000000-0000-0000-0000-000000000001', 2,
   '{"medicine":"Biogesic 500 mg","stock":"260","price":"4.50"}'::jsonb,
   'Biogesic 500 mg Tablet', 260, 4.50, 20, date '2027-08-26',
   '40000000-0000-0000-0000-000000000001', '{}', '{}'),
  ('91000000-0000-0000-0000-000000000001', 3,
   '{"medicine":"Unknown cough syrup","stock":"12","price":"0"}'::jsonb,
   'Unknown cough syrup', 12, null, 5, null, null,
   array['Price must be greater than 0.', 'Medicine is not in the catalogue.'], '{}'),
  ('91000000-0000-0000-0000-000000000002', 2,
   '{"medicine":"Biogesic","stock":"18","price":"4.25"}'::jsonb,
   'Biogesic 500 mg Tablet', 18, 4.25, 20, date '2027-07-01',
   '40000000-0000-0000-0000-000000000001', '{}', '{}'),
  ('91000000-0000-0000-0000-000000000002', 3,
   '{"medicine":"Neozep Forte","stock":"200","price":"6.50"}'::jsonb,
   'Neozep Forte Tablet', 200, 6.50, 20, date '2027-11-02',
   '40000000-0000-0000-0000-000000000009', '{}', '{}');

-- ===== Reservations =====
-- Statuses cover the pharmacy queue: pending, confirmed, ready, completed, and rejected.
insert into public.reservations
  (id, reference_no, customer_id, branch_id, status, has_rx, total_amount,
   submitted_at, expires_at, confirmed_at, confirmed_by, ready_at, ready_by,
   completed_at, completed_by, closed_reason, closed_by, idempotency_key)
values
  ('90000000-0000-0000-0000-000000000001', 'RM-112826-0001',
   '30000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001',
   'pending', false, 45.00,
   timestamptz '2026-11-28 01:00:00+00', timestamptz '2026-12-05 01:00:00+00',
   null, null, null, null, null, null, null, null,
   '80000000-0000-0000-0000-000000000001'),
  ('90000000-0000-0000-0000-000000000002', 'RM-112626-0002',
   '30000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001',
   'confirmed', true, 252.00,
   timestamptz '2026-11-26 02:00:00+00', timestamptz '2026-12-03 02:00:00+00',
   timestamptz '2026-11-26 04:00:00+00', '20000000-0000-0000-0000-000000000002',
   null, null, null, null, null, null,
   '80000000-0000-0000-0000-000000000002'),
  ('90000000-0000-0000-0000-000000000003', 'RM-112526-0003',
   '30000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000001',
   'ready_for_pickup', false, 24.00,
   timestamptz '2026-11-25 03:00:00+00', timestamptz '2026-12-02 03:00:00+00',
   timestamptz '2026-11-25 05:00:00+00', '20000000-0000-0000-0000-000000000002',
   timestamptz '2026-11-26 01:30:00+00', '20000000-0000-0000-0000-000000000003',
   null, null, null, null,
   '80000000-0000-0000-0000-000000000003'),
  ('90000000-0000-0000-0000-000000000004', 'RM-111826-0004',
   '30000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000001',
   'completed', true, 540.00,
   timestamptz '2026-11-18 02:00:00+00', timestamptz '2026-11-25 02:00:00+00',
   timestamptz '2026-11-18 04:00:00+00', '20000000-0000-0000-0000-000000000002',
   timestamptz '2026-11-19 01:00:00+00', '20000000-0000-0000-0000-000000000003',
   timestamptz '2026-11-19 06:00:00+00', '20000000-0000-0000-0000-000000000002',
   null, null,
   '80000000-0000-0000-0000-000000000004'),
  ('90000000-0000-0000-0000-000000000005', 'RM-112026-0005',
   '30000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001',
   'rejected', true, 47.50,
   timestamptz '2026-11-20 01:00:00+00', timestamptz '2026-11-27 01:00:00+00',
   null, null, null, null, null, null,
   'Prescription photo is unreadable.', '20000000-0000-0000-0000-000000000002',
   '80000000-0000-0000-0000-000000000005');

insert into public.reservation_items
  (reservation_id, line_no, medicine_id, inventory_item_id, quantity, held_quantity,
   brand_name, generic_name, strength, dosage_form, unit_sold, is_rx, unit_price)
values
  ('90000000-0000-0000-0000-000000000001', 1, '40000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000001',
   10, 0, 'Biogesic', 'Paracetamol', '500 mg', 'Tablet', 'tablet', false, 4.50),
  ('90000000-0000-0000-0000-000000000002', 1, '40000000-0000-0000-0000-000000000002', '50000000-0000-0000-0000-000000000002',
   21, 21, 'Himox', 'Amoxicillin', '500 mg', 'Capsule', 'capsule', true, 12.00),
  ('90000000-0000-0000-0000-000000000003', 1, '40000000-0000-0000-0000-000000000006', '50000000-0000-0000-0000-000000000006',
   8, 8, 'Dolfenal', 'Mefenamic Acid', '500 mg', 'Tablet', 'tablet', false, 3.00),
  ('90000000-0000-0000-0000-000000000004', 1, '40000000-0000-0000-0000-000000000003', '50000000-0000-0000-0000-000000000003',
   30, 0, 'Lifezar', 'Losartan', '50 mg', 'Tablet', 'tablet', true, 18.00),
  ('90000000-0000-0000-0000-000000000005', 1, '40000000-0000-0000-0000-000000000007', '50000000-0000-0000-0000-000000000007',
   5, 0, 'Amvasc', 'Amlodipine', '5 mg', 'Tablet', 'tablet', true, 9.50);

insert into public.pickup_codes (reservation_id, code_suffix)
values
  ('90000000-0000-0000-0000-000000000002', 'K7NP'),
  ('90000000-0000-0000-0000-000000000003', 'M4QX'),
  ('90000000-0000-0000-0000-000000000004', 'H8RT');

update public.pickup_codes
set used_at = timestamptz '2026-11-19 06:00:00+00'
where reservation_id = '90000000-0000-0000-0000-000000000004';

insert into public.reservation_prescriptions
  (reservation_id, storage_path, mime_type, size_bytes, uploaded_at)
values
  ('90000000-0000-0000-0000-000000000002',
   '30000000-0000-0000-0000-000000000001/90000000-0000-0000-0000-000000000002/rx.jpg',
   'image/jpeg', 180224, timestamptz '2026-11-26 01:50:00+00');

insert into public.reservation_status_history
  (reservation_id, from_status, to_status, actor_id, actor_role, reason, created_at)
values
  ('90000000-0000-0000-0000-000000000001', null, 'pending',
   '30000000-0000-0000-0000-000000000001', 'customer', null, timestamptz '2026-11-28 01:00:00+00'),
  ('90000000-0000-0000-0000-000000000002', null, 'pending',
   '30000000-0000-0000-0000-000000000001', 'customer', null, timestamptz '2026-11-26 02:00:00+00'),
  ('90000000-0000-0000-0000-000000000002', 'pending', 'confirmed',
   '20000000-0000-0000-0000-000000000002', 'pharmacist', null, timestamptz '2026-11-26 04:00:00+00'),
  ('90000000-0000-0000-0000-000000000003', null, 'pending',
   '30000000-0000-0000-0000-000000000002', 'customer', null, timestamptz '2026-11-25 03:00:00+00'),
  ('90000000-0000-0000-0000-000000000003', 'pending', 'confirmed',
   '20000000-0000-0000-0000-000000000002', 'pharmacist', null, timestamptz '2026-11-25 05:00:00+00'),
  ('90000000-0000-0000-0000-000000000003', 'confirmed', 'ready_for_pickup',
   '20000000-0000-0000-0000-000000000003', 'staff', null, timestamptz '2026-11-26 01:30:00+00'),
  ('90000000-0000-0000-0000-000000000004', null, 'pending',
   '30000000-0000-0000-0000-000000000002', 'customer', null, timestamptz '2026-11-18 02:00:00+00'),
  ('90000000-0000-0000-0000-000000000004', 'pending', 'confirmed',
   '20000000-0000-0000-0000-000000000002', 'pharmacist', null, timestamptz '2026-11-18 04:00:00+00'),
  ('90000000-0000-0000-0000-000000000004', 'confirmed', 'ready_for_pickup',
   '20000000-0000-0000-0000-000000000003', 'staff', null, timestamptz '2026-11-19 01:00:00+00'),
  ('90000000-0000-0000-0000-000000000004', 'ready_for_pickup', 'completed',
   '20000000-0000-0000-0000-000000000002', 'pharmacist', null, timestamptz '2026-11-19 06:00:00+00'),
  ('90000000-0000-0000-0000-000000000005', null, 'pending',
   '30000000-0000-0000-0000-000000000001', 'customer', null, timestamptz '2026-11-20 01:00:00+00'),
  ('90000000-0000-0000-0000-000000000005', 'pending', 'rejected',
   '20000000-0000-0000-0000-000000000002', 'pharmacist', 'Prescription photo is unreadable.',
   timestamptz '2026-11-20 03:15:00+00');

-- Luke is still shopping at Jaro. Himox needs a prescription, so a photo is already on the cart.
insert into public.carts (customer_id, branch_id, updated_at)
values ('30000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000002', now());
insert into public.cart_items (customer_id, medicine_id, quantity)
values ('30000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000002', 1);
insert into public.cart_prescription_files
  (id, customer_id, storage_path, mime_type, size_bytes)
values
  ('a2000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002',
   '30000000-0000-0000-0000-000000000002/cart/himox-rx.jpg', 'image/jpeg', 164320);

-- ===== Requests, renewal, and listings that are not on MediTech =====
insert into public.medicine_requests
  (id, branch_id, requested_by, requested_by_label, generic_name, brand_name, strength,
   dosage_form, registration_number, notes, status)
values
  ('71000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001',
   '20000000-0000-0000-0000-000000000003', 'Ana Lim',
   'Losartan + Hydrochlorothiazide', 'Combizar', '50 mg/12.5 mg', 'Tablet', 'DR-XY88420',
   'Patients ask for the combination tablet. We only stock Lifezar.', 'open'),
  ('71000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000002',
   '20000000-0000-0000-0000-000000000005', 'Paolo Navarro',
   'Paracetamol', 'Biogesic', '120 mg/5 mL', 'Syrup', 'DR-XY11876',
   'Parents keep asking for the syrup. Please add the 60 mL bottle.', 'added'),
  ('71000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000001',
   '20000000-0000-0000-0000-000000000002', 'Jose Reyes',
   'Herbal cough drops', null, null, null, null,
   'A patient asked for an unbranded herbal pack with no FDA number.', 'dismissed');

update public.medicine_requests
set resolved_medicine_id = '40000000-0000-0000-0000-000000000010',
    resolved_by = '10000000-0000-0000-0000-000000000001',
    resolved_at = timestamptz '2026-10-20 04:00:00+00'
where id = '71000000-0000-0000-0000-000000000002';

update public.medicine_requests
set dismiss_reason = 'No FDA registration number was provided.',
    resolved_by = '10000000-0000-0000-0000-000000000001',
    resolved_at = timestamptz '2026-11-12 03:00:00+00'
where id = '71000000-0000-0000-0000-000000000003';

insert into public.lto_renewals
  (id, branch_id, lto_number, lto_expiry, storage_path, mime_type, size_bytes,
   status, submitted_by, created_at)
values
  ('72000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000004',
   'LTO-2026000001888', '2029-10-31',
   'b0000000-0000-0000-0000-000000000004/lto-renewal/lto-2026000001888.pdf',
   'application/pdf', 265000, 'pending',
   '20000000-0000-0000-0000-000000000006', timestamptz '2026-11-20 05:00:00+00');

insert into public.osm_listings
  (id, osm_id, name, address, latitude, longitude, last_edited_there, status,
   hidden_reason, replaced_by_branch_id, image_url)
values
  ('e0000000-0000-0000-0000-000000000001', 'node/41892014', 'Mediocare Pharmacy',
   'Lapuz, Iloilo City', 10.703100, 122.581200, 'Mar 2025', 'shown', null, null,
   'https://upload.wikimedia.org/wikipedia/commons/thumb/8/8a/Pharmacy_green_cross.jpg/320px-Pharmacy_green_cross.jpg'),
  ('e0000000-0000-0000-0000-000000000002', 'way/9823411', 'CarePlus Pharmacy',
   'Molo, Iloilo City', 10.697400, 122.544800, 'Jan 2025', 'shown', null, null, null),
  ('e0000000-0000-0000-0000-000000000003', 'node/77312098', 'Old Town Drugstore',
   'Arevalo, Iloilo City', 10.688900, 122.517500, 'Aug 2024', 'shown', null, null, null),
  ('e0000000-0000-0000-0000-000000000004', 'node/55120987', 'Botica del Pueblo',
   'La Paz, Iloilo City', 10.720200, 122.562100, 'Feb 2025', 'replaced', null,
   'b0000000-0000-0000-0000-000000000001', null),
  ('e0000000-0000-0000-0000-000000000005', 'way/33219804', 'St. Jude Botika',
   'Jaro, Iloilo City', 10.725200, 122.557900, 'Nov 2023', 'hidden',
   'Pin was in the wrong barangay.', null, null);

update public.branches
set claimed_osm_listing_id = 'e0000000-0000-0000-0000-000000000004'
where id = 'b0000000-0000-0000-0000-000000000001';

-- ===== Notifications =====
insert into public.notifications
  (recipient_id, type, title, body, reservation_id, dedupe_key, created_at)
values
  ('30000000-0000-0000-0000-000000000001', 'reservation_confirmed', 'Reservation confirmed',
   'RM-112626-0002 is confirmed. Your pickup code is ready in My Reservations.',
   '90000000-0000-0000-0000-000000000002', 'reservation-confirmed:90000000-0000-0000-0000-000000000002',
   timestamptz '2026-11-26 04:01:00+00'),
  ('30000000-0000-0000-0000-000000000002', 'reservation_ready', 'Ready for pickup',
   'RM-112526-0003 is ready at Botica del Pueblo, La Paz.',
   '90000000-0000-0000-0000-000000000003', 'reservation-ready:90000000-0000-0000-0000-000000000003',
   timestamptz '2026-11-26 01:31:00+00'),
  ('10000000-0000-0000-0000-000000000001', 'medicine_request', 'New medicine request',
   'Botica del Pueblo, La Paz asked for Losartan + Hydrochlorothiazide.',
   null, 'medicine-request:71000000-0000-0000-0000-000000000001', timestamptz '2026-11-22 02:00:00+00'),
  ('10000000-0000-0000-0000-000000000001', 'lto_renewal', 'Renewed LTO received',
   'Southmed Pharmacy, Mandurriao sent a renewed License to Operate.',
   null, 'lto_renewal:b0000000-0000-0000-0000-000000000004', timestamptz '2026-11-20 05:01:00+00'),
  ('20000000-0000-0000-0000-000000000006', 'branch_deactivated', 'Pharmacy deactivated',
   'Southmed Pharmacy is offline. Reason: License to Operate expired on 31 Oct 2026. You can upload a renewed License to Operate from your account.',
   null, 'branch-deactivated:b0000000-0000-0000-0000-000000000004', timestamptz '2026-11-02 03:05:00+00');

-- ===== Audit records and pharmacy activity =====
insert into public.audit_records
  (actor_id, actor_label, actor_role, event_type, action, record_ref, details, created_at)
values
  ('10000000-0000-0000-0000-000000000001', 'Andrea Cruz', 'admin', 'sign_in',
   'Signed in to the admin app', 'demo_admin', '{}'::jsonb, timestamptz '2026-11-28 00:10:00+00'),
  ('10000000-0000-0000-0000-000000000001', 'Andrea Cruz', 'admin', 'admin_action',
   'Recorded FDA check: matched', 'LTO-2024000001001',
   jsonb_build_object('lto_number', 'LTO-2024000001001'), timestamptz '2026-01-15 03:10:00+00'),
  ('20000000-0000-0000-0000-000000000002', 'Jose Reyes', 'pharmacist', 'sign_in',
   'Signed in to the pharmacy app', 'demo_pharma', '{}'::jsonb, timestamptz '2026-11-26 03:40:00+00'),
  (null, 'unknown', null, 'failed_sign_in',
   'Wrong password', 'demo_staff', jsonb_build_object('attempts', 1), timestamptz '2026-11-27 08:12:00+00');

insert into public.activity_log
  (branch_id, actor_id, actor_label, actor_role, action, entity_type, entity_id, details, created_at)
values
  ('b0000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000003', 'Ana Lim', 'staff',
   'Updated stock', 'inventory_item', '50000000-0000-0000-0000-000000000001',
   jsonb_build_object('medicine', 'Biogesic', 'stock', 240, 'price', 4.50),
   timestamptz '2026-11-27 06:00:00+00'),
  ('b0000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002', 'Jose Reyes', 'pharmacist',
   'Confirmed reservation', 'reservation', 'RM-112626-0002',
   jsonb_build_object('held', 21, 'medicine', 'Himox'),
   timestamptz '2026-11-26 04:00:00+00'),
  ('b0000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000003', 'Ana Lim', 'staff',
   'Marked ready for pickup', 'reservation', 'RM-112526-0003',
   '{}'::jsonb, timestamptz '2026-11-26 01:30:00+00');

-- Keep display-id counters ahead of the highest id this script created.
select setval('public.customer_display_seq',
  (select coalesce(max(substring(display_id from 5)::bigint), 1) from public.customer_profiles));
select setval('public.branch_display_seq',
  (select coalesce(max(substring(display_id from 5)::bigint), 1) from public.branches));
select setval('public.staff_display_seq',
  (select coalesce(max(substring(display_id from 5)::bigint), 1) from public.staff_members));
select setval('public.medicine_display_seq',
  (select coalesce(max(substring(display_id from 5)::bigint), 1) from public.medicines));
select setval('public.inventory_display_seq',
  (select coalesce(max(substring(display_id from 5)::bigint), 1) from public.inventory_items));
select setval('public.audit_display_seq',
  (select coalesce(max(substring(display_id from 5)::bigint), 1) from public.audit_records));
select setval('public.notification_display_seq',
  (select coalesce(max(substring(display_id from 5)::bigint), 1) from public.notifications));
select setval('public.request_display_seq',
  (select coalesce(max(substring(display_id from 5)::bigint), 1) from public.medicine_requests));
select setval('public.prescription_display_seq',
  (select coalesce(max(substring(display_id from 5)::bigint), 1) from public.reservation_prescriptions));

insert into public.daily_counters (counter_date, kind, last_value)
values (date '2026-11-28', 'reservation', 1)
on conflict (counter_date, kind) do update
  set last_value = greatest(public.daily_counters.last_value, excluded.last_value);
