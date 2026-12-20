#!/usr/bin/env python3
"""Builds every blueprint output from the checked transcriptions in data-intake/blueprints/*.json.

    python3 -I scripts/blueprint_intake.py <folder with the original PNGs>

- Never writes to the originals. Per-floor images for the app are cropped copies in
  data-intake/floor-plan-images/ (room positions are fractions of THOSE images).
- Regenerates (never appends): data-intake/room-labels.csv, blueprint-manifest.csv,
  blueprint-checklist.md and supabase/drafts/blueprint_rooms_draft.sql. IDs are deterministic, so
  re-running never duplicates a record.
- Lists PNGs in the folder that are new, or changed since they were transcribed (by SHA-256).
"""
import csv, glob, hashlib, json, os, re, subprocess, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
INTAKE = os.path.join(ROOT, "data-intake")
CROPS = os.path.join(INTAKE, "floor-plan-images")
SQL = os.path.join(ROOT, "supabase", "drafts", "blueprint_rooms_draft.sql")
STORAGE = "floor-plans"  # Storage path; each client resolves it against its configured Supabase URL

slug = lambda s: re.sub(r"[^a-z0-9]+", "-", s.lower().replace("&", " and ")).strip("-")
code_of = lambda s: re.sub(r"[^A-Z0-9]", "", s.upper()) if s else None
sha = lambda p: hashlib.sha256(open(p, "rb").read()).hexdigest()
q = lambda v: "null" if v is None else str(v) if isinstance(v, (int, float)) else "'" + str(v).replace("'", "''") + "'"
PLACE_KIND = {"room": "room", "lab": "room", "facility": "room", "office": "office"}


def centroids(path):
    """Polygon centroid per MapTiler place_id, from a features.json download of the live dataset (optional)."""
    if not path or not os.path.exists(path): return {}
    out = {}
    for f in json.load(open(path))["features"]:
        pid = f["properties"].get("place_id")
        if f["geometry"]["type"] == "Polygon" and isinstance(pid, int) and pid > 0:
            r = f["geometry"]["coordinates"][0][:-1]
            out[pid] = (round(sum(p[0] for p in r) / len(r), 6), round(sum(p[1] for p in r) / len(r), 6))
    return out


def main():
    src = sys.argv[1]
    cents = centroids(sys.argv[sys.argv.index("--features") + 1] if "--features" in sys.argv else None)
    os.makedirs(CROPS, exist_ok=True)
    docs = [json.load(open(p)) for p in sorted(glob.glob(os.path.join(INTAKE, "blueprints", "*.json")))]
    known = {d["file"]: d for d in docs}

    # ---- new / changed originals --------------------------------------------------------
    pending = []
    for p in sorted(glob.glob(os.path.join(src, "*.png"))):
        f = os.path.basename(p)
        if f not in known: pending.append((f, "new"))
        elif sha(p) != known[f]["sha256"]: pending.append((f, "changed since transcribed"))

    rows, manifest, sql, review = [], [], [], []
    floors = {}  # (building key, floor or section) -> status line
    for d in docs:
        path = os.path.join(src, d["file"])
        b = d["building"]
        bkey = b.get("mapName") or b["printed"]
        confirmed_bldg = b.get("match") == "confirmed"
        bid = b.get("buildingId") or b.get("proposedId")
        for s in d["sections"]:
            x, y, w, h = s["crop"]
            out = f"{slug(bkey)}-{('floor-%d' % s['floor']) if s.get('floor') is not None else s['key']}.png"
            dst = os.path.join(CROPS, out)
            if not os.path.exists(dst) or os.path.getmtime(dst) < os.path.getmtime(path):
                subprocess.run(["sips", "-c", str(h), str(w), "--cropOffset", str(y), str(x), path, "--out", dst], check=True, capture_output=True)
            s["_image"], s["_size"] = out, (w, h)
            status = s.get("status", "received")
            floors[(bkey, s.get("floor") if s.get("floor") is not None else s["key"])] = (status, d["file"], out, s.get("note", ""))
            manifest.append({"filename": d["file"], "sha256": d["sha256"], "bytes": os.path.getsize(path), "width_px": d["width"], "height_px": d["height"],
                             "processed_on": d["processedOn"], "building_map_name": bkey, "floor": s.get("floor") if s.get("floor") is not None else "unconfirmed",
                             "floor_status": status, "floor_plan_id": f"fp-{slug(bkey)}-{s.get('floor')}" if s.get("floor") is not None else "", "notes": s.get("note", "")})
        seen = {}
        for r in d["rooms"]:
            s = next(x for x in d["sections"] if x["key"] == r["section"])
            cx, cy, cw, ch = s["crop"]
            floor = s.get("floor")
            label = r["label"]
            code = code_of(r.get("code"))
            base = f"{'room' if r['kind'] != 'office' else 'office'}-{slug(bkey)}-{('f%d' % floor) if floor is not None else s['key']}-{slug(code or label)}"
            seen[base] = seen.get(base, 0) + 1
            pid = base if seen[base] == 1 else f"{base}-{seen[base]}"
            flags = list(r.get("flags", []))
            if seen[base] == 2: flags.append("repeated label on this floor")
            rect = r.get("rect")
            frac = None
            if rect:
                fx, fy, fw, fh = (rect[0] - cx) / cw, (rect[1] - cy) / ch, rect[2] / cw, rect[3] / ch
                frac = [round(v, 4) for v in (fx, fy, fw, fh)]
                assert all(0 <= v <= 1 for v in frac) and fx + fw <= 1.001 and fy + fh <= 1.001, (d["file"], label, frac)
            # "name" defaults to the label; set it separately when the door label differs from the plan's wording.
            rows.append({"printed_label": label, "search_code": code or "", "kind": r["kind"], "name": r.get("name", label), "wayfinder_building_id": bid, "building_match": b.get("match"),
                         "floor": floor if floor is not None else "unconfirmed", "blueprint_filename": d["file"], "app_image": s["_image"],
                         "shape": "rect" if frac else "pending", "x": frac[0] if frac else "", "y": frac[1] if frac else "", "width": frac[2] if frac else "",
                         "height": frac[3] if frac else "", "polygon_points": "", "place_id": pid,
                         "confidence": "needs review" if flags else "legible", "review_note": "; ".join(flags)})
            if flags: review.append((d["file"], floor, label, "; ".join(flags)))
        for note in d.get("review", []): review.append((d["file"], None, "—", note))

        # ---- SQL: only confirmed buildings with a confirmed floor ---------------------------
        if not confirmed_bldg: continue
        sql.append(f"\n-- ===== {bkey} — {d['file']} (sha256 {d['sha256'][:12]}…) =====")
        if not b.get("buildingId"):
            sql.append(f"-- No existing building ID was found; this creates '{bid}'. If the read-only query at the top returns one, replace '{bid}' below.")
        # Map point = centroid of the building's MapTiler polygon, so its pin and destination card are located.
        ll = next((cents[f] for f in b.get("featureIds", []) if f in cents), None)
        sql.append(f"insert into public.places (id, kind, name, lng, lat, status, source) values ({q(bid)}, 'building', {q(bkey)}, "
                   f"{ll[0] if ll else 'null'}, {ll[1] if ll else 'null'}, 'unverified', {q('blueprint ' + d['file'] + '; map centroid')}) on conflict (id) do nothing;")
        for fid in b.get("featureIds", []):
            sql.append(f"insert into public.building_features (feature_id, place_id, status) values ({fid}, {q(bid)}, 'unverified') on conflict (feature_id) do nothing;")
        for s in d["sections"]:
            if s.get("floor") is None: continue
            w, h = s["_size"]
            sql.append(f"insert into public.floor_plans (id, building_id, floor, label, image_url, width_px, height_px, status) values ("
                       f"{q('fp-' + slug(bkey) + '-' + str(s['floor']))}, {q(bid)}, {s['floor']}, {q(s.get('floorPrinted') or 'Floor %d' % s['floor'])}, {q(STORAGE + '/' + s['_image'])}, {w}, {h}, 'unverified')"
                       " on conflict (id) do update set image_url = excluded.image_url, width_px = excluded.width_px, height_px = excluded.height_px;")
        for row in rows:
            if row["blueprint_filename"] != d["file"] or row["floor"] == "unconfirmed": continue
            sql.append(f"insert into public.places (id, kind, name, room_code, room_label, floor, parent_id, status, source) values ({q(row['place_id'])}, {q(PLACE_KIND[row['kind']])}, "
                       f"{q(row['name'])}, {q(row['search_code'] or None)}, {q(row['printed_label'])}, {row['floor']}, {q(bid)}, 'unverified', {q('blueprint ' + d['file'])}) on conflict (id) do nothing;")
            if row["shape"] == "rect":
                sql.append(f"insert into public.floor_plan_rooms (id, floor_plan_id, place_id, label, shape, x, y, w, h, status) values ({q('spot-' + row['place_id'])}, "
                           f"{q('fp-' + slug(bkey) + '-' + str(row['floor']))}, {q(row['place_id'])}, {q(row['printed_label'])}, 'rect', {row['x']}, {row['y']}, {row['width']}, {row['height']}, 'unverified')"
                           " on conflict (id) do update set x = excluded.x, y = excluded.y, w = excluded.w, h = excluded.h;")

    # ---- write outputs ------------------------------------------------------------------------
    cols = ["printed_label", "search_code", "kind", "name", "place_id", "wayfinder_building_id", "building_match", "floor", "blueprint_filename", "app_image",
            "shape", "x", "y", "width", "height", "polygon_points", "confidence", "review_note"]
    with open(os.path.join(INTAKE, "room-labels.csv"), "w", newline="") as f:
        wr = csv.DictWriter(f, cols); wr.writeheader(); wr.writerows(rows)
    with open(os.path.join(INTAKE, "blueprint-manifest.csv"), "w", newline="") as f:
        wr = csv.DictWriter(f, list(manifest[0].keys()) if manifest else ["filename"]); wr.writeheader(); wr.writerows(manifest)
    codes = {}
    for r in rows:
        if r["search_code"]: codes.setdefault(r["search_code"], []).append(f"{r['blueprint_filename']} ({r['printed_label']})")
    for c, where in codes.items():
        if len(where) > 1: review.append(("—", None, c, "search code appears more than once: " + "; ".join(where)))

    tmpl = list(csv.DictReader(open(os.path.join(INTAKE, "blueprint-upload-template.csv"))))
    lines = ["# Blueprint checklist", "", "Generated by `scripts/blueprint_intake.py`. Status per building and floor: **received**, **needs clearer image**, or **missing**.",
             "Floor counts aren't known for buildings without a blueprint yet, so those show floor 1 only.", "",
             "| Building (map name) | place_id | Building ID | Floor | Status | Image | Notes |", "|---|---|---|---|---|---|---|"]
    by_bldg = {}
    for (bk, fl), v in floors.items(): by_bldg.setdefault(bk, []).append((fl, v))
    match = {d["building"].get("mapName"): d["building"] for d in docs if d["building"].get("mapName")}
    for t in tmpl:
        name = t["building_map_name"]
        bm = match.get(name, {})
        bid = (bm.get("buildingId") or f"{t['wayfinder_building_id']} (proposed)")
        if name in by_bldg:
            for fl, (st, f, img, note) in sorted(by_bldg.pop(name), key=lambda x: (isinstance(x[0], str), x[0])):
                lines.append(f"| {name} | {t['place_id'] or '—'} | {bid} | {fl if not isinstance(fl, str) else 'unconfirmed'} | {st} | {f} → {img} | {note} |")
        else:
            lines.append(f"| {name} | {t['place_id'] or '—'} | {bid} | 1 | missing | | |")
    for name, items in by_bldg.items():  # blueprints whose building isn't matched to the map yet
        for fl, (st, f, img, note) in items:
            lines.append(f"| **{name}** (not matched to a map building) | — | — | {fl if not isinstance(fl, str) else 'unconfirmed'} | {st} | {f} → {img} | {note} |")
    lines += ["", "## Building matches to confirm", ""]
    for d in docs:
        b = d["building"]
        if b.get("match") != "confirmed":
            lines.append(f"- **{d['file']}**: printed “{b['printed']}”. {b.get('matchNote', '')}")
    lines += ["", "## Labels and floors to confirm", "", "| Image | Floor | Label | What to confirm |", "|---|---|---|---|"]
    for f, fl, lab, note in review: lines.append(f"| {f} | {fl if fl is not None else '—'} | {lab} | {note} |")
    lines += ["", "## Not yet transcribed", ""] + ([f"- {f} ({why})" for f, why in pending] or ["_None._"])
    open(os.path.join(INTAKE, "blueprint-checklist.md"), "w").write("\n".join(lines) + "\n")

    head = open(SQL).read().split("begin;")[0] if os.path.exists(SQL) else ""
    open(SQL, "w").write(head + "begin;\n" + "\n".join(sql) + "\n\ncommit;\n")
    print(f"{len(docs)} transcribed images, {len(rows)} labels, {sum(1 for r in rows if r['shape'] == 'rect')} positioned, {len(review)} to review")
    print("not yet transcribed:", ", ".join(f"{f} ({w})" for f, w in pending) or "none")


if __name__ == "__main__":
    main()
