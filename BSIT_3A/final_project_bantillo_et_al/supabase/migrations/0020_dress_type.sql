-- =============================================================================
-- 0020_dress_type.sql : Figma customer design, Browse tabs.
--
--   items.type also allows 'dress', so the Browse tabs can be:
--     Gowns = gown + long_gown, Dress = dress, Suit = suit + bearer.
--   Existing items keep their type; staff can switch an item to Dress in
--   the item form after this runs.
--
-- Run AFTER 0010_item_types_and_availability.sql. Safe to run again.
-- =============================================================================

alter table public.items drop constraint if exists items_type_check;

alter table public.items
  add constraint items_type_check
  check (type in ('gown', 'long_gown', 'dress', 'suit', 'bearer'));

-- Check (should fail before this migration, work after):
--   insert into public.items (name, type, age_group, size, price)
--   values ('Test Dress', 'dress', 'adult', 'M', 1500);
