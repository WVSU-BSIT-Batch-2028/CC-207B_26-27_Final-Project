-- =====================================================================
-- Scraped events: Facebook photo link + map location.
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run.
-- Run AFTER 20261124000000_events.sql and the cron file. Safe to re-run.
-- =====================================================================

-- Link to the original Facebook post's photo (refreshed daily, never copied).
alter table public.events add column if not exists image_url text;

-- Approval now also copies the photo link and the location (lat/lng) that
-- events-ingest put in `extracted`. Same as before otherwise.
create or replace function public.approve_pending_event()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  e         jsonb := coalesce(new.extracted, '{}'::jsonb);
  v_start   timestamptz;
  v_end     timestamptz;
  v_new_id  uuid;
begin
  if new.status = 'approved'
     and old.status is distinct from 'approved'
     and new.event_id is null then

    if coalesce(e->>'date', '') = '' then
      raise exception 'Cannot approve: extracted.date is empty. Edit the extracted JSON first.';
    end if;

    -- Dates/times from Gemini are local Iloilo time (Asia/Manila).
    v_start := ((e->>'date') || ' ' || coalesce(nullif(e->>'time', ''), '00:00'))::timestamp
               at time zone 'Asia/Manila';

    if coalesce(e->>'end_date', '') <> '' or coalesce(e->>'end_time', '') <> '' then
      v_end := (coalesce(nullif(e->>'end_date', ''), e->>'date') || ' ' ||
                coalesce(nullif(e->>'end_time', ''), '23:59'))::timestamp
               at time zone 'Asia/Manila';
    elsif coalesce(e->>'time', '') <> '' then
      v_end := v_start + interval '3 hours';
    else
      v_end := v_start + interval '1 day' - interval '1 minute';
    end if;

    insert into public.events (
      title, description, category, starts_at, ends_at, venue, lat, lng, organizer,
      source_url, price, ticket_link, image_url, ai_found, verified_by
    ) values (
      coalesce(nullif(e->>'title', ''), 'Untitled event'),
      e->>'description',
      case when e->>'category' in ('concert', 'festival', 'food', 'culture', 'holiday', 'other')
           then e->>'category' else 'other' end,
      v_start,
      v_end,
      e->>'venue',
      (e->>'lat')::double precision,
      (e->>'lng')::double precision,
      coalesce(nullif(e->>'organizer', ''), new.source),
      new.post_url,
      e->>'price',
      e->>'ticket_link',
      e->>'image_url',
      true,
      'admin (dashboard)'
    )
    returning id into v_new_id;

    new.event_id := v_new_id;
  end if;
  return new;
end;
$$;

-- Daily 5:00 AM Manila (21:00 UTC): renew Facebook photo links before they expire.
select cron.unschedule(jobname) from cron.job where jobname = 'events-ingest-refresh';

select cron.schedule(
  'events-ingest-refresh',
  '0 21 * * *',
  $$
  select net.http_post(
    url     := 'https://uroohjoblcmrsanufkqs.supabase.co/functions/v1/events-ingest?step=refresh',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets
                        where name = 'events_ingest_cron_secret')
    ),
    body    := '{}'::jsonb,
    timeout_milliseconds := 30000
  );
  $$
);
