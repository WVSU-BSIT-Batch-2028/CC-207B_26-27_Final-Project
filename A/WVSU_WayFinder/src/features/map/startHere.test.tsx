// "Start here" on a tapped campus building, and choosing a start before any destination.
// LIVE mode against the LOCAL rehearsal records (mobile/test/fixtures/local-quezon-hall.json, plus the
// Wellness Park outline), answered by a small fake of Supabase REST. Only GPS and the map widget are
// mocked (jsdom has no WebGL: the map's tap callback is driven directly). The surveyed gate → Quezon Hall
// route is SYNTHETIC test data built from the fixture outlines, never survey data.
import { act, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import local from "../../../mobile/test/fixtures/local-quezon-hall.json";
import park from "../../../mobile/test/fixtures/outline-wellness-park.json";
import { distanceToBuildingM, parseBuildings, type Building } from "./buildings";
import { distanceM } from "../../lib/routing/graph";
import type { LocationOutcome } from "../../lib/location";
import type { BuildingOptions } from "./useMapLibre";

type Rows = Record<string, Record<string, unknown>[]>;

let gps: LocationOutcome = { ok: false, reason: "unavailable" };
vi.mock("../../lib/location", async (orig) => ({ ...(await orig<typeof import("../../lib/location")>()), getLocation: async () => gps }));

const outlines = [...local.features.features, ...park.features];
const shapes: Building[] = parseBuildings({ features: outlines } as Parameters<typeof parseBuildings>[0]);
const map = vi.hoisted(() => ({ opts: undefined as BuildingOptions | undefined, buildings: [] as unknown[] }));
map.buildings = shapes;
vi.mock("./buildings", async (orig) => {
  const real = await orig<typeof import("./buildings")>();
  const fx = (await import("../../../mobile/test/fixtures/local-quezon-hall.json")).default;
  const pk = (await import("../../../mobile/test/fixtures/outline-wellness-park.json")).default;
  return { ...real, campusBuildingsOnce: async () => real.parseBuildings({ features: [...fx.features.features, ...pk.features] } as Parameters<typeof real.parseBuildings>[0]) };
});
vi.mock("./useMapLibre", async (orig) => {
  const real = await orig<typeof import("./useMapLibre")>();
  return {
    ...real,
    useMapLibre: (_c: unknown, _p: unknown, _r: unknown, opts?: BuildingOptions) => {
      map.opts = opts;
      return { basemapFailed: false, mapError: null, buildings: map.buildings, reveal: () => {} };
    },
  };
});

const shape = (name: string) => shapes.find((b) => b.name === name)!;
function centroid(name: string) {
  const ring = shape(name).polygons[0][0];
  return { lng: ring.reduce((a, p) => a + p[0], 0) / ring.length, lat: ring.reduce((a, p) => a + p[1], 0) / ring.length };
}
const tap = (name: string) => act(async () => map.opts!.onBuildingTap(shape(name)));

/** PostgREST filters, pagination and the parent embed used in campus map queries. */
function fakeRest(db: Rows) {
  return vi.fn(async (input: string) => {
    const u = new URL(input);
    const rows = db[u.pathname.split("/").pop()!];
    if (!rows) return { ok: false, status: 404, json: async () => ({}) };
    const test = (r: Record<string, unknown>, col: string, opv: string) => {
      const i = opv.indexOf("."), op = opv.slice(0, i), v = opv.slice(i + 1), x = r[col] == null ? undefined : String(r[col]);
      if (op === "eq") return x === v;
      if (op === "in") return v.replace(/^\(|\)$/g, "").split(",").includes(x ?? "");
      if (op === "ilike") return x !== undefined && new RegExp(`^${v.replace(/[.+?^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*")}$`, "i").test(x);
      throw new Error(`op ${op}`);
    };
    let out = rows.filter((r) => [...u.searchParams].every(([k, v]) => {
      if (["select", "order", "limit", "offset"].includes(k)) return true;
      if (k === "or") return v.replace(/^\(|\)$/g, "").split(",").some((p) => { const d = p.indexOf("."); return test(r, p.slice(0, d), p.slice(d + 1)); });
      return test(r, k, v);
    })).map((r) => ({ ...r }));
    if ((u.searchParams.get("select") ?? "").includes("parent:parent_id(")) for (const r of out) r.parent = db.places.find((p) => p.id === r.parent_id) ?? null;
    const offset = Number(u.searchParams.get("offset") ?? 0);
    const limit = Number(u.searchParams.get("limit") ?? out.length);
    out = out.slice(offset, offset + limit);
    return { ok: true, status: 200, json: async () => out };
  });
}

/** The local fixture plus a SYNTHETIC verified gate → Quezon Hall route (same construction as quezonHallTrip.test.tsx). */
function surveyed(): Rows {
  const gate = centroid("Entrance (Main Gate)"), qh = centroid("Quezon Hall");
  const at = (t: number) => ({ lng: gate.lng + (qh.lng - gate.lng) * t, lat: gate.lat + (qh.lat - gate.lat) * t });
  let door = 1;
  for (let t = 0.5; t <= 1; t += 0.005) { if (distanceToBuildingM(shape("Quezon Hall"), at(t).lng, at(t).lat) < 2) break; door = t; }
  const pts: [string, { lng: number; lat: number }][] = [["gate-main", at(0)], ["j-1", at(door / 3)], ["j-2", at((door * 2) / 3)], ["qh-entrance-main", at(door)]];
  const db = local as unknown as Rows;
  return {
    ...db,
    places: [...db.places, { id: "landmark-entrance-main-gate", kind: "landmark", name: "Entrance (Main Gate)", short_name: null, room_code: null, room_label: null, floor: null, parent_id: null, ...gate, status: "verified" }],
    building_features: [...db.building_features, { feature_id: 41, place_id: "landmark-entrance-main-gate", status: "verified" }],
    walk_nodes: pts.map(([id, p]) => ({ id: `n-${id}`, ...p, status: "verified" })),
    walk_edges: pts.slice(1).map(([id, p], i) => ({ id: `w-${pts[i][0]}--${id}`, from_node: `n-${pts[i][0]}`, to_node: `n-${id}`, length_m: distanceM(pts[i][1], p), status: "verified" })),
    entrances: [
      { id: "ent-qh-entrance-main", building_id: "bldg-quezon-hall", name: "Quezon Hall main entrance", ...pts[3][1], node_id: "n-qh-entrance-main", status: "verified" },
      { id: "ent-gate-main", building_id: "landmark-entrance-main-gate", name: "Main Gate (inside the gate)", ...gate, node_id: "n-gate-main", status: "verified" },
    ],
  };
}

let renderApp: typeof import("../../test-utils").renderApp;
function open(url: string, db: Rows = local as unknown as Rows, location: LocationOutcome = { ok: false, reason: "unavailable" }) {
  gps = location;
  vi.stubGlobal("fetch", fakeRest(db));
  return renderApp(url);
}
beforeEach(async () => {
  vi.stubEnv("VITE_SUPABASE_URL", "https://local.test");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "sb_publishable_test");
  vi.resetModules();
  ({ renderApp } = await import("../../test-utils"));
});
afterEach(() => { vi.unstubAllEnvs(); vi.unstubAllGlobals(); });

const QH1 = "/map?to=room-quezon-hall-f1-qh1";
const UNSURVEYED = "No verified entrance is recorded for Quezon Hall yet, so walking directions are unavailable.";
const directions = () => screen.getByRole("article", { name: "Directions" });
const startLine = () => directions().querySelector(".start-line")!.textContent;
const card = () => screen.getByTestId("building-card");
async function startHere(name: string) {
  await tap(name);
  expect(within(card()).getByRole("heading", { name })).toBeInTheDocument();
  const btn = within(card()).getByRole("button", { name: "Start here" });
  await vi.waitFor(() => expect(btn).toBeEnabled());
  await userEvent.click(btn);
}
async function expectQh1Selected() {
  expect(within(await screen.findByRole("article", { name: "Destination" })).getByRole("heading", { name: "Quezon Hall" })).toBeInTheDocument();
  const inside = screen.getByRole("article", { name: "Inside the building" });
  expect(within(inside).getByText("QH 1", { selector: "dd" })).toBeInTheDocument();
  expect(within(inside).getByText("1", { selector: "dd" })).toBeInTheDocument();
  expect(await within(inside).findByRole("img", { name: "QH 1 highlighted on the floor plan" })).toBeInTheDocument();
}

describe("Start here on a tapped campus building (QH 1 destination kept)", () => {
  it("Main Gate, no survey: start is the map-only gate; route honestly unavailable; card closes; QH 1 stays", async () => {
    const loc = open(QH1);
    await expectQh1Selected();
    await startHere("Entrance (Main Gate)");
    expect(loc.current).toBe(`${QH1}&from=map%3A41`);
    expect(screen.queryByTestId("building-card")).not.toBeInTheDocument();
    expect(await within(directions()).findByText(UNSURVEYED)).toBeInTheDocument();
    expect(startLine()).toBe("Entrance (Main Gate) (map only)");
    expect(within(directions()).queryByText(/min$/)).not.toBeInTheDocument();
    await expectQh1Selected();
  });

  it("Main Gate, synthetic survey: the gate resolves to its landmark record; route to the connected entrance", async () => {
    const loc = open(QH1, surveyed());
    await expectQh1Selected();
    await startHere("Entrance (Main Gate)");
    expect(loc.current).toBe(`${QH1}&from=landmark-entrance-main-gate`);
    expect(await within(directions()).findByText(/min$/)).toBeInTheDocument();
    expect(startLine()).toBe("Entrance (Main Gate)");
    expect(within(screen.getByRole("article", { name: "Destination" })).getByText("Quezon Hall main entrance")).toBeInTheDocument();
    await expectQh1Selected();
  });

  it("changing the start twice by map tap (Hometel → Wellness Park), then once by picker (Main Gate)", async () => {
    const loc = open(QH1);
    await expectQh1Selected();
    await startHere("Hometel");
    expect(loc.current).toBe(`${QH1}&from=bldg-hometel`);
    await vi.waitFor(() => expect(startLine()).toBe("Hometel"));
    await expectQh1Selected();

    await startHere("Wellness Park");
    expect(loc.current).toBe(`${QH1}&from=map%3A8`);
    await vi.waitFor(() => expect(startLine()).toBe("Wellness Park (map only)"));
    await expectQh1Selected();

    await userEvent.click(within(directions()).getByRole("button", { name: "Choose starting point" }));
    await userEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: /^Entrance \(Main Gate\)/ }));
    expect(loc.current).toBe(`${QH1}&from=map%3A41`);
    await vi.waitFor(() => expect(startLine()).toBe("Entrance (Main Gate) (map only)"));
    await expectQh1Selected();
  });

  it("Close on the card, and Close on the picker, leave the start and QH 1 exactly as they were", async () => {
    const loc = open(`${QH1}&from=bldg-hometel`);
    await expectQh1Selected();
    await tap("Wellness Park");
    await userEvent.click(within(card()).getByRole("button", { name: "Close" }));
    expect(loc.current).toBe(`${QH1}&from=bldg-hometel`);
    await userEvent.click(within(directions()).getByRole("button", { name: "Choose starting point" }));
    await userEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: "Close" }));
    expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
    await userEvent.click(within(directions()).getByRole("button", { name: "Choose starting point" }));
    await userEvent.keyboard("{Escape}");
    expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
    expect(loc.current).toBe(`${QH1}&from=bldg-hometel`);
    expect(startLine()).toBe("Hometel");
    await expectQh1Selected();
  });

  it("Start here on the destination building itself skips the walk and keeps the floor plan", async () => {
    const loc = open(QH1);
    await expectQh1Selected();
    await startHere("Quezon Hall");
    expect(loc.current).toBe(`${QH1}&from=bldg-quezon-hall`);
    expect(await screen.findByText("You’re already in this building. Go straight to the floor plan.")).toBeInTheDocument();
    await expectQh1Selected();
  });

  it("Start here after GPS was denied clears the notice", async () => {
    open(QH1, surveyed(), { ok: false, reason: "denied" });
    await expectQh1Selected();
    await userEvent.click(within(directions()).getByRole("button", { name: "Use my location" }));
    expect(await within(directions()).findByText(/You didn’t allow location access/)).toBeInTheDocument();
    await startHere("Entrance (Main Gate)");
    expect(await within(directions()).findByText(/min$/)).toBeInTheDocument();
    expect(within(directions()).queryByText(/You didn’t allow location access/)).not.toBeInTheDocument();
    await expectQh1Selected();
  });
});

describe("choosing a start before any destination (no GPS)", () => {
  const myLoc = () => screen.getByRole("article", { name: "My location" });

  it("the picker is offered before GPS is asked; the start carries into Directions from a tapped building", async () => {
    const loc = open("/map");
    await screen.findByRole("heading", { name: "Campus Map" });
    await userEvent.click(within(myLoc()).getByRole("button", { name: "Choose starting point" }));
    await userEvent.click(await within(screen.getByRole("dialog")).findByRole("button", { name: /^Hometel\s*building$/ }));
    expect(loc.current).toBe("/map?from=bldg-hometel");
    await vi.waitFor(() => expect(myLoc().querySelector(".start-line")?.textContent).toBe("Starting from Hometel"));

    await tap("Quezon Hall");
    await vi.waitFor(() => expect(within(card()).getByRole("button", { name: /Directions/ })).toBeEnabled());
    await userEvent.click(within(card()).getByRole("button", { name: /Directions/ }));
    expect(loc.current).toBe("/map?to=bldg-quezon-hall&from=bldg-hometel");
    await vi.waitFor(() => expect(startLine()).toBe("Hometel"));
  });

  it("Start here with no destination yet: map-only start is labelled", async () => {
    const loc = open("/map");
    await screen.findByRole("heading", { name: "Campus Map" });
    await startHere("Wellness Park");
    expect(loc.current).toBe("/map?from=map%3A8");
    await vi.waitFor(() => expect(myLoc().querySelector(".start-line")?.textContent).toBe("Starting from Wellness Park (map only)"));
  });

  it("after GPS is denied the picker is still there and works", async () => {
    const loc = open("/map", undefined, { ok: false, reason: "denied" });
    await screen.findByRole("heading", { name: "Campus Map" });
    await userEvent.click(within(myLoc()).getByRole("button", { name: "Use my location" }));
    expect(await within(myLoc()).findByText(/You didn’t allow location access/)).toBeInTheDocument();
    await userEvent.click(within(myLoc()).getByRole("button", { name: "Choose starting point" }));
    const mapList = await within(screen.getByRole("dialog")).findByRole("list", { name: "Buildings on the campus map" });
    await userEvent.click(within(mapList).getByRole("button", { name: /^Entrance \(Main Gate\)/ }));
    expect(loc.current).toBe("/map?from=map%3A41");
    expect(within(myLoc()).queryByText(/You didn’t allow location access/)).not.toBeInTheDocument();
  });
});
