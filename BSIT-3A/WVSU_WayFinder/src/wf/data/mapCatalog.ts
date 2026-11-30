import catalog from "../../../mobile/assets/wf/map-catalog.json";
import type { CampusPaths } from "../../lib/types";

export { catalog };
export const bundledPaths: CampusPaths = {
  ...catalog.paths,
  nodes: catalog.paths.nodes.map((node) => ({ ...node, landmark: node.landmark ?? undefined })),
  edges: catalog.paths.edges.map((edge) => ({
    ...edge,
    lengthM: edge.lengthM ?? undefined,
    access: edge.access ?? undefined,
    wayName: edge.wayName ?? undefined,
    accessNote: edge.accessNote ?? undefined,
  })),
  floorPlans: [],
  roomSpots: [],
};
export const normalize = (value: string) => value.toLowerCase().replace(/[^\p{L}\p{N}]/gu, "");
export const floorLabel = (floor: number | null) => floor ? `Floor ${floor}` : "Floor not recorded";

export function campusPoint([lng, lat]: [number, number]) {
  const [[a, b, c], [d, e, f]] = catalog.projection;
  const determinant = a * e - b * d;
  return [((lng - c) * e - (lat - f) * b) / determinant, ((lat - f) * a - (lng - c) * d) / determinant];
}

export function geographicPoint([x, y]: number[]) {
  const [[a, b, c], [d, e, f]] = catalog.projection;
  return { lng: a * x + b * y + c, lat: d * x + e * y + f };
}

export function resolveRoom(pl: any, key: string | null) {
  if (!key || !pl?.rooms) return null;
  return pl.rooms[key] ?? pl.rooms[pl.roomAliases?.[normalize(key)]] ?? null;
}

export function mergeMapCatalog(places: Record<string, any>, prototypeFloors: Record<string, any>) {
  for (const b of catalog.buildings) {
    const pl = places[b.app] ?? (places[b.app] = { kind: "Building", entrance: "none" });
    const old = prototypeFloors[b.app]?.rooms ?? {};
    pl.dbId = b.id;
    pl.name ??= b.name;
    pl.about ??= b.description;
    pl.aka = [...new Set([...(pl.aka ?? []), b.name, b.short_name, ...(b.aka ?? [])].filter(Boolean))];
    const plans = catalog.plans.filter((p) => p.building_id === b.id);
    pl.plans = Object.fromEntries(plans.map((p) => [p.floor ?? 0, p]));
    pl.rooms = {};
    pl.roomAliases = {};
    const aliases = new Map<string, Set<string>>();
    for (const row of catalog.rooms.filter((r) => r.building_id === b.id)) {
      const spot = catalog.spots.find((s) => s.place_id === row.id && s.floor_plan_id === pl.plans[row.floor ?? 0]?.id);
      const rect = spot?.shape === "rect" && spot.w && spot.h ? [spot.x, spot.y, spot.w, spot.h] : null;
      pl.rooms[row.id] = { ...row, label: row.room_label || row.name, confirmed: !!rect, rect, planFloor: row.floor ?? 0 };
      const priorKeys = Object.entries(old).filter(([, r]: [string, any]) => r.floor === row.floor && [r.label, r.name].some((k) => k && [row.name, row.room_label].some((v) => v && normalize(k) === normalize(v)))).map(([k]) => k);
      for (const value of [row.name, row.room_label, row.room_code, ...(row.aka ?? []), ...priorKeys]) {
        if (!value) continue;
        const key = normalize(value);
        if (!aliases.has(key)) aliases.set(key, new Set());
        aliases.get(key)!.add(row.id);
      }
    }
    for (const [key, ids] of aliases) if (ids.size === 1) pl.roomAliases[key] = [...ids][0];
    pl.floors = [...new Set([...plans.map((p) => p.floor ?? 0), ...Object.values(pl.rooms).map((r: any) => r.planFloor)])].sort((a, z) => a - z);
  }
}

export const roomTitle = (r: any) => r.room_code ? r.label : r.name;
export function matchCatalogRoom(r: any, pl: any, query: string) {
  const q = normalize(query);
  return !q || [r.room_code, r.label, r.name, ...(r.aka ?? []), pl.name, ...(pl.aka ?? [])]
    .some((value) => value && normalize(value).includes(q));
}
