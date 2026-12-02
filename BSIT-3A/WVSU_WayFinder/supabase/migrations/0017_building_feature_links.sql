-- Links map polygons to verified buildings, so tapping a building on the campus map opens its record and photo.
-- Feature numbers come from data-intake/campus-photo-inventory.csv (the MapTiler `place_id` property).
-- A link is added only when its building exists and is verified. Anything else is skipped, not guessed.
-- Requires 0006 (building_features) and the places table.

insert into public.building_features (feature_id, place_id, status)
select v.feature_id, v.place_id, 'verified'
from (values
  (1,  'bldg-new-academic-building'),
  (12, 'bldg-cop-building'),
  (14, 'bldg-college-of-dentistry'),
  (15, 'bldg-college-of-business-and-management'),
  (19, 'bldg-cict-building'),
  (20, 'bldg-rizal-hall'),
  (22, 'bldg-college-of-nursing'),
  (31, 'bldg-administration'),
  (34, 'bldg-college-of-communication'),
  (36, 'bldg-center-for-foreign-languages'),
  (37, 'bldg-coop-building'),
  (38, 'bldg-college-of-medicine-roxas-hall'),
  (39, 'bldg-psfw-building-college-of-medicine-annex-1')
) as v(feature_id, place_id)
join public.places p on p.id = v.place_id and p.kind = 'building' and p.status = 'verified'
on conflict (feature_id) do nothing;
