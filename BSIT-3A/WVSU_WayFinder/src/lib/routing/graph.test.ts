import campus from "../../data/demo/campus.json";
import type { CampusPaths } from "../types";
import { distanceM, etaMinutes, routeBetween, shortestPath, walkingInstructions, snapToNode } from "./graph";

const paths = campus as unknown as CampusPaths;

describe("walking routes over connected paths", () => {
  it("finds the shortest connected path and an ETA", () => {
    const r = shortestPath(paths, "n-admin", "n-lib")!;
    expect(r.nodeIds[0]).toBe("n-admin");
    expect(r.nodeIds.at(-1)).toBe("n-lib");
    expect(r.meters).toBeGreaterThan(distanceM(paths.nodes[1], paths.nodes[2])); // follows walkways, not a straight line
    expect(r.minutes).toBe(etaMinutes(r.meters));
  });

  it("returns null when no path connects the nodes", () => {
    const islanded: CampusPaths = { ...paths, nodes: [...paths.nodes, { id: "lonely", lng: 122.57, lat: 10.72 }] };
    expect(shortestPath(islanded, "n-admin", "lonely")).toBeNull();
  });

  it("routes building to building through their entrances", () => {
    const r = routeBetween(paths, { buildingId: "bldg-demo-admin" }, "bldg-demo-cb")!;
    expect(r.entrance.id).toBe("ent-demo-cb-main");
    expect(r.route.nodeIds).toEqual(["n-admin", "j-west", "n-cb"]);
  });

  it("no verified entrance → no route", () => {
    expect(routeBetween(paths, { buildingId: "bldg-demo-admin" }, "bldg-unknown")).toBeNull();
  });

  it("snaps GPS only when close to a walkway", () => {
    expect(snapToNode(paths, { lng: 122.5613, lat: 10.71614 })?.node.id).toBe("j-west");
    expect(snapToNode(paths, { lng: 122.57, lat: 10.72 })).toBeNull();
  });
});

it("uses the directed crossing and its surveyed landmark, skipping a closed shortcut", () => {
  const campus: CampusPaths = {
    entrances: [], floorPlans: [], roomSpots: [],
    nodes: [
      { id: "a", lng: 122.5610, lat: 10.7130 },
      { id: "b", lng: 122.5610, lat: 10.7131, landmark: "test sign" },
      { id: "c", lng: 122.5611, lat: 10.7131 },
    ],
    edges: [
      { id: "a-b", from: "a", to: "b", lengthM: 10 },
      { id: "b-c", from: "b", to: "c", lengthM: 10, access: "forward", wayName: "Test crossing", accessNote: "Yield to vehicles" },
      { id: "c-a", from: "c", to: "a", lengthM: 1, access: "blocked" },
    ],
  };
  const route = shortestPath(campus, "a", "c")!;
  expect(route.edges.map((e) => e.id)).toEqual(["a-b", "b-c"]);
  expect(walkingInstructions(route)).toEqual(["Turn right at test sign onto Test crossing", "Yield to vehicles"]);
  expect(shortestPath(campus, "c", "a")).toBeNull();
});

it("reports missing_coverage rather than restricted when an endpoint lacks surveyed entrances", async () => {
  const { missingRouteEvidence } = await import("./graph");
  const partial: CampusPaths = {
    entrances: [{ id: "e-a", buildingId: "bldg-a", name: "A door", nodeId: "a", lng: 122.561, lat: 10.713, positionSource: "survey" }],
    nodes: [
      { id: "a", lng: 122.561, lat: 10.713 },
      { id: "b", lng: 122.5615, lat: 10.7135 },
    ],
    edges: [{ id: "blocked-elsewhere", from: "a", to: "b", lengthM: 20, access: "blocked" }],
    floorPlans: [],
    roomSpots: [],
  };
  expect(missingRouteEvidence(partial, { buildingId: "bldg-a" }, "bldg-uncovered")).toBe("missing_coverage");
});
