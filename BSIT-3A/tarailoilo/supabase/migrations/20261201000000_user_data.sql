-- =====================================================================
-- Saved user data: Favorites and My Journey, stored per account so they
-- follow the user to any phone. Guests never write here (the app blocks
-- them, and RLS only allows a logged-in user's own rows).
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run.
-- Run AFTER 20261130000000_accounts.sql. Safe to re-run.
-- Deleting an account deletes these rows too (on delete cascade).
-- =====================================================================

-- ---------------------------------------------------------------------
-- favorites: one row per favorited item (landmark slug or id).
-- ---------------------------------------------------------------------
create table if not exists public.favorites (
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  item_id     text not null,
  created_at  timestamptz not null default now(),
  primary key (user_id, item_id)
);

alter table public.favorites enable row level security;

drop policy if exists "Users manage own favorites" on public.favorites;
create policy "Users manage own favorites"
  on public.favorites for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- ---------------------------------------------------------------------
-- journeys: My Journey trips (route points + places passed) as JSON,
-- in the same format the app already saves on the phone.
-- ---------------------------------------------------------------------
create table if not exists public.journeys (
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id          text not null,
  data        jsonb not null,
  updated_at  timestamptz not null default now(),
  primary key (user_id, id)
);

alter table public.journeys enable row level security;

drop policy if exists "Users manage own journeys" on public.journeys;
create policy "Users manage own journeys"
  on public.journeys for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());
