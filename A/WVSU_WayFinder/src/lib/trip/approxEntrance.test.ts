// The rules that keep an approved map estimate of a door apart from a surveyed entrance.
import { approxEntranceOf, entrancesOf } from "../routing/graph";
import type { CampusPaths, Entrance, Place } from "../types";
import { APPROX_ENTRANCE_MESSAGE, planTrip } from "./plan";

const qh: Place = { id: "b-qh", kind: "building", name: "Quezon Hall", lng: 122.5627, lat: 10.7131, status: "verified" } as Place;
const gate: Place = { id: "b-gate", kind: "landmark", name: "Gate", lng: 122.5620, lat: 10.7130, status: "verified" } as Place;
const nodes = [{ id: "n1", lng: 122.5620, lat: 10.7130 }, { id: "n2", lng: 122.5626, lat: 10.7132 }];
const edges = [{ id: "e", from: "n1", to: "n2" }];
const gateDoor: Entrance = { id: "g", buildingId: "b-gate", name: "Gate", lng: 122.5620, lat: 10.7130, nodeId: "n1" };
const estimate: Entrance = { id: "qh-entrance-main", buildingId: "b-qh", name: "est", lng: 122.562621, lat: 10.713271, positionSource: "map_estimate" };
const paths = (...entrances: Entrance[]): CampusPaths => ({ entrances: [gateDoor, ...entrances], nodes, edges, floorPlans: [], roomSpots: [] });
const fromGate = { kind: "place", view: { place: gate } } as const;
const toQh = { kind: "place", view: { place: qh } } as const;

describe("map estimate vs surveyed entrance", () => {
  it("an estimate is never a routing target, even if someone attached a walkway node to it", () => {
    const p = paths({ ...estimate, nodeId: "n2" });
    expect(entrancesOf(p, "b-qh")).toEqual([]);
    const trip = planTrip(toQh, fromGate, p);
    expect(trip.status).toBe("no-entrance");
    expect(trip.route).toBeUndefined();
    expect(trip.approxEntrance?.id).toBe("qh-entrance-main");
    expect(trip.message).toBe(APPROX_ENTRANCE_MESSAGE);
  });

  it("a surveyed door still waiting for its walkway is NOT treated as an estimate", () => {
    const waiting: Entrance = { id: "ent-qh", buildingId: "b-qh", name: "QH door", lng: 1, lat: 1, positionSource: "survey" };
    expect(approxEntranceOf(paths(waiting), "b-qh")).toBeUndefined();
    expect(planTrip(toQh, fromGate, paths(waiting)).message).toBe("No verified entrance is recorded for Quezon Hall yet, so walking directions are unavailable.");
  });

  it("rows without position_source (before migration 0008) read as surveyed", () => {
    const old: Entrance = { id: "old", buildingId: "b-qh", name: "Old", lng: 122.5626, lat: 10.7132, nodeId: "n2" };
    const trip = planTrip(toQh, fromGate, paths(old));
    expect(trip.status).toBe("route");
    expect(trip.entrance?.id).toBe("old");
  });

  it("once a connected surveyed door exists, the estimate is hidden and the route uses the surveyed door", () => {
    const door: Entrance = { id: "ent-qh", buildingId: "b-qh", name: "QH door", lng: 122.5626, lat: 10.7132, nodeId: "n2", positionSource: "survey" };
    const trip = planTrip(toQh, fromGate, paths(estimate, door));
    expect(trip.status).toBe("route");
    expect(trip.entrance?.id).toBe("ent-qh");
    expect(trip.approxEntrance).toBeUndefined();
  });
});
