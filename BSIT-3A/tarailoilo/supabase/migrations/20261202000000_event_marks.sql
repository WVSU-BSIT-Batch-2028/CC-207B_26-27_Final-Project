-- =====================================================================
-- Marked (bookmarked) events, per account, shown in Account ->
-- "Events You Have Marked". Guests can't mark events.
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run.
-- Run AFTER 20261130000000_accounts.sql. Safe to re-run.
-- event_id is a Supabase events.id (uuid as text) or a yearly staple
-- event id such as 'staple-dinagyang-2027', so it is not a foreign key.
-- =====================================================================

create table if not exists public.event_marks (
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  event_id    text not null,
  created_at  timestamptz not null default now(),
  primary key (user_id, event_id)
);

alter table public.event_marks enable row level security;

drop policy if exists "Users manage own event marks" on public.event_marks;
create policy "Users manage own event marks"
  on public.event_marks for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());
