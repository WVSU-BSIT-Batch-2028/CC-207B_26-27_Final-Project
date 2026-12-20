-- Accepting a renewed LTO reactivates an inactive branch automatically.

create or replace function public.review_lto_renewal(
  p_renewal_id uuid,
  p_accept boolean,
  p_reason text default null
)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  r public.lto_renewals%rowtype;
  b public.branches%rowtype;
  reason text := trim(coalesce(p_reason, ''));
begin
  if not public.is_admin() then
    raise exception 'NOT_ALLOWED';
  end if;

  select * into r from public.lto_renewals where id = p_renewal_id for update;
  if not found then
    raise exception 'NOT_FOUND';
  end if;
  if r.status <> 'pending' then
    raise exception 'NOT_PENDING';
  end if;
  select * into b from public.branches where id = r.branch_id;

  if p_accept then
    update public.branches
    set lto_number = r.lto_number, lto_expiry = r.lto_expiry
    where id = r.branch_id;

    insert into public.branch_documents (branch_id, kind, storage_path, mime_type, size_bytes, uploaded_by)
    values (r.branch_id, 'lto_renewal', r.storage_path, r.mime_type, r.size_bytes, r.submitted_by);

    update public.lto_renewals
    set status = 'accepted', reviewed_by = auth.uid(), reviewed_at = now()
    where id = r.id;

    if b.status = 'inactive' then
      perform public.activate_branch(r.branch_id);
    end if;

    insert into public.notifications (recipient_id, type, title, body)
    values (
      r.submitted_by,
      'lto_renewal_accepted',
      'Renewed LTO accepted',
      case
        when b.status = 'inactive' then
          'Your renewed LTO was accepted and ' || b.pharmacy_name
            || ' is back online. Sign in again to open your dashboard.'
        else
          'Your renewed LTO was accepted and saved on file.'
      end
    );
  else
    if length(reason) not between 5 and 200 then
      raise exception 'REASON_LENGTH';
    end if;
    update public.lto_renewals
    set status = 'rejected', review_reason = reason, reviewed_by = auth.uid(), reviewed_at = now()
    where id = r.id;

    insert into public.notifications (recipient_id, type, title, body)
    values (r.submitted_by, 'lto_renewal_rejected', 'Renewed LTO not accepted', reason);
  end if;

  perform public.log_audit(auth.uid(), public.my_admin_name(), 'admin', 'admin_action',
    case when p_accept then 'Accepted renewed LTO' else 'Rejected renewed LTO' end,
    b.display_id,
    case when p_accept then '{}'::jsonb else jsonb_build_object('reason', reason) end);
end
$$;