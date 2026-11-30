// Walking routes over VERIFIED walkways only (demo graph in demo mode). Never draws straight lines.
import type { CampusPaths, Entrance, WalkEdge, WalkNode } from "../types";

export const WALK_SPEED_MPS = 1.2;
export const SNAP_RADIUS_M = 40;

export function distanceM(a: { lng: number; lat: number }, b: { lng: number; lat: number }): number {
  const R = 6371000;
  const dLat = ((b.lat - a.lat) * Math.PI) / 180;
  const dLng = ((b.lng - a.lng) * Math.PI) / 180;
  const s = Math.sin(dLat / 2) ** 2 + Math.cos((a.lat * Math.PI) / 180) * Math.cos((b.lat * Math.PI) / 180) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(s));
}

export const etaMinutes = (meters: number) => Math.max(1, Math.ceil(meters / WALK_SPEED_MPS / 60));

export interface Route {
  nodeIds: string[]; coords: [number, number][]; meters: number; minutes: number;
  nodes: WalkNode[]; edges: WalkEdge[];
}

/** Dijkstra over the (small) campus graph. */
export function shortestPath(paths: CampusPaths, fromNode: string, toNode: string): Route | null {
  const nodes = new Map(paths.nodes.map((n) => [n.id, n]));
  if (!nodes.has(fromNode) || !nodes.has(toNode)) return null;
  const adj = new Map<string, { to: string; w: number; edge: WalkEdge }[]>();
  for (const e of paths.edges) {
    const a = nodes.get(e.from);
    const b = nodes.get(e.to);
    if (!a || !b) continue;
    const w = e.lengthM ?? distanceM(a, b);
    if (!Number.isFinite(w) || w <= 0) continue;
    if (!e.access || e.access === "both" || e.access === "forward")
      (adj.get(e.from) ?? adj.set(e.from, []).get(e.from)!).push({ to: e.to, w, edge: e });
    if (!e.access || e.access === "both" || e.access === "reverse")
      (adj.get(e.to) ?? adj.set(e.to, []).get(e.to)!).push({ to: e.from, w, edge: e });
  }
  const dist = new Map<string, number>([[fromNode, 0]]);
  const prev = new Map<string, { from: string; edge: WalkEdge }>();
  const todo = new Set(nodes.keys());
  while (todo.size) {
    let u: string | null = null;
    for (const n of todo) if (dist.has(n) && (u === null || dist.get(n)! < dist.get(u)!)) u = n;
    if (u === null) break;
    todo.delete(u);
    if (u === toNode) break;
    for (const { to, w, edge } of adj.get(u) ?? []) {
      const alt = dist.get(u)! + w;
      if (alt < (dist.get(to) ?? Infinity)) {
        dist.set(to, alt);
        prev.set(to, { from: u, edge });
      }
    }
  }
  if (!dist.has(toNode)) return null;
  const ids = [toNode];
  const edges: WalkEdge[] = [];
  while (ids[0] !== fromNode) {
    const leg = prev.get(ids[0])!;
    ids.unshift(leg.from);
    edges.unshift(leg.edge);
  }
  const meters = dist.get(toNode)!;
  const routeNodes = ids.map((id) => nodes.get(id)!);
  return { nodeIds: ids, coords: routeNodes.map(({ lng, lat }) => [lng, lat]), nodes: routeNodes, edges, meters, minutes: etaMinutes(meters) };
}

/** An approved map estimate of a doorway (see EntrancePositionSource). Never a routing target. */
export const isMapEstimate = (e: Entrance) => e.positionSource === "map_estimate";

/** Entrances of a building that sit on the verified graph. Map estimates never count, even with a node. */
export const entrancesOf = (paths: CampusPaths, buildingId: string): Entrance[] =>
  paths.entrances.filter((e) => e.buildingId === buildingId && e.nodeId && !isMapEstimate(e));

/**
 * The building's approximate entrance, shown only while it has no connected, surveyed entrance:
 * once one exists the estimate is hidden and routing uses the surveyed door.
 */
export const approxEntranceOf = (paths: CampusPaths, buildingId: string): Entrance | undefined =>
  entrancesOf(paths, buildingId).length ? undefined : paths.entrances.find((e) => e.buildingId === buildingId && isMapEstimate(e));

/** Nearest graph node to a GPS point, if within the snap radius. */
export function snapToNode(paths: CampusPaths, p: { lng: number; lat: number }): { node: WalkNode; meters: number } | null {
  let best: { node: WalkNode; meters: number } | null = null;
  for (const n of paths.nodes) {
    const m = distanceM(p, n);
    if (!best || m < best.meters) best = { node: n, meters: m };
  }
  return best && best.meters <= SNAP_RADIUS_M ? best : null;
}

/** Best route between any entrance of `fromBuilding` (or a start node) and any entrance of `toBuilding`. */
export function routeBetween(paths: CampusPaths, from: { buildingId?: string; nodeId?: string }, toBuildingId: string):
  { route: Route; entrance: Entrance } | null {
  const starts = from.nodeId ? [from.nodeId] : entrancesOf(paths, from.buildingId ?? "").map((e) => e.nodeId!);
  let best: { route: Route; entrance: Entrance } | null = null;
  for (const s of starts) {
    for (const ent of entrancesOf(paths, toBuildingId)) {
      const r = shortestPath(paths, s, ent.nodeId!);
      if (r && (!best || r.meters < best.route.meters)) best = { route: r, entrance: ent };
    }
  }
  return best;
}

/** An estimated trail cannot establish that it avoids restrictions on a separate graph. */
export function missingRouteEvidence(paths: CampusPaths, from: { buildingId?: string; nodeId?: string }, toBuildingId?: string) {
  const nodes = new Set(paths.nodes.map(({ id }) => id));
  const covered = (id?: string) => entrancesOf(paths, id ?? "").some(({ nodeId }) => nodes.has(nodeId!));
  const bothCovered = paths.edges.length > 0 &&
    (from.nodeId && nodes.has(from.nodeId) || covered(from.buildingId)) && covered(toBuildingId);
  if (paths.edges.some(({ access }) => access && access !== "both")) {
    if (!bothCovered || routeBetween({ ...paths, edges: paths.edges.map((edge) => ({ ...edge, access: "both" })) }, from, toBuildingId!)) {
      return "restricted";
    }
  }
  return bothCovered ? "disconnected" : "missing_coverage";
}

/** Turns derived from surveyed route geometry, omitting minor bearing changes. */
export function walkingTurns(coords: [number, number][]) {
  return coords.slice(1, -1).flatMap(([lng, lat], offset) => {
    const index = offset + 1;
    const [ax, ay] = coords[offset], [bx, by] = coords[index + 1];
    const m = Math.cos(lat * Math.PI / 180);
    if ((ax === lng && ay === lat) || (bx === lng && by === lat)) return [];
    const heading = Math.atan2(lat - ay, (lng - ax) * m);
    const next = Math.atan2(by - lat, (bx - lng) * m);
    const turn = Math.atan2(Math.sin(next - heading), Math.cos(next - heading));
    if (Math.abs(turn) < Math.PI * 25 / 180) return [];
    return [{ index, instruction: Math.abs(turn) > Math.PI * 155 / 180 ? "Turn around" : turn > 0 ? "Turn left" : "Turn right" }];
  });
}

/** Directions use metadata from the chosen edge, including when parallel edges connect the same nodes. */
export function walkingInstructions(route: Route): string[] {
  const turns = new Map(walkingTurns(route.coords).map(({ index, instruction }) => [index, instruction]));
  return route.edges.flatMap((edge, index) => {
    const turn = turns.get(index);
    const landmark = route.nodes[index].landmark;
    const name = edge.wayName;
    const newWay = name && name !== route.edges[index - 1]?.wayName;
    const note = edge.accessNote && edge.accessNote !== route.edges[index - 1]?.accessNote ? edge.accessNote : null;
    const step = turn ? `${turn}${landmark ? ` at ${landmark}` : ""}${newWay ? ` onto ${name}` : ""}`
      : newWay ? `Follow ${name}${landmark ? ` from ${landmark}` : ""}` : null;
    return [step, note].filter((value): value is string => !!value);
  });
}
