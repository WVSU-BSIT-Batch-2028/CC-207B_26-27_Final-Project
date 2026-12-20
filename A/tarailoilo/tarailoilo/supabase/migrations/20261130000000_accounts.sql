-- =====================================================================
-- User accounts: profiles, login lockout, avatar storage.
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run.
-- Safe to re-run.
--
-- Sign-in itself (email + password, Google Authenticator codes) is
-- handled by Supabase Auth. This file only stores what Auth does not.
-- =====================================================================

-- ---------------------------------------------------------------------
-- profiles: one row per user, created automatically on sign-up.
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  id              uuid primary key references auth.users (id) on delete cascade,
  first_name      text,
  last_name       text,
  age             int check (age between 1 and 120),
  gender          text,
  nationality     text,
  contact_number  text,
  avatar          text,            -- preset avatar id chosen in the app
  avatar_url      text,            -- uploaded photo (avatars bucket), if any
  role            text not null default 'user' check (role in ('user', 'admin')),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

-- set_updated_at() already exists from the events migration; recreate it so
-- this file also works on its own.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

-- Create the profile row whenever Supabase Auth creates a user.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id) values (new.id) on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- RLS: users read and edit only their own row.
alter table public.profiles enable row level security;

drop policy if exists "Users read own profile" on public.profiles;
create policy "Users read own profile"
  on public.profiles for select
  to authenticated
  using (id = auth.uid());

drop policy if exists "Users update own profile" on public.profiles;
create policy "Users update own profile"
  on public.profiles for update
  to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

-- Users may change their details but never their own role.
revoke update on public.profiles from authenticated;
grant update (first_name, last_name, age, gender, nationality, contact_number, avatar, avatar_url)
  on public.profiles to authenticated;

-- ---------------------------------------------------------------------
-- login_attempts: per-account lockout used by the auth-guard function.
-- No policies: only the function (service role) can read or write it.
-- ---------------------------------------------------------------------
create table if not exists public.login_attempts (
  email         text primary key,
  failed_count  int not null default 0,
  locked_until  timestamptz,
  updated_at    timestamptz not null default now()
);

alter table public.login_attempts enable row level security;

-- ---------------------------------------------------------------------
-- avatars bucket: each user writes only inside their own folder
-- (avatars/<user id>/...). Photos are public so the app can show them.
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do nothing;

-- Replacing a photo (upsert) also needs read access to the old file.
drop policy if exists "Users read own avatar" on storage.objects;
create policy "Users read own avatar"
  on storage.objects for select
  to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Users upload own avatar" on storage.objects;
create policy "Users upload own avatar"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Users replace own avatar" on storage.objects;
create policy "Users replace own avatar"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Users delete own avatar" on storage.objects;
create policy "Users delete own avatar"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
