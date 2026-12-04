import type { AdminPlace, AdminProcess } from "../types";

export type RouteStepStatus = "mapped" | "unmapped" | "missing";

export interface RouteStep {
  position: number;
  title: string;
  status: RouteStepStatus;
  office?: { id: string; name: string; floor?: number; roomCode?: string };
  building?: { id: string; name: string };
}

export interface ProcessRoute {
  total: number;
  mapped: number;
  steps: RouteStep[];
  /** Buildings in walking order; consecutive steps in one building share a stop. */
  stops: { building: { id: string; name: string }; positions: number[] }[];
}

/** Resolves each step's office and the building that contains it, so admins see where a process sends students. */
export function buildProcessRoute(steps: AdminProcess["steps"], places: AdminPlace[]): ProcessRoute {
  const byId = new Map(places.map((place) => [place.id, place]));
  const routeSteps: RouteStep[] = steps.map((step) => {
    const base = { position: step.position, title: step.title };
    if (!step.officePlaceId) return { ...base, status: "missing" };
    const office = byId.get(step.officePlaceId);
    if (!office) return { ...base, status: "unmapped" };
    const parent = office.parentId ? byId.get(office.parentId) : undefined;
    const building = parent && parent.kind === "building" ? parent : undefined;
    return {
      ...base,
      status: "mapped",
      office: { id: office.id, name: office.name, floor: office.floor, roomCode: office.roomCode },
      building: building ? { id: building.id, name: building.name } : undefined,
    };
  });
  const stops: ProcessRoute["stops"] = [];
  for (const step of routeSteps) {
    if (step.status !== "mapped" || !step.building) continue;
    const last = stops.at(-1);
    if (last && last.building.id === step.building.id) last.positions.push(step.position);
    else stops.push({ building: step.building, positions: [step.position] });
  }
  return {
    total: routeSteps.length,
    mapped: routeSteps.filter((step) => step.status === "mapped").length,
    steps: routeSteps,
    stops,
  };
}
