-- Survey evidence for outdoor pedestrian links. Existing verified rows retain their prior two-way semantics.
begin;
alter table public.walk_nodes add column if not exists landmark text;
alter table public.walk_edges
  add column if not exists way_name text,
  add column if not exists pedestrian_evidence text,
  add column if not exists access_note text,
  add column if not exists pedestrian_access text check (pedestrian_access in ('both', 'forward', 'reverse', 'blocked', 'unknown'));
comment on column public.walk_edges.pedestrian_access is
  'Relative to from_node/to_node. Blocked and unknown are excluded. NULL is for legacy imports. Use unknown for unmodeled schedules or restrictions.';
comment on column public.walk_nodes.landmark is 'Surveyed visible landmark for this junction, usable from either approach.';
commit;
