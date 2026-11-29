import type { AppMode } from "../config/mode";
import type { CampusPaths, DataResult, Faculty } from "../lib/types";
import { demoServices } from "./demo/services";
import { liveServices } from "./live/services";

export interface WayFinderServices {
  faculty: {
    search(query: string): Promise<DataResult<Faculty[]>>;
    get(id: string): Promise<DataResult<Faculty | null>>;
  } | null;
  walkingGraph: (() => Promise<CampusPaths>) | null;
}

export function servicesFor(mode: AppMode): WayFinderServices {
  return mode === "demo" ? demoServices : liveServices;
}
