-- =============================================================================
-- 0019_return_penalties.sql : bill return penalties (late fees and damage
-- charges) so they are tracked, paid and visible.
--
--   checklists : late_fee + damage_charge (penalty_amount stays the total,
--                so old code and reports keep working)
--   bookings   : penalty_total, penalty_paid (+ penalty_due, computed)
--   payments   : new kind 'penalty'
--   save_checklist : the return checklist takes the late fee and the damage
--                    charge separately and sets bookings.penalty_total in
--                    the same transaction
--   record_payment : 'penalty' payments on returned bookings add to
--                    penalty_paid (amount_paid and the status never change)
--
-- Run AFTER 0001 to 0018 (SQL Editor -> paste -> Run, or supabase db push).
-- Run it BEFORE using the new app build: the app now calls save_checklist
-- with p_late_fee / p_damage_charge instead of p_penalty_amount.
--
-- Old migrations are not edited. Existing returned bookings keep
-- penalty_total = 0: penalties saved before this migration were settled
-- outside the app, so they are not shown as due.
--
-- OWNER: Member 3.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. checklists: late fee and damage charge, penalty_amount = their total
-- -----------------------------------------------------------------------------
alter table public.checklists
  add column if not exists late_fee numeric(10, 2) not null default 0
    check (late_fee >= 0),
  add column if not exists damage_charge numeric(10, 2) not null default 0
    check (damage_charge >= 0);

-- Old rows had one penalty field. We cannot tell how much of it was a late
-- fee, so all of it counts as a damage charge (late_fee stays 0).
update public.checklists
   set late_fee = 0,
       damage_charge = penalty_amount
 where damage_charge <> penalty_amount or late_fee <> 0;

-- From now on penalty_amount is always the total of the two parts.
alter table public.checklists
  drop constraint if exists checklists_penalty_is_total;
alter table public.checklists
  add constraint checklists_penalty_is_total
    check (penalty_amount = late_fee + damage_charge);


-- -----------------------------------------------------------------------------
-- 2. bookings: what the return penalty is and how much of it is paid
-- -----------------------------------------------------------------------------
alter table public.bookings
  add column if not exists penalty_total numeric(10, 2) not null default 0
    check (penalty_total >= 0),
  add column if not exists penalty_paid numeric(10, 2) not null default 0
    check (penalty_paid >= 0);

alter table public.bookings
  drop constraint if exists bookings_penalty_paid_le_total;
alter table public.bookings
  add constraint bookings_penalty_paid_le_total
    check (penalty_paid <= penalty_total);

-- Still owed, computed by Postgres. Lets the app filter "Penalty due" on
-- the server (PostgREST cannot compare two columns): penalty_due > 0.
alter table public.bookings
  add column if not exists penalty_due numeric(10, 2)
    generated always as (penalty_total - penalty_paid) stored;

-- Customers insert their own pending bookings (0001 policy). Recreate the
-- policy so a customer cannot insert a booking that already carries a
-- penalty or a penalty payment. Same rule as before plus the two columns.
drop policy if exists "bookings: customer insert own pending" on public.bookings;
create policy "bookings: customer insert own pending"
  on public.bookings for insert to authenticated
  with check (
    public.is_staff()
    or (customer_id = auth.uid() and status = 'pending' and amount_paid = 0
        and penalty_total = 0 and penalty_paid = 0)
  );


-- -----------------------------------------------------------------------------
-- 3. payments: allow kind 'penalty'
-- -----------------------------------------------------------------------------
-- 0001 created the check inline, so Postgres named it payments_kind_check.
alter table public.payments drop constraint if exists payments_kind_check;
alter table public.payments
  add constraint payments_kind_check
    check (kind in ('full', 'down', 'balance', 'penalty'));


-- -----------------------------------------------------------------------------
-- 4. save_checklist: late fee and damage charge as separate parameters
--
-- The parameters change, so the old 7-argument version is dropped first
-- (otherwise both would exist and PostgREST could pick the wrong one).
-- Every rule from 0003 is kept; new for returns:
--   * late fee and damage charge: 0 or more, at most 2 decimals
--   * a damage charge above 0 needs damage notes
--   * penalty_amount = late fee + damage charge, and
--     bookings.penalty_total = the same total (same transaction)
-- -----------------------------------------------------------------------------
drop function if exists
  public.save_checklist(uuid, text, jsonb, text, text[], text, numeric);

create or replace function public.save_checklist(
  p_booking_id         uuid,
  p_kind               text,
  p_inclusions_checked jsonb,
  p_condition_notes    text,
  p_photo_paths        text[],
  p_damage_notes       text,
  p_late_fee           numeric,
  p_damage_charge      numeric
)
returns public.bookings
language plpgsql
security definer
set search_path = public
as $$
declare
  v_booking public.bookings%rowtype;
  v_kind    text := lower(trim(coalesce(p_kind, '')));
  v_checks  jsonb := coalesce(p_inclusions_checked, '{}'::jsonb);
  v_photos  text[] := coalesce(p_photo_paths, '{}');
  v_late    numeric := coalesce(p_late_fee, 0);
  v_damage  numeric := coalesce(p_damage_charge, 0);
  v_notes   text := nullif(trim(p_damage_notes), '');
  v_total   numeric;
  v_prefix  text;
  v_path    text;
begin
  -- 1. Only staff and owners may save checklists.
  if not public.is_staff() then
    raise exception 'Only staff and owner accounts can save checklists.'
      using errcode = '42501';
  end if;

  -- 2. Kind must be release or return.
  if v_kind not in ('release', 'return') then
    raise exception 'Unknown checklist type "%".', p_kind;
  end if;

  -- 3. Load and lock the booking so two staff cannot save at once.
  select * into v_booking
    from public.bookings
   where id = p_booking_id
     for update;

  if not found then
    raise exception 'Booking not found.';
  end if;

  -- 4. The booking must be in the right status for this checklist.
  if v_kind = 'release' and v_booking.status <> 'reserved' then
    raise exception 'Only reserved bookings can be released. This booking is %.',
      replace(v_booking.status, '_', ' ');
  end if;

  if v_kind = 'return' and v_booking.status <> 'rented_out' then
    raise exception 'Only rented out bookings can be returned. This booking is %.',
      replace(v_booking.status, '_', ' ');
  end if;

  -- 5. Inclusions (unchanged from 0003): every one ticked on release.
  if jsonb_typeof(v_checks) <> 'object' then
    raise exception 'The inclusions list is not valid.';
  end if;

  if v_kind = 'release' and (
       v_checks = '{}'::jsonb
       or exists (select 1 from jsonb_each(v_checks) as e
                  where e.value is distinct from 'true'::jsonb)
     ) then
    raise exception 'Tick every inclusion before releasing the items.';
  end if;

  -- 6. Notes stay a reasonable length.
  if char_length(coalesce(p_condition_notes, '')) > 1000
     or char_length(coalesce(p_damage_notes, '')) > 1000 then
    raise exception 'Notes can be at most 1000 characters.';
  end if;

  -- 7. Late fee and damage charge: 0 or more, at most 2 decimals, only on
  --    returns. A damage charge must be explained in the damage notes.
  if v_late < 0 then
    raise exception 'Enter a late fee of 0 or more.';
  end if;

  if v_damage < 0 then
    raise exception 'Enter a damage charge of 0 or more.';
  end if;

  if v_late <> round(v_late, 2) or v_damage <> round(v_damage, 2) then
    raise exception 'Use at most 2 decimal places for the late fee and damage charge.';
  end if;

  v_total := v_late + v_damage;

  if v_total > 99999999.99 then
    raise exception 'The total penalty is too large.';
  end if;

  if v_kind = 'release' and v_total <> 0 then
    raise exception 'A penalty can only be recorded on return.';
  end if;

  if v_damage > 0 and v_notes is null then
    raise exception 'Describe the damage before adding a charge.';
  end if;

  -- 8. Photos must be files of THIS booking and checklist kind.
  v_prefix := p_booking_id::text || '/' || v_kind || '/';
  foreach v_path in array v_photos loop
    if left(v_path, char_length(v_prefix)) <> v_prefix then
      raise exception 'A photo does not belong to this checklist.';
    end if;
  end loop;

  -- 9. Save the checklist. penalty_amount is the total (kept for old code
  --    and reports). recorded_by defaults to auth.uid() (see 0001).
  insert into public.checklists (
    booking_id, kind, inclusions_checked, condition_notes,
    photo_urls, damage_notes, late_fee, damage_charge, penalty_amount
  )
  values (
    p_booking_id, v_kind, v_checks, nullif(trim(p_condition_notes), ''),
    v_photos, v_notes, v_late, v_damage, v_total
  );

  -- 10. Return: the booking now owes this penalty (same transaction, so a
  --     failure below rolls it back too).
  if v_kind = 'return' then
    update public.bookings
       set penalty_total = v_total
     where id = p_booking_id;
  end if;

  -- 11. Change the status with the rules from 0002 (release also checks
  --     the balance; return moves the items to cleaning_repair).
  v_booking := public.update_booking_status(
    p_booking_id,
    case v_kind when 'release' then 'rented_out' else 'returned' end
  );

  return v_booking;
end;
$$;

revoke execute on function
  public.save_checklist(uuid, text, jsonb, text, text[], text, numeric, numeric)
  from public, anon;
grant execute on function
  public.save_checklist(uuid, text, jsonb, text, text[], text, numeric, numeric)
  to authenticated;


-- -----------------------------------------------------------------------------
-- 5. record_payment: same signature as 0002, plus kind 'penalty'
--
-- Penalty payments (new):
--   * only for returned bookings that still owe a penalty
--   * amount > 0, at most 2 decimals, and not more than the penalty due
--   * add to penalty_paid; amount_paid and the status are NOT changed
-- Every rule for full / down / balance is unchanged.
-- -----------------------------------------------------------------------------
create or replace function public.record_payment(
  p_booking_id uuid,
  p_amount     numeric,
  p_kind       text,
  p_method     text
)
returns public.bookings
language plpgsql
security definer
set search_path = public
as $$
declare
  v_booking public.bookings%rowtype;
  v_kind    text := lower(trim(coalesce(p_kind, '')));
  v_method  text := lower(trim(coalesce(p_method, '')));
  v_balance numeric(10, 2);
  v_half    numeric(10, 2);
  v_due     numeric(10, 2);
begin
  -- 1. Only staff and owners may record payments.
  if not public.is_staff() then
    raise exception 'Only staff and owner accounts can record payments.'
      using errcode = '42501';
  end if;

  -- 2. Load and LOCK the booking row (two staff cannot both pass the
  --    balance / penalty check).
  select * into v_booking
    from public.bookings
   where id = p_booking_id
     for update;

  if not found then
    raise exception 'Booking not found.';
  end if;

  -- 3. Kind and method must be known values.
  if v_kind not in ('full', 'down', 'balance', 'penalty') then
    raise exception 'Choose a payment kind: full, down payment, balance or penalty.';
  end if;

  if v_method not in ('cash', 'gcash', 'bank') then
    raise exception 'Choose a payment method: cash, GCash or bank transfer.';
  end if;

  -- 4. Amount basics (all kinds).
  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount greater than 0.';
  end if;

  if p_amount <> round(p_amount, 2) then
    raise exception 'Use at most 2 decimal places for the amount.';
  end if;

  -- 5. Penalty payments (new in 0019).
  if v_kind = 'penalty' then
    if v_booking.status <> 'returned' then
      raise exception 'Penalty payments can only be recorded for returned bookings.';
    end if;

    v_due := v_booking.penalty_total - v_booking.penalty_paid;
    if v_due <= 0 then
      raise exception 'This booking has no penalty due.';
    end if;

    if p_amount > v_due then
      raise exception 'Amount cannot be more than the penalty due of ₱%.',
        to_char(v_due, 'FM999,999,990.00');
    end if;

    insert into public.payments (booking_id, amount, kind, method)
    values (p_booking_id, p_amount, v_kind, v_method);

    -- Only penalty_paid changes: the rental balance and status stay.
    update public.bookings
       set penalty_paid = penalty_paid + p_amount
     where id = p_booking_id
    returning * into v_booking;

    return v_booking;
  end if;

  -- 6. Rental payments: every rule from 0002, unchanged.
  if v_booking.status not in ('pending', 'reserved') then
    raise exception 'Payments can only be recorded for pending or reserved bookings.';
  end if;

  if v_booking.status = 'pending'
     and v_booking.expires_at is not null
     and v_booking.expires_at < now() then
    raise exception 'This request has expired. Ask the customer to submit a new booking.';
  end if;

  v_balance := v_booking.total_amount - v_booking.amount_paid;
  v_half    := round(v_booking.total_amount * 0.5, 2);

  if p_amount > v_balance then
    raise exception 'Amount cannot be more than the balance of ₱%.',
      to_char(v_balance, 'FM999,999,990.00');
  end if;

  if v_kind in ('full', 'down') and v_booking.amount_paid > 0 then
    raise exception 'This booking already has a payment. Record the rest as a balance payment.';
  end if;

  if v_kind = 'full' and p_amount <> v_booking.total_amount then
    raise exception 'A full payment must equal the total of ₱%.',
      to_char(v_booking.total_amount, 'FM999,999,990.00');
  end if;

  if v_kind = 'down' and p_amount <> v_half then
    raise exception 'A down payment must be exactly 50%% of the total (₱%).',
      to_char(v_half, 'FM999,999,990.00');
  end if;

  if v_kind = 'balance' and v_booking.amount_paid = 0 then
    raise exception 'Record a full or down payment first.';
  end if;

  -- 7. Save the payment. recorded_by defaults to auth.uid() (see 0001).
  insert into public.payments (booking_id, amount, kind, method)
  values (p_booking_id, p_amount, v_kind, v_method);

  -- 8. Add it to amount_paid and reserve a pending booking (23P01 on a
  --    date conflict rolls back steps 7-8, as in 0002).
  update public.bookings
     set amount_paid = amount_paid + p_amount,
         status = case
                    when status = 'pending' and v_kind in ('full', 'down')
                      then 'reserved'
                    else status
                  end
   where id = p_booking_id
  returning * into v_booking;

  return v_booking;
end;
$$;

revoke execute on function public.record_payment(uuid, numeric, text, text)
  from public, anon;
grant execute on function public.record_payment(uuid, numeric, text, text)
  to authenticated;


-- =============================================================================
-- Manual test (SQL Editor). Pretend to be a staff user inside a transaction
-- you roll back:
--
--   begin;
--   select set_config('request.jwt.claims',
--     json_build_object('sub', '<STAFF-USER-UUID>', 'role', 'authenticated')::text,
--     true);
--
--   -- A RENTED OUT booking. Return it with a ₱400 late fee and ₱500 damage:
--   select status, penalty_total, penalty_paid, penalty_due
--     from public.save_checklist('<BOOKING-UUID>', 'return',
--       '{"Ivory Ball Gown: Garment": true, "Ivory Ball Gown: Gloves": false}',
--       'Hem dirty', '{}', 'Gloves not returned, wine stain on skirt',
--       400, 500);
--   -- expect: returned | 900.00 | 0.00 | 900.00
--
--   select late_fee, damage_charge, penalty_amount
--     from public.checklists
--    where booking_id = '<BOOKING-UUID>' and kind = 'return';
--   -- expect: 400.00 | 500.00 | 900.00
--
--   -- Pay ₱600 of it:
--   select status, amount_paid, penalty_paid, penalty_due
--     from public.record_payment('<BOOKING-UUID>', 600, 'penalty', 'cash');
--   -- expect: returned | (unchanged) | 600.00 | 300.00   (₱300 still due)
--
--   -- Overpay -> fails "Amount cannot be more than the penalty due of ₱300.00."
--   select * from public.record_payment('<BOOKING-UUID>', 301, 'penalty', 'cash');
--
--   rollback;   -- undo everything above
--
-- Also expected to fail (inside the same kind of transaction):
--   * a damage charge without notes: "Describe the damage before adding a charge."
--   * a penalty payment on a reserved booking: "Penalty payments can only be
--     recorded for returned bookings."
--
-- Check the grants (authenticated on both):
--   select routine_name, grantee from information_schema.routine_privileges
--   where routine_name in ('save_checklist', 'record_payment');
-- =============================================================================
