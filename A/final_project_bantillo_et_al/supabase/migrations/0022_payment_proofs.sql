-- =============================================================================
-- 0022_payment_proofs.sql : customers upload a screenshot of their GCash /
-- bank payment, and staff see it on the booking.
--
--   * bookings.payment_proof_path / payment_proof_at: the latest screenshot
--   * private bucket payment-proofs, files at "<customer uuid>/<booking
--     uuid>/<timestamp>.jpg": customers write and read their own folder,
--     staff read everything
--   * attach_payment_proof(booking, path): the customer links an uploaded
--     screenshot to their own PENDING booking. It does NOT record a payment;
--     staff still check the amount and use Record payment.
--
-- Run AFTER 0001-0021. Safe to run more than once.
--
-- OWNER: Member 2 (my_bookings).
-- =============================================================================

alter table public.bookings
  add column if not exists payment_proof_path text,
  add column if not exists payment_proof_at   timestamptz;

insert into storage.buckets (id, name, public)
values ('payment-proofs', 'payment-proofs', false)
on conflict (id) do nothing;

drop policy if exists "payment-proofs: own insert" on storage.objects;
create policy "payment-proofs: own insert"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'payment-proofs'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "payment-proofs: own or staff read" on storage.objects;
create policy "payment-proofs: own or staff read"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'payment-proofs'
    and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff())
  );

create or replace function public.attach_payment_proof(
  p_booking_id uuid,
  p_path       text
)
returns public.bookings
language plpgsql
security definer          -- customers have no direct UPDATE on bookings
set search_path = public
as $$
declare
  v_status  text;
  v_expires timestamptz;
  v_row     public.bookings;
begin
  if auth.uid() is null then
    raise exception 'Please sign in to send your payment screenshot.'
      using errcode = '42501';
  end if;

  -- Only a file in this customer's own folder for this booking.
  if p_path is null
     or p_path not like auth.uid()::text || '/' || p_booking_id::text || '/%' then
    raise exception 'This screenshot could not be attached.';
  end if;

  select status, expires_at into v_status, v_expires
    from public.bookings
   where id = p_booking_id
     and customer_id = auth.uid()
     for update;

  if not found then
    raise exception 'This booking could not be found.';
  end if;

  if v_status <> 'pending'
     or (v_expires is not null and v_expires <= now()) then
    raise exception 'A payment screenshot can only be sent while the booking is waiting for payment.';
  end if;

  update public.bookings
     set payment_proof_path = p_path,
         payment_proof_at   = now()
   where id = p_booking_id
  returning * into v_row;

  return v_row;
end;
$$;

revoke execute on function public.attach_payment_proof(uuid, text) from public, anon;
grant execute on function public.attach_payment_proof(uuid, text) to authenticated;
