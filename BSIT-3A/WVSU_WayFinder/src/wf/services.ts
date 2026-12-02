import type { AppMode } from "../config/mode";
import type { AskGuide } from "../lib/guideClient";
import type { CampusPaths, DataResult, Faculty, PlaceView, ProcessGuide } from "../lib/types";
import { demoServices } from "./demo/services";
import { liveServices } from "./live/services";

export interface WayFinderServices {
  faculty: {
    search(query: string): Promise<DataResult<Faculty[]>>;
    get(id: string): Promise<DataResult<Faculty | null>>;
  } | null;
  walkingGraph: (() => Promise<CampusPaths>) | null;
  askGuide: AskGuide | null;
  buildingPhotos?: () => Promise<Record<string, string>>;
  processes?: {
    search(query: string): Promise<DataResult<ProcessGuide[]>>;
    get(id: string): Promise<DataResult<ProcessGuide | null>>;
    place(id: string): Promise<PlaceView | null>;
  };
}

export function servicesFor(mode: AppMode): WayFinderServices {
  return mode === "demo" ? demoServices : liveServices;
}
