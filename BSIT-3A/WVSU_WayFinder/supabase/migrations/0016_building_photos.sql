-- Building photo uploads for the administrator dashboard.
-- Requires 0010 (is_wayfinder_admin) and Supabase Storage. Public reads come from the bucket's public URLs.
-- Only active administrators can write, and only inside this bucket.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('building-photos', 'building-photos', true, 5242880, array['image/png', 'image/jpeg', 'image/webp'])
on conflict (id) do update
  set public = true,
      file_size_limit = 5242880,
      allowed_mime_types = array['image/png', 'image/jpeg', 'image/webp'];

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects'
      and policyname = 'wayfinder admins can read building photo records'
  ) then
    execute 'create policy "wayfinder admins can read building photo records" on storage.objects for select to authenticated
      using (bucket_id = ''building-photos'' and public.is_wayfinder_admin())';
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects'
      and policyname = 'wayfinder admins can add building photos'
  ) then
    execute 'create policy "wayfinder admins can add building photos" on storage.objects for insert to authenticated
      with check (bucket_id = ''building-photos'' and public.is_wayfinder_admin())';
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects'
      and policyname = 'wayfinder admins can update building photos'
  ) then
    execute 'create policy "wayfinder admins can update building photos" on storage.objects for update to authenticated
      using (bucket_id = ''building-photos'' and public.is_wayfinder_admin())
      with check (bucket_id = ''building-photos'' and public.is_wayfinder_admin())';
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects'
      and policyname = 'wayfinder admins can remove building photos'
  ) then
    execute 'create policy "wayfinder admins can remove building photos" on storage.objects for delete to authenticated
      using (bucket_id = ''building-photos'' and public.is_wayfinder_admin())';
  end if;
end;
$$;
