import { demoGetFaculty, demoSearchFaculty } from "../../lib/data/demo";
import type { WayFinderServices } from "../services";

export const demoServices: WayFinderServices = {
  faculty: {
    search: async (query) => ({ data: await demoSearchFaculty(query), mode: "demo" }),
    get: async (id) => ({ data: await demoGetFaculty(id), mode: "demo" }),
  },
  walkingGraph: null,
  askGuide: null,
};
