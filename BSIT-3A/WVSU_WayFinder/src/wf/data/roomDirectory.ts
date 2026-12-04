import { catalog, normalize } from "./mapCatalog";

export type RoomType = "room" | "lab" | "office" | "facility";
export interface RoomEntry {
  id: string; b: string; name: string; label: string; code: string | null; type: RoomType; floor: number | null;
  building: string; buildingShort: string; app: string; aka: string[];
}
const buildings = new Map(catalog.buildings.map((b) => [b.id, b]));
export const BUNDLED_ROOMS: RoomEntry[] = catalog.rooms.map((r) => {
  const b = buildings.get(r.building_id)!;
  return { id: r.id, b: b.id, name: r.name, label: r.room_label ?? r.name, code: r.room_code,
    type: r.type as RoomType, floor: r.floor, building: b.name, buildingShort: b.short_name ?? "", app: b.app,
    aka: [...(r.aka ?? []), ...(b.aka ?? [])] };
});

export function matchRoom(r: RoomEntry, query: string): boolean {
  const q = normalize(query);
  return !q || [r.code, r.name, r.label, r.building, r.buildingShort, ...r.aka].some((s) => s && normalize(s).includes(q));
}

export const TYPE_LABEL: Record<RoomType, string> = { room: "Room", lab: "Lab", office: "Office", facility: "Facility" };
