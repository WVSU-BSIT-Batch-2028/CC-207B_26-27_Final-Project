import { isLiveConfigured, liveGetFaculty, liveSearchFaculty, liveWalkGraph } from "../../lib/data/live";
import type { WayFinderServices } from "../services";

export const liveServices: WayFinderServices = {
  faculty: isLiveConfigured ? {
    search: async (query) => ({ data: await liveSearchFaculty(query), mode: "live" }),
    get: async (id) => ({ data: await liveGetFaculty(id), mode: "live" }),
  } : null,
  walkingGraph: isLiveConfigured
    ? async () => ({ ...(await liveWalkGraph()), floorPlans: [], roomSpots: [] })
    : null,
};
