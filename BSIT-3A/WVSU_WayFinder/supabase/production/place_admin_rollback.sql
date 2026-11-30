-- Run only after the admin client has been rolled back or taken offline.
begin;
set local lock_timeout = '5s';

drop function if exists public.save_wayfinder_place(text, jsonb, timestamptz);
drop view if exists public.wayfinder_admin_places;

notify pgrst, 'reload schema';
commit;
