import { isLiveConfigured, liveBuildingPhotos, liveGetFaculty, liveGetPlace, liveProcess, liveProcesses, liveSearchFaculty, liveWalkGraph } from "../../lib/data/live";
import { requestGuide } from "../../lib/guideClient";
import type { WayFinderServices } from "../services";

export const liveServices: WayFinderServices = {
  askGuide: isLiveConfigured ? (q, lang, signal, context) => requestGuide(q, lang, { signal, context, requireEvidence: true }) : null,
  buildingPhotos: isLiveConfigured ? liveBuildingPhotos : undefined,
  faculty: isLiveConfigured ? {
    search: async (query) => ({ data: await liveSearchFaculty(query), mode: "live" }),
    get: async (id) => ({ data: await liveGetFaculty(id), mode: "live" }),
  } : null,
  processes: isLiveConfigured ? {
    search: async (query) => ({ data: await liveProcesses(query), mode: "live" }),
    get: async (id) => ({ data: await liveProcess(id), mode: "live" }),
    place: (id) => liveGetPlace(id, "process-office"),
  } : undefined,
  walkingGraph: isLiveConfigured
    ? async () => ({ ...(await liveWalkGraph()), floorPlans: [], roomSpots: [] })
    : null,
};
