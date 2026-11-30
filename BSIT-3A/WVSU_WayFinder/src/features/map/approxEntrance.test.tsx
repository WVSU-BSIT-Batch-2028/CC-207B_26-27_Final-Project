// Quezon Hall pilot: an approved MAP ESTIMATE of the door (data-intake/entrance-map-estimates.csv,
// qh-entrance-main) versus a surveyed, connected entrance. LIVE mode against the LOCAL rehearsal records
// (mobile/test/fixtures/local-quezon-hall.json) answered by a small fake of Supabase REST; the map hook is
// replaced by a recorder so the test sees exactly which pins and route line the page hands to the map.
// The surveyed route in case 3 is SYNTHETIC test data (a straight line gate → Quezon Hall), never survey data.
import csvText from "../../../data-intake/entrance-map-estimates.csv?raw";
import { act, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import local from "../../../mobile/test/fixtures/local-quezon-hall.json";
import { distanceToBuildingM, parseBuildings, type Building } from "./buildings";
import { distanceM } from "../../lib/routing/graph";
import type { BuildingOptions, Pin } from "./useMapLibre";
import type { LocationOutcome } from "../../lib/location";

type Rows = Record<string, Record<string, unknown>[]>;

const rec = vi.hoisted(() => ({ pins: [] as Pin[], route: null as [number, number][] | null, opts: undefined as BuildingOptions | undefined, gps: { ok: false, reason: "unavailable" } as LocationOutcome }));
vi.mock("../../lib/location", async (orig) => ({ ...(await orig<typeof import("../../lib/location")>()), getLocation: async () => rec.gps }));
vi.mock("./buildings", async (orig) => {
  const real = await orig<typeof import("./buildings")>();
  const fx = (await import("../../../mobile/test/fixtures/local-quezon-hall.json")).default;
  return { ...real, campusBuildingsOnce: async () => real.parseBuildings(fx.features as Parameters<typeof real.parseBuildings>[0]) };
});
vi.mock("./useMapLibre", async (orig) => {
  const real = await orig<typeof import("./useMapLibre")>();
  const { parseBuildings: parse } = await import("./buildings");
  const fx = (await import("../../../mobile/test/fixtures/local-quezon-hall.json")).default;
  const outlines = parse(fx.features as Parameters<typeof parse>[0]); // one stable array: the page stores it in state
  return {
    ...real,
    useMapLibre: (_c: unknown, pins: Pin[], route: [number, number][] | null, opts?: BuildingOptions) => {
      rec.pins = pins; rec.route = route; rec.opts = opts;
      return { basemapFailed: false, mapError: null, buildings: outlines, reveal: () => {} };
    },
  };
});

const shapes: Building[] = parseBuildings(local.features as Parameters<typeof parseBuildings>[0]);
const shape = (name: string) => shapes.find((b) => b.name === name)!;
function centroid(name: string) {
  const ring = shape(name).polygons[0][0];
  return { lng: ring.reduce((a, p) => a + p[0], 0) / ring.length, lat: ring.reduce((a, p) => a + p[1], 0) / ring.length };
}

/** The approved estimate exactly as the team's CSV records it (strings, so all six decimals are kept). */
function csvEstimate() {
  const [head, ...lines] = csvText.trim().split("\n");
  const cols = head.split(",");
  const row = lines.map((l: string) => l.split(",")).find((c: string[]) => c[cols.indexOf("entrance_id")] === "qh-entrance-main")!;
  return { id: row[cols.indexOf("entrance_id")], lat: row[cols.indexOf("latitude")], lng: row[cols.indexOf("longitude")], source: row[cols.indexOf("source")] };
}
const CSV = csvEstimate();
/** The entrances row the pilot would add: approved for display, explicitly a map estimate, on no walkway. */
const estimateRow = { id: CSV.id, building_id: "bldg-quezon-hall", name: "Quezon Hall door (map estimate)", lng: Number(CSV.lng), lat: Number(CSV.lat), node_id: null, status: "verified", position_source: "map_estimate" };

/** Just enough PostgREST (same as quezonHallTrip.test.tsx): eq / in / ilike / or, limit, the parent embed. */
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
      if (["select", "order", "limit"].includes(k)) return true;
      if (k === "or") return v.replace(/^\(|\)$/g, "").split(",").some((p) => { const d = p.indexOf("."); return test(r, p.slice(0, d), p.slice(d + 1)); });
      return test(r, k, v);
    })).map((r) => ({ ...r }));
    if ((u.searchParams.get("select") ?? "").includes("parent:parent_id(")) for (const r of out) r.parent = db.places.find((p) => p.id === r.parent_id) ?? null;
    const limit = Number(u.searchParams.get("limit") ?? NaN);
    if (Number.isFinite(limit)) out = out.slice(0, limit);
    return { ok: true, status: 200, json: async () => out };
  });
}

const base = local as unknown as Rows;
const noEntrance = (): Rows => base;
const estimateOnly = (): Rows => ({ ...base, entrances: [estimateRow] });
/** Estimate + a SYNTHETIC verified gate → Quezon Hall walkway and connected entrance (importer row shapes). */
function estimateAndSurveyed(): Rows {
  const gate = centroid("Entrance (Main Gate)"), qh = centroid("Quezon Hall");
  const at = (t: number) => ({ lng: gate.lng + (qh.lng - gate.lng) * t, lat: gate.lat + (qh.lat - gate.lat) * t });
  let door = 1;
  for (let t = 0.5; t <= 1; t += 0.005) { if (distanceToBuildingM(shape("Quezon Hall"), at(t).lng, at(t).lat) < 2) break; door = t; }
  const pts: [string, { lng: number; lat: number }][] = [["gate-main", at(0)], ["j-1", at(door / 3)], ["j-2", at((door * 2) / 3)], ["qh-door", at(door)]];
  return {
    ...base,
    places: [...base.places, { id: "landmark-entrance-main-gate", kind: "landmark", name: "Entrance (Main Gate)", short_name: null, room_code: null, room_label: null, floor: null, parent_id: null, ...gate, status: "verified" }],
    building_features: [...base.building_features, { feature_id: 41, place_id: "landmark-entrance-main-gate", status: "verified" }],
    walk_nodes: pts.map(([id, p]) => ({ id: `n-${id}`, ...p, status: "verified" })),
    walk_edges: pts.slice(1).map(([id, p], i) => ({ id: `w-${pts[i][0]}--${id}`, from_node: `n-${pts[i][0]}`, to_node: `n-${id}`, length_m: distanceM(pts[i][1], p), status: "verified" })),
    entrances: [
      estimateRow,
      { id: "ent-qh-door", building_id: "bldg-quezon-hall", name: "Quezon Hall main entrance", ...pts[3][1], node_id: "n-qh-door", status: "verified", position_source: "survey" },
      { id: "ent-gate-main", building_id: "landmark-entrance-main-gate", name: "Main Gate (inside the gate)", ...gate, node_id: "n-gate-main", status: "verified", position_source: "survey" },
    ],
  };
}

let renderApp: typeof import("../../test-utils").renderApp;
beforeEach(async () => {
  vi.stubEnv("VITE_SUPABASE_URL", "https://local.test");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "sb_publishable_test");
  vi.resetModules();
  ({ renderApp } = await import("../../test-utils"));
  rec.pins = []; rec.route = null; rec.opts = undefined; rec.gps = { ok: false, reason: "unavailable" };
});
afterEach(() => { vi.unstubAllEnvs(); vi.unstubAllGlobals(); });

const APPROX_MSG = "The entrance pin is approximate. Walking directions will be available after the walkway is surveyed.";
const NO_ENTRANCE_QH = "No verified entrance is recorded for Quezon Hall yet, so walking directions are unavailable.";
const directions = () => screen.getByRole("article", { name: "Directions" });
const destination = () => screen.getByRole("article", { name: "Destination" });
const pin = (kind: Pin["kind"]) => rec.pins.filter((p) => p.kind === kind);

/** A student opens the map, taps Quezon Hall's outline, then taps Directions on its card. */
async function directionsToQuezonHall(db: Rows) {
  vi.stubGlobal("fetch", fakeRest(db));
  const loc = renderApp("/map");
  await screen.findByRole("heading", { name: "Campus Map" });
  await act(async () => rec.opts!.onBuildingTap(shape("Quezon Hall")));
  const card = await screen.findByTestId("building-card");
  const go = within(card).getByRole("button", { name: /Directions/ });
  await vi.waitFor(() => expect(go).toBeEnabled());
  await userEvent.click(go);
  expect(loc.current).toBe("/map?to=bldg-quezon-hall");
  await within(destination()).findByRole("heading", { name: "Quezon Hall" });
  return loc;
}
/** No walking time, distance or route line anywhere. */
function expectNoRoute() {
  expect(rec.route).toBeNull();
  expect(within(directions()).queryByText(/\bmin\b/)).not.toBeInTheDocument();
  expect(within(directions()).queryByText(/\d+ m\b/)).not.toBeInTheDocument();
}

describe("Quezon Hall arrival point (Directions from the building card)", () => {
  it("1. no entrance: unchanged — no arrival pin, the existing no-entrance message, no route", async () => {
    await directionsToQuezonHall(noEntrance());
    expect(await within(directions()).findByText(NO_ENTRANCE_QH)).toBeInTheDocument();
    expect(pin("approx-entrance")).toEqual([]);
    expect(pin("entrance")).toEqual([]);
    expect(within(destination()).queryByText(/Approximate entrance/)).not.toBeInTheDocument();
    expectNoRoute();
  });

  it("2. estimate only: the doorway is the arrival point, labelled, at the CSV coordinates; no time, distance or line", async () => {
    expect(CSV).toEqual({ id: "qh-entrance-main", lat: "10.713271", lng: "122.562621", source: "Map estimate" });
    await directionsToQuezonHall(estimateOnly());
    expect(await within(directions()).findByText(APPROX_MSG)).toBeInTheDocument();
    expect(within(destination()).getByText("Approximate entrance")).toBeInTheDocument();
    expect(within(destination()).getByText("Map estimate")).toBeInTheDocument();
    expectNoRoute();

    const [approx] = pin("approx-entrance");
    expect(pin("approx-entrance")).toHaveLength(1);
    expect(approx).toMatchObject({ id: "qh-entrance-main", lng: 122.562621, lat: 10.713271, title: "Approximate entrance" });
    expect(pin("entrance")).toEqual([]); // never drawn as a surveyed (gold) entrance
    // The building-centre destination pin is a different marker at a different point (~17 m away).
    const [dest] = pin("dest");
    expect(dest).toMatchObject({ lng: 122.562676, lat: 10.71313, title: "Destination: Quezon Hall" });
    expect(distanceM(dest, approx)).toBeGreaterThan(10);

    // Choosing a start never turns the estimate into a route.
    await userEvent.click(screen.getByRole("button", { name: "Choose starting point" }));
    await userEvent.click(within(screen.getByRole("dialog")).getAllByRole("button", { name: /^Hometel/ })[0]);
    expect(await within(directions()).findByText(APPROX_MSG)).toBeInTheDocument();
    expect(pin("approx-entrance")).toHaveLength(1);
    expectNoRoute();
  });

  it("3. estimate + connected surveyed entrance: routes to the surveyed door and hides the estimate", async () => {
    await directionsToQuezonHall(estimateAndSurveyed());
    expect(await within(directions()).findByText("Choose where you’re starting from to get walking directions.")).toBeInTheDocument();
    expect(pin("approx-entrance")).toEqual([]);
    expect(pin("entrance").map((p) => p.id)).toEqual(["ent-qh-door"]);

    await userEvent.click(screen.getByRole("button", { name: "Choose starting point" }));
    await userEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: /^Entrance \(Main Gate\)/ }));
    expect(await within(directions()).findByText(/min$/)).toBeInTheDocument();
    expect(rec.route).not.toBeNull();
    expect(within(destination()).getByText("Quezon Hall main entrance")).toBeInTheDocument();
    expect(within(destination()).queryByText(/Approximate entrance/)).not.toBeInTheDocument();
    expect(screen.queryByText(APPROX_MSG)).not.toBeInTheDocument();
    expect(pin("approx-entrance")).toEqual([]);
  });
});

describe("unchanged around the estimate", () => {
  const QH1 = "/map?to=room-quezon-hall-f1-qh1";
  async function openQh1(db: Rows, gps?: LocationOutcome) {
    if (gps) rec.gps = gps;
    vi.stubGlobal("fetch", fakeRest(db));
    renderApp(QH1);
    await screen.findByRole("article", { name: "Inside the building" });
  }
  async function expectQh1Highlighted() {
    const inside = screen.getByRole("article", { name: "Inside the building" });
    expect(within(inside).getByText("QH 1", { selector: "dd" })).toBeInTheDocument();
    expect(await within(inside).findByRole("img", { name: "QH 1 highlighted on the floor plan" })).toBeInTheDocument();
  }

  it("QH 1 with only the estimate: floor highlight kept, arrival pin shown, no route", async () => {
    await openQh1(estimateOnly());
    expect(await within(directions()).findByText(APPROX_MSG)).toBeInTheDocument();
    expect(pin("approx-entrance")).toHaveLength(1);
    await expectQh1Highlighted();
    expectNoRoute();
  });

  it("GPS arrival choices still come first (±30 m reaches Quezon Hall and Hometel)", async () => {
    await openQh1(estimateOnly(), { ok: true, fix: { ...centroid("Quezon Hall"), accuracy: 30 } });
    await userEvent.click(screen.getByRole("button", { name: "Use my location" }));
    expect(await within(directions()).findByText("Your location (±30 m) could be Quezon Hall or Hometel. Are you at Quezon Hall?")).toBeInTheDocument();
    expect(within(directions()).getByRole("button", { name: "I’m at Quezon Hall" })).toBeInTheDocument();
    expect(within(directions()).getByRole("button", { name: "I’m at Hometel" })).toBeInTheDocument();
    await expectQh1Highlighted();
  });

  it("a building with no estimate (Hometel) keeps the existing message and gets no arrival pin", async () => {
    vi.stubGlobal("fetch", fakeRest(estimateOnly()));
    renderApp("/map?to=bldg-hometel");
    expect(await within(await screen.findByRole("article", { name: "Directions" })).findByText("No verified entrance is recorded for Hometel yet, so walking directions are unavailable.")).toBeInTheDocument();
    expect(pin("approx-entrance")).toEqual([]);
  });
});
