-- Six CICT traces confirmed by the campus verifier. Coordinates are projected
-- from the approved map traces, with shared vertices joined and no invented links.
-- Apply after room_directory.sql. NAB uses the COE entrance beside the building.
begin;

insert into public.places (id, kind, name, lng, lat, status, source)
values ('bldg-college-of-education', 'building', 'College of Education', 122.563626861, 10.713439373, 'verified', 'Campus verifier confirmed CICT route')
on conflict (id) do nothing;

insert into public.walk_nodes (id, lng, lat, status) values
  ('wf-trace-161p5-300p2', 122.561455782, 10.713304969, 'verified'),
  ('wf-trace-169p4-290p1', 122.561571431, 10.713449250, 'verified'),
  ('wf-trace-161p3-283p5', 122.561451738, 10.713543251, 'verified'),
  ('wf-trace-178p9-265p4', 122.561709677, 10.713801887, 'verified'),
  ('wf-trace-210p8-321p5', 122.562183042, 10.713002094, 'verified'),
  ('wf-trace-243p2-302p7', 122.562658839, 10.713271032, 'verified'),
  ('wf-trace-273p3-282p8', 122.563100701, 10.713555618, 'verified'),
  ('wf-trace-321p6-358p5', 122.563816817, 10.712476507, 'verified'),
  ('wf-trace-285p8-304p4', 122.563286163, 10.713247680, 'verified'),
  ('wf-trace-309-291', 122.563626861, 10.713439373, 'verified'),
  ('wf-trace-223p8-343', 122.562375860, 10.712695594, 'verified'),
  ('wf-trace-256p4-322p4', 122.562854483, 10.712990220, 'verified'),
  ('wf-trace-185p6-257p3', 122.561807790, 10.713917605, 'verified'),
  ('wf-trace-207p5-246', 122.562129486, 10.714079306, 'verified'),
  ('wf-trace-148p4-318p3', 122.561264098, 10.713046428, 'verified'),
  ('wf-trace-137p4-312p8', 122.561101780, 10.713124672, 'verified'),
  ('wf-trace-102p3-353p9', 122.560587697, 10.712537485, 'verified')
on conflict (id) do nothing;

insert into public.walk_edges (id, from_node, to_node, status) values
  ('wf-trace-161p5-300p2--wf-trace-169p4-290p1', 'wf-trace-161p5-300p2', 'wf-trace-169p4-290p1', 'verified'),
  ('wf-trace-161p3-283p5--wf-trace-169p4-290p1', 'wf-trace-161p3-283p5', 'wf-trace-169p4-290p1', 'verified'),
  ('wf-trace-161p3-283p5--wf-trace-178p9-265p4', 'wf-trace-161p3-283p5', 'wf-trace-178p9-265p4', 'verified'),
  ('wf-trace-178p9-265p4--wf-trace-210p8-321p5', 'wf-trace-178p9-265p4', 'wf-trace-210p8-321p5', 'verified'),
  ('wf-trace-210p8-321p5--wf-trace-243p2-302p7', 'wf-trace-210p8-321p5', 'wf-trace-243p2-302p7', 'verified'),
  ('wf-trace-210p8-321p5--wf-trace-273p3-282p8', 'wf-trace-210p8-321p5', 'wf-trace-273p3-282p8', 'verified'),
  ('wf-trace-273p3-282p8--wf-trace-321p6-358p5', 'wf-trace-273p3-282p8', 'wf-trace-321p6-358p5', 'verified'),
  ('wf-trace-273p3-282p8--wf-trace-285p8-304p4', 'wf-trace-273p3-282p8', 'wf-trace-285p8-304p4', 'verified'),
  ('wf-trace-285p8-304p4--wf-trace-309-291', 'wf-trace-285p8-304p4', 'wf-trace-309-291', 'verified'),
  ('wf-trace-178p9-265p4--wf-trace-223p8-343', 'wf-trace-178p9-265p4', 'wf-trace-223p8-343', 'verified'),
  ('wf-trace-223p8-343--wf-trace-256p4-322p4', 'wf-trace-223p8-343', 'wf-trace-256p4-322p4', 'verified'),
  ('wf-trace-161p3-283p5--wf-trace-185p6-257p3', 'wf-trace-161p3-283p5', 'wf-trace-185p6-257p3', 'verified'),
  ('wf-trace-185p6-257p3--wf-trace-207p5-246', 'wf-trace-185p6-257p3', 'wf-trace-207p5-246', 'verified'),
  ('wf-trace-148p4-318p3--wf-trace-161p5-300p2', 'wf-trace-148p4-318p3', 'wf-trace-161p5-300p2', 'verified'),
  ('wf-trace-137p4-312p8--wf-trace-148p4-318p3', 'wf-trace-137p4-312p8', 'wf-trace-148p4-318p3', 'verified'),
  ('wf-trace-102p3-353p9--wf-trace-137p4-312p8', 'wf-trace-102p3-353p9', 'wf-trace-137p4-312p8', 'verified')
on conflict (id) do nothing;

insert into public.entrances (id, building_id, name, lng, lat, node_id, status) values
  ('wf-trace-entry-cict-building', 'bldg-cict-building', 'CICT Building entrance', 122.561455782, 10.713304969, 'wf-trace-161p5-300p2', 'verified'),
  ('wf-trace-entry-quezon-hall', 'bldg-quezon-hall', 'Quezon Hall entrance', 122.562658839, 10.713271032, 'wf-trace-243p2-302p7', 'verified'),
  ('wf-trace-entry-cod', 'bldg-college-of-dentistry', 'College of Dentistry entrance', 122.563816817, 10.712476507, 'wf-trace-321p6-358p5', 'verified'),
  ('wf-trace-entry-coe', 'bldg-college-of-education', 'College of Education entrance', 122.563626861, 10.713439373, 'wf-trace-309-291', 'verified'),
  ('wf-trace-entry-hometel', 'bldg-hometel', 'Student’s Center entrance', 122.562854483, 10.712990220, 'wf-trace-256p4-322p4', 'verified'),
  ('wf-trace-entry-administration', 'bldg-administration', 'Administration Building entrance', 122.562129486, 10.714079306, 'wf-trace-207p5-246', 'verified'),
  ('wf-trace-entry-rb1', 'bldg-research-building-1', 'Research Building 1 entrance', 122.560587697, 10.712537485, 'wf-trace-102p3-353p9', 'verified'),
  ('wf-trace-entry-nab', 'bldg-new-academic-building', 'College of Education entrance', 122.563626861, 10.713439373, 'wf-trace-309-291', 'verified')
on conflict (id) do nothing;

commit;
