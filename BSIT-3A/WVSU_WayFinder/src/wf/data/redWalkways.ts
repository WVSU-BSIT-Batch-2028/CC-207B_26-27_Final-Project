import data from "../../../mobile/assets/wf/red-walkways.json";
import { shortestPath } from "../../lib/routing/graph";

type Access = { name: string; nodeId?: string };
export const previewAccess: Record<string, Access> = data.access;

// Coordinates are outline units. All edges carry explicit weights for the graph search.
const graph = { nodes: data.nodes, edges: data.edges, entrances: [], floorPlans: [], roomSpots: [] };

export function redLineRoute(from: string, to: string) {
  if (from === to) return null;
  const start = previewAccess[from], end = previewAccess[to];
  if (!start?.nodeId || !end?.nodeId) return null;
  const route = shortestPath(graph, start.nodeId, end.nodeId);
  if (!route) return null;
  return {
    from, to, pts: route.coords, fromLabel: start.name, toLabel: end.name, toShort: end.name,
    zigzag: from === "cict-building", room: from === "cict-building" && to === "quezon-hall" ? "QH 1" : undefined,
    verified: false,
  };
}
