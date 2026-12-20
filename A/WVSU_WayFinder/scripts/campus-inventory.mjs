// Builds the campus photo inventory and the blueprint/room upload templates from the LIVE MapTiler
// dataset, so they always reflect the latest published polygons.
//   node scripts/campus-inventory.mjs            (key from MAPTILER_KEY, else VITE_MAPTILER_KEY in .env.local)
// Writes data-intake/*.csv and prints a flag summary. Never prints the key or the keyed URL.
import { readFileSync, writeFileSync, mkdirSync, existsSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const DATASET_ID = "01a202a4-e7ef-7779-876d-014e0ffe2b35";
const out = join(root, "data-intake");

function mapTilerKey() {
  if (process.env.MAPTILER_KEY) return process.env.MAPTILER_KEY;
  const env = join(root, ".env.local");
  const m = existsSync(env) && readFileSync(env, "utf8").match(/^VITE_MAPTILER_KEY=(.*)$/m);
  if (!m) throw new Error("No MapTiler key: set MAPTILER_KEY or VITE_MAPTILER_KEY in .env.local");
  return m[1].trim().replace(/^["']|["']$/g, "");
}

const res = await fetch(`https://api.maptiler.com/data/${DATASET_ID}/features.json?key=${encodeURIComponent(mapTilerKey())}`, { cache: "no-store" });
if (!res.ok) throw new Error(`MapTiler dataset request failed: HTTP ${res.status}`);
const features = (await res.json()).features;
const prefixes = JSON.parse(readFileSync(join(root, "src/data/room-prefixes.json"), "utf8")).prefixes;
// Verified building links (public.building_features) are not in the live database yet; demo links don't count.
const links = new Map();

// ---- category: what the feature actually is (never forced into "building") ----
function category(name, geometry) {
  const n = name.trim().toLowerCase();
  if (geometry !== "Polygon" && geometry !== "MultiPolygon") return "boundary line";
  if (/\b(entrance|exit)\b.*\bgate\b/.test(n)) return "gate";
  if (/^parking lot\b/.test(n)) return "parking";
  if (/football field|\bfield\b/.test(n)) return "sports field";
  if (/grand ?stand/.test(n)) return "sports facility";
  if (/park$|forest$/.test(n)) return "green space";
  if (/\bshed\b/.test(n)) return "open shed";
  if (/\boffice\b/.test(n)) return "office building";
  if (/dormitory|hometel/.test(n)) return "residence";
  return "building";
}
// Categories that are buildings in public.places (kind 'building'); the rest are kind 'landmark'.
const STRUCTURES = ["building", "office building", "residence", "sports facility", "open shed"];
const slug = (s) => s.trim().toLowerCase().replace(/&/g, " and ").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
const validPid = (p) => Number.isInteger(p) && p > 0;
const key = (s) => s.trim().replace(/\s+/g, " ").toLowerCase();

const groups = new Map();
for (const f of features) (groups.get(key(f.properties.name ?? "")) ?? groups.set(key(f.properties.name ?? ""), []).get(key(f.properties.name ?? ""))).push(f);
const pidCount = new Map();
for (const f of features) if (f.properties.place_id != null) pidCount.set(f.properties.place_id, (pidCount.get(f.properties.place_id) ?? 0) + 1);

const rows = [], flags = [];
for (const f of features) {
  const raw = f.properties.name ?? "", name = raw.trim(), pid = f.properties.place_id, geom = f.geometry?.type;
  const cat = category(raw, geom);
  const rowFlags = [];
  if (pid == null) rowFlags.push("missing place_id");
  else if (!validPid(pid)) rowFlags.push(`invalid place_id ${JSON.stringify(pid)} (must be a positive integer)`);
  else if (pidCount.get(pid) > 1) rowFlags.push(`duplicate place_id ${pid}`);
  if (raw !== name) rowFlags.push(`name has ${raw.startsWith(" ") ? "leading" : "trailing"} space`);
  const same = groups.get(key(raw));
  if (same.length > 1) rowFlags.push(same.every((g) => g.geometry?.type === geom) ? `drawn as ${same.length} polygons (same name)` : `duplicate name (${same.length} features)`);
  if (geom === "MultiPolygon") rowFlags.push("MultiPolygon (several shapes in one feature)");
  const pre = prefixes.filter((p) => p.mapName && key(p.mapName) === key(raw));
  for (const p of pre) if (p.note) rowFlags.push(`${p.prefix}: ${p.note}`);
  const ref = validPid(pid) ? `p${String(pid).padStart(2, "0")}` : `f-${String(f.id).slice(0, 8)}`;
  rows.push({
    map_name_exact: raw,
    display_name: name,
    category: cat,
    geometry_type: geom,
    maptiler_feature_id: f.id,
    place_id: pid ?? "",
    linked_wayfinder_building_id: links.get(pid) ?? "",
    link_status: cat === "boundary line" ? "n/a" : "not linked (no verified building_features row)",
    proposed_wayfinder_building_id: cat === "boundary line" ? "" : `${STRUCTURES.includes(cat) ? "bldg" : "landmark"}-${slug(name)}`,
    room_code_prefix: pre.map((p) => p.prefix).join(" "),
    suggested_photo_filename: cat === "boundary line" ? "" : `${ref}_${slug(name)}_01.jpg`,
    photo_taken: "",
    notes_from_campus_walk: "",
    flags: rowFlags.join("; "),
  });
  if (rowFlags.length) flags.push(`${name || "(no name)"} [${pid ?? "no place_id"}]: ${rowFlags.join("; ")}`);
}
for (const p of prefixes) if (!p.mapName) flags.push(`Prefix ${p.prefix} (${p.suppliedName}): ${p.note ?? "no matching polygon"}`);
const pids = [...pidCount.keys()].filter(validPid).sort((a, b) => a - b);
const gaps = []; for (let i = 1; i < pids.at(-1); i++) if (!pidCount.has(i)) gaps.push(i);

const csv = (list, cols) => [cols.join(","), ...list.map((r) => cols.map((c) => {
  const v = String(r[c] ?? "");
  return /[",\n]|^\s|\s$/.test(v) ? `"${v.replace(/"/g, '""')}"` : v;
}).join(","))].join("\n") + "\n";

rows.sort((a, b) => (Number(a.place_id) || 999) - (Number(b.place_id) || 999) || a.display_name.localeCompare(b.display_name));
mkdirSync(out, { recursive: true });
writeFileSync(join(out, "campus-photo-inventory.csv"), csv(rows, Object.keys(rows[0])));

// One row per building and floor. Floor counts aren't known yet: each building starts with floor 1;
// copy its row for every further floor (and again for a second sheet of the same floor).
const structures = rows.filter((r) => STRUCTURES.includes(r.category));
const bp = structures.map((r) => ({
  building_map_name: r.display_name, place_id: r.place_id, maptiler_feature_id: r.maptiler_feature_id,
  wayfinder_building_id: r.linked_wayfinder_building_id || r.proposed_wayfinder_building_id, floor: 1, floor_label: "", sheet: 1,
  blueprint_filename: `${r.suggested_photo_filename.split("_01.jpg")[0]}_floor-1_sheet-1.png`,
  image_width_px: "", image_height_px: "", source: "", north_arrow_direction: "", legible: "", notes: "",
}));
writeFileSync(join(out, "blueprint-upload-template.csv"), csv(bp, Object.keys(bp[0])));

// What gets encoded from each blueprint: one row per legible classroom/office. Positions are fractions
// (0-1) of the blueprint image's width/height, so the highlight scales with the image.
const roomCols = ["printed_label", "search_code", "kind", "name", "wayfinder_building_id", "floor", "blueprint_filename",
  "shape", "x", "y", "width", "height", "polygon_points", "confidence", "review_note"];
writeFileSync(join(out, "room-label-template.csv"), csv([{
  printed_label: "(example) ICT 201", search_code: "ICT201", kind: "room", name: "", wayfinder_building_id: "bldg-cict-building", floor: "",
  blueprint_filename: "p19_cict-building_floor-N_sheet-1.png", shape: "rect", x: "0.120", y: "0.340", width: "0.080", height: "0.060",
  polygon_points: "", confidence: "example row - delete", review_note: "",
}], roomCols));

console.log(`Dataset: ${features.length} features (${features.filter((f) => f.geometry?.type === "Polygon").length} polygons).`);
console.log(`Categories: ${JSON.stringify(rows.reduce((a, r) => ({ ...a, [r.category]: (a[r.category] ?? 0) + 1 }), {}))}`);
console.log(`place_id gaps (deleted or never used): ${gaps.join(", ") || "none"}`);
console.log(`Wrote data-intake/campus-photo-inventory.csv (${rows.length} rows), blueprint-upload-template.csv (${bp.length} rows), room-label-template.csv.`);
console.log(`\nFlags (${flags.length}):\n- ${flags.join("\n- ")}`);
