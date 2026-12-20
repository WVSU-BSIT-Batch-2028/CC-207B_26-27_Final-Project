#!/usr/bin/env python3
"""Turns a filled route survey CSV (data-intake/route-survey-*.csv) into reviewable draft SQL.

    python3 -I scripts/route_survey_to_sql.py <survey.csv> [--out supabase/drafts/route_<name>.sql]

Writes walk_nodes, walk_edges (consecutive points, ID independent of direction so shared segments are
reused), and both entrances. Add building_id and entrance_id to the endpoint rows for a
building-to-building survey. Keep the existing CSV columns for the original Main Gate survey.
For an evidence survey, add segment_access, segment_evidence, way_name, landmark and access_note.
The segment columns describe the link from the previous row. Landmark describes this row's point.
Every inserted row begins unverified. Blocked or unknown links stay out of the publication snippet.
"""
import csv, math, os, re, sys

def dist(a, b):
    R = 6371000
    dl, dg = math.radians(b[0] - a[0]), math.radians(b[1] - a[1])
    s = math.sin(dl / 2) ** 2 + math.cos(math.radians(a[0])) * math.cos(math.radians(b[0])) * math.sin(dg / 2) ** 2
    return 2 * R * math.asin(math.sqrt(s))

q = lambda v: "null" if v is None else "'" + str(v).replace("'", "''") + "'"

def main():
    src = sys.argv[1]
    out = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else os.path.join(os.path.dirname(__file__), "..", "supabase", "drafts",
        "route_" + re.sub(r"^route-survey-|\.csv$", "", os.path.basename(src)).replace("-", "_") + ".sql")
    with open(src, newline="", encoding="utf-8-sig") as survey:
        reader = csv.DictReader(survey)
        required = {"seq", "point_id", "role", "name", "lat", "lng", "gps_accuracy_m"}
        if not required.issubset(reader.fieldnames or []):
            sys.exit("Missing survey columns: " + ", ".join(sorted(required - set(reader.fieldnames or []))))
        endpoint_columns = {"building_id", "entrance_id"}
        explicit = endpoint_columns.issubset(reader.fieldnames or [])
        if not explicit and endpoint_columns.intersection(reader.fieldnames or []):
            sys.exit("Include both building_id and entrance_id.")
        segment_columns = {"segment_access", "segment_evidence"}
        evidence = segment_columns.issubset(reader.fieldnames or [])
        if not evidence and segment_columns.intersection(reader.fieldnames or []):
            sys.exit("Include both segment_access and segment_evidence.")
        try:
            rows = sorted(reader, key=lambda r: int(r["seq"]))
        except (TypeError, ValueError):
            sys.exit("Every seq must be a positive integer.")
    problems, pts = [], []
    if evidence and not explicit:
        problems.append("An evidence survey requires explicit building_id and entrance_id for both endpoints.")
    if evidence and rows:
        for key in ("segment_access", "segment_evidence", "way_name", "access_note"):
            if (rows[0].get(key) or "").strip():
                problems.append(f"Leave {key} blank on the first row.")
        for row in rows[1:]:
            access = (row.get("segment_access") or "").strip()
            if access not in ("both", "forward", "reverse", "blocked", "unknown"):
                problems.append(f"row seq {row['seq']}: specify both, forward, reverse, blocked or unknown for segment_access.")
            if not (row.get("segment_evidence") or "").strip():
                problems.append(f"row seq {row['seq']}: give a field/photo/map reference or state what remains unknown.")
    if len(rows) < 2:
        problems.append("Add at least a start and an entrance.")
    if any(int(row["seq"]) < 1 for row in rows) or len({int(row["seq"]) for row in rows}) != len(rows):
        problems.append("seq must be positive and unique.")
    if len({row["point_id"] for row in rows}) != len(rows):
        problems.append("point_id must be unique within one survey.")
    for r in rows:
        where = f"row seq {r['seq']}"
        if not r["point_id"] or not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", r["point_id"]): problems.append(f"{where}: point_id missing or not lower-case-with-dashes")
        try: lat, lng = float(r["lat"]), float(r["lng"])
        except (TypeError, ValueError): problems.append(f"{where}: lat/lng missing"); continue
        if not (10.70 < lat < 10.73 and 122.55 < lng < 122.58): problems.append(f"{where}: {lat},{lng} is not on WVSU Main Campus (lat/lng swapped?)")
        try:
            if not 0 < float(r["gps_accuracy_m"]) <= 10: problems.append(f"{where}: accuracy {r['gps_accuracy_m']} m is worse than 10 m; re-take")
        except (TypeError, ValueError): problems.append(f"{where}: gps_accuracy_m missing")
        pts.append({**r, "ll": (lat, lng)})
    if rows and rows[0]["role"] != "start": problems.append("first row must be role=start")
    if rows and rows[-1]["role"] != "entrance": problems.append("last row must be role=entrance")
    if any(r["role"] not in ("junction", "turn") for r in rows[1:-1]):
        problems.append("Intermediate points must have role=junction or turn.")
    if explicit and len(rows) >= 2:
        for r in (rows[0], rows[-1]):
            if not all(re.fullmatch(r"[a-z0-9][a-z0-9-]*", r[k] or "") for k in endpoint_columns):
                problems.append(f"row seq {r['seq']}: supply building_id and entrance_id as stable IDs.")
        if rows[0]["entrance_id"] == rows[-1]["entrance_id"]:
            problems.append("Each endpoint must have its own entrance_id.")
        if any(r[k] for r in rows[1:-1] for k in endpoint_columns):
            problems.append("Only the endpoint rows can include building_id and entrance_id.")
    for a, b in zip(pts, pts[1:]):
        if not all(math.isfinite(c) for c in (*a["ll"], *b["ll"])):
            continue
        d = dist(a["ll"], b["ll"])
        if d < 0.2: problems.append(f"{a['point_id']} → {b['point_id']}: points are less than 0.2 m apart")
        if d > 150: problems.append(f"{a['point_id']} → {b['point_id']}: {d:.0f} m apart; add a junction in between")
    if problems:
        print("Not converted. Fix these in the survey:\n- " + "\n- ".join(problems)); sys.exit(1)

    sql = ["-- DRAFT walking route from " + os.path.basename(src).replace("\n", " ").replace("\r", " ") + ". NOT APPLIED. Review, then publish with your approval.",
           "-- Requires campus path migrations and the endpoint place records. All new rows are unverified.", "begin;"]
    start, end = pts[0], pts[-1]
    for p in pts:
        landmark = (p.get("landmark") or "").strip()
        extra_column = ", landmark" if evidence else ""
        extra_value = ", " + q(landmark or None) if evidence else ""
        sql.append(f"insert into public.walk_nodes (id, lng, lat, status{extra_column}) values ({q('n-' + p['point_id'])}, {p['ll'][1]:.6f}, {p['ll'][0]:.6f}, 'unverified'{extra_value}) on conflict (id) do nothing;")
        if explicit:
            sql.append(f"""do $survey$ begin
  if exists (select 1 from public.walk_nodes where id = {q('n-' + p['point_id'])}
    and (abs(lng - {p['ll'][1]:.6f}) > 0.00002 or abs(lat - {p['ll'][0]:.6f}) > 0.00002)) then
    raise exception 'Shared point differs from its stored location: %', {q(p['point_id'])};
  end if;
end $survey$;""")
    publish_edges = []
    for a, b in zip(pts, pts[1:]):
        x, y = sorted([a["point_id"], b["point_id"]])
        edge_id = f"w-{x}--{y}"
        if not evidence:
            sql.append(f"insert into public.walk_edges (id, from_node, to_node, length_m, status) values ({q(edge_id)}, {q('n-' + a['point_id'])}, {q('n-' + b['point_id'])}, null, 'unverified') on conflict (id) do nothing;")
            publish_edges.append(edge_id)
            continue
        access = b["segment_access"].strip()
        opposite = {"forward": "reverse", "reverse": "forward"}
        if a["point_id"] != x:
            access = opposite.get(access, access)
        source = b["segment_evidence"].strip()
        way, note = ((b.get(k) or "").strip() or None for k in ("way_name", "access_note"))
        sql += [f"""insert into public.walk_edges (id, from_node, to_node, status, pedestrian_access, pedestrian_evidence, way_name, access_note)
values ({q(edge_id)}, {q('n-' + x)}, {q('n-' + y)}, 'unverified', {q(access)}, {q(source)}, {q(way)}, {q(note)})
on conflict (id) do nothing;
do $survey$ begin
  if not exists (select 1 from public.walk_edges where id = {q(edge_id)}
    and ((from_node = {q('n-' + x)} and to_node = {q('n-' + y)} and pedestrian_access = {q(access)})
      or (from_node = {q('n-' + y)} and to_node = {q('n-' + x)} and pedestrian_access = {q(opposite.get(access, access))}))
    and way_name is not distinct from {q(way)} and access_note is not distinct from {q(note)}) then
    raise exception 'Shared segment access or directions differ. Review the existing edge before changing it: %', {q(edge_id)};
  end if;
end $survey$;"""]
        if access not in ("blocked", "unknown"):
            publish_edges.append(edge_id)
    entrance_ids = []
    main_gate = start["point_id"] == "gate-main" and (not explicit or start["building_id"] == "landmark-entrance-main-gate")
    if main_gate:
        sql += [f"insert into public.places (id, kind, name, lng, lat, status, source) values ('landmark-entrance-main-gate', 'landmark', 'Entrance (Main Gate)', {start['ll'][1]:.6f}, {start['ll'][0]:.6f}, 'unverified', 'route survey') on conflict (id) do nothing;",
                "insert into public.building_features (feature_id, place_id, status) values (41, 'landmark-entrance-main-gate', 'unverified') on conflict (feature_id) do nothing;"]
    if explicit:
        for point in (start, end):
            entrance_id, building_id = point["entrance_id"], point["building_id"]
            entrance_ids.append(entrance_id)
            node_id = "n-" + point["point_id"]
            sql.append(f"""do $survey$ begin
  if not exists (select 1 from public.places where id = {q(building_id)} and kind in ('building', 'landmark')) then
    raise exception 'Unknown route endpoint building: %', {q(building_id)};
  end if;
end $survey$;
insert into public.entrances (id, building_id, name, lng, lat, node_id, status)
select {q(entrance_id)}, {q(building_id)}, {q(point['name'] or 'Entrance')}, lng, lat, id, 'unverified'
from public.walk_nodes where id = {q(node_id)}
on conflict (id) do nothing;
do $survey$ begin
  if not exists (select 1 from public.entrances where id = {q(entrance_id)}
    and building_id = {q(building_id)} and node_id = {q(node_id)}) then
    raise exception 'Entrance ID already points to another building or node: %', {q(entrance_id)};
  end if;
end $survey$;""")
    else:
        entrance_ids.append('ent-' + end['point_id'])
        if main_gate:
            entrance_ids.append('ent-' + start['point_id'])
    # Preserve the original Main Gate → Quezon Hall CSV workflow.
    if not explicit:
        sql.append(f"""insert into public.entrances (id, building_id, name, lng, lat, node_id, status)
select {q('ent-' + end['point_id'])}, b.id, {q(end['name'] or 'Main entrance')}, {end['ll'][1]:.6f}, {end['ll'][0]:.6f}, {q('n-' + end['point_id'])}, 'unverified'
  from public.places b where b.kind = 'building' and lower(trim(b.name)) = 'quezon hall' order by (b.status = 'verified') desc, b.id limit 1
on conflict (id) do nothing;""")
    if main_gate and not explicit:
        sql.append(f"insert into public.entrances (id, building_id, name, lng, lat, node_id, status) values ({q('ent-' + start['point_id'])}, 'landmark-entrance-main-gate', {q(start['name'] or 'Main Gate')}, {start['ll'][1]:.6f}, {start['ll'][0]:.6f}, {q('n-' + start['point_id'])}, 'unverified') on conflict (id) do nothing;")
    sql += ["commit;", "", "-- Publish ONLY after approval (makes exactly this route visible):",
            "-- update public.walk_nodes set status = 'verified' where id in (" + ", ".join(q('n-' + p['point_id']) for p in pts) + ") and status <> 'verified';",
            "-- update public.entrances set status = 'verified' where id in (" + ", ".join(map(q, entrance_ids)) + ") and status <> 'verified';"]
    if publish_edges:
        sql.append("-- update public.walk_edges set status = 'verified' where id in (" + ", ".join(map(q, publish_edges)) + ") and status <> 'verified';")
    if main_gate:
        sql += ["-- update public.places set status = 'verified', verified_by = '<reviewer>', verified_at = now() where id = 'landmark-entrance-main-gate' and status <> 'verified';",
            "-- update public.building_features set status = 'verified' where feature_id = 41 and status <> 'verified';"]
    open(out, "w").write("\n".join(sql) + "\n")
    total = sum(dist(a["ll"], b["ll"]) for a, b in zip(pts, pts[1:]))
    print(f"Wrote {os.path.relpath(out)}: {len(pts)} points, {len(pts) - 1} segments, {total:.0f} m.")

if __name__ == "__main__":
    main()
