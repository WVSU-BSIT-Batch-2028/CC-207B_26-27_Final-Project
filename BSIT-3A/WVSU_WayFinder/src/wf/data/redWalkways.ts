import data from "../../../mobile/assets/wf/red-walkways.json";
import { shortestPath } from "../../lib/routing/graph";

type Access = { name: string; nodeId?: string };
export const previewAccess: Record<string, Access> = data.access;

// Coordinates are outline units. All edges carry explicit weights for the graph search.
const graph = { nodes: data.nodes, edges: data.edges, entrances: [], floorPlans: [], roomSpots: [] };
const nodeById = new Map(data.nodes.map((node) => [node.id, node]));
type Point = [number, number];
export const redSegments = data.edges.flatMap((edge) => {
  const from = nodeById.get(edge.from), to = nodeById.get(edge.to);
  if (!from || !to || (from.lng === to.lng && from.lat === to.lat)) return [];
  return [{ edge, a: [from.lng, from.lat] as Point, b: [to.lng, to.lat] as Point }];
});

// Outline units. This keeps a tap outside the mapped network from jumping across campus.
const PIN_SNAP_LIMIT = 48;
const PIN_NODE = "map-pin";

export function snapRedWalkway(pin: readonly number[]) {
  let best: { segment: typeof redSegments[number]; point: Point; t: number; gap: number } | null = null;
  for (const segment of redSegments) {
    const { a, b } = segment, dx = b[0] - a[0], dy = b[1] - a[1];
    const t = Math.max(0, Math.min(1, ((pin[0] - a[0]) * dx + (pin[1] - a[1]) * dy) / (dx * dx + dy * dy)));
    const point: Point = [a[0] + dx * t, a[1] + dy * t];
    const gap = Math.hypot(pin[0] - point[0], pin[1] - point[1]);
    if (gap <= PIN_SNAP_LIMIT && (!best || gap < best.gap)) best = { segment, point, t, gap };
  }
  return best;
}

export function redLineRouteFromPin(pin: readonly number[], to: string) {
  const snap = snapRedWalkway(pin), end = previewAccess[to];
  if (!snap || !end?.nodeId) return null;
  const { edge } = snap.segment, { t, point } = snap;
  const atEnd = t === 0 || t === 1;
  const routingGraph = atEnd ? graph : {
    ...graph,
    nodes: [...graph.nodes, { id: PIN_NODE, lng: point[0], lat: point[1] }],
    edges: [
      ...graph.edges.filter((other) => other.id !== edge.id),
      { ...edge, id: `${edge.id}-pin-first`, to: PIN_NODE, lengthM: edge.lengthM * t },
      { ...edge, id: `${edge.id}-pin-last`, from: PIN_NODE, lengthM: edge.lengthM * (1 - t) },
    ],
  };
  const route = shortestPath(routingGraph, t === 0 ? edge.from : t === 1 ? edge.to : PIN_NODE, end.nodeId);
  return route && {
    from: "pin", to, pts: route.coords, fromLabel: "Walkway near your pin",
    toLabel: end.name, toShort: end.name, verified: false, meters: route.meters, minutes: route.minutes,
  };
}

export function redLineRoute(from: string, to: string) {
  if (from === to) return null;
  const start = previewAccess[from], end = previewAccess[to];
  if (!start?.nodeId || !end?.nodeId) return null;
  const route = shortestPath(graph, start.nodeId, end.nodeId);
  if (!route) return null;
  return {
    from, to, pts: route.coords, fromLabel: start.name, toLabel: end.name, toShort: end.name,
    zigzag: from === "cict-building", room: from === "cict-building" && to === "quezon-hall" ? "QH 1" : undefined,
    verified: false, meters: route.meters, minutes: route.minutes,
  };
}
