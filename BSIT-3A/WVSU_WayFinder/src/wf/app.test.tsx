import fieldReport from "../../docs/campus-walking-evidence.md?raw";
import { fireEvent, render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router-dom";
import App from "../CampusPreview";
import { W } from "./core";
import { routeBetween } from "../lib/routing/graph";
import { previewAccess, redLineRouteFromPin, redSegments } from "./data/redWalkways";
import { routeFor } from "./screens/Map";
import { bundledPaths, campusPoint, catalog, normalize } from "./data/mapCatalog";
import synthetic from "../../mobile/test/fixtures/wf_cict_route.json";

const at = (url: string) => render(<MemoryRouter initialEntries={[url]}><App mode="demo" /></MemoryRouter>);

describe("redesigned WayFinder app", () => {
  beforeEach(() => localStorage.clear());

  it("Home shows the next class, its room and Find classroom", async () => {
    at("/home?returning=1");
    expect(await screen.findByText("Good morning, Juan.")).toBeInTheDocument();
    expect(screen.getByText("CIT 213", { selector: ".nc-code" })).toBeInTheDocument();
    expect(screen.getByText("ICT 306", { selector: ".room" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: /Find classroom/ })).toHaveAttribute("href", "/class/CIT%20213/1");
  });

  it("an empty schedule asks for a timetable scan", async () => {
    at("/home?first=1");
    expect(await screen.findByText("Add your class schedule")).toBeInTheDocument();
    expect(screen.getByRole("link", { name: /Scan timetable/ })).toHaveAttribute("href", "/scan");
  });

  it("profile setup blocks an empty student number", async () => {
    at("/profile?step=1");
    await userEvent.click(await screen.findByRole("button", { name: /Continue/ }));
    expect(await screen.findByText("Enter your student number. It’s on your WVSU ID.")).toBeInTheDocument();
  });

  it("Directory search finds the Registrar and the transcript process", async () => {
    at("/directory?q=transcript");
    expect(await screen.findByText("Registrar’s Office")).toBeInTheDocument();
    expect(screen.getByText("Request a Transcript of Records")).toBeInTheDocument();
  });

  it("Directory Rooms lists every building's rooms and finds a door code typed loosely", async () => {
    at("/directory?tab=rooms");
    expect(await screen.findByText(/424 places in 20 buildings/)).toBeInTheDocument();
    expect(screen.getByText("New Academic Building")).toBeInTheDocument();
    expect(screen.getByText("College of Nursing")).toBeInTheDocument();
  });

  it("Directory Rooms: 'nab 201' finds NAB 201 on floor 2, and a mapped room links to its floor plan", async () => {
    at("/directory?tab=rooms&q=nab%20201");
    expect(await screen.findByText("NAB 201")).toBeInTheDocument();
    expect(screen.getByText(/Floor 2 · Room/)).toBeInTheDocument();
    at("/directory?tab=rooms&q=ICT%20302");
    expect((await screen.findByText("ICT 302")).closest("a")).toHaveAttribute("href", expect.stringMatching(/^\/map\/place\/cict-building\?room=/));
  });

  it("QH 1 opens on Floor 1 of Quezon Hall, outlined in gold", async () => {
    at("/map/place/quezon-hall?floor=1&room=QH%201&settled=1");
    expect(await screen.findByText(/is outlined in gold/)).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Floor 1" })).toHaveAttribute("aria-pressed", "true");
  });

  it("the route view offers a walk preview from CICT", async () => {
    at("/map/route?from=cict-building&to=quezon-hall&preview=1");
    expect(await screen.findByRole("button", { name: /Preview walk/ })).toBeInTheDocument();
    expect(screen.getByText("Estimated access")).toBeInTheDocument();
  });

  it("filters campus starts and keeps the selected classroom", async () => {
    at("/map/start?for=quezon-hall&room=QH%201&places=1");
    const picker = within(screen.getByRole("dialog"));
    await userEvent.type(picker.getByRole("searchbox", { name: "Search campus places" }), "dentistry");
    expect(picker.queryByRole("button", { name: "Library" })).not.toBeInTheDocument();
    await userEvent.click(picker.getByRole("button", { name: "College of Dentistry" }));
    expect(await screen.findByText("QH 1", { selector: ".destchip b" })).toBeVisible();
  });

  it("snaps a dropped pin to a walkway before opening walking steps", async () => {
    at("/map/pin?for=quezon-hall&room=QH%201");
    const map = screen.getByRole("img", { name: "WVSU Main Campus map" });
    Object.defineProperties(map, {
      getScreenCTM: { value: () => ({ inverse: () => ({}) }) },
      createSVGPoint: { value: () => ({ x: 0, y: 0, matrixTransform() { return this; } }) },
    });
    const usePin = screen.getByRole("button", { name: "Use this point" });
    fireEvent.click(map, { clientX: 14, clientY: 170 });
    expect(usePin).toBeDisabled();
    const { a, b } = redSegments[0];
    const pin = [+(0.5 * (a[0] + b[0])).toFixed(1), +(0.5 * (a[1] + b[1]) + 1).toFixed(1)];
    const expected = redLineRouteFromPin(pin, "quezon-hall")!;
    expect(expected.pts[0]).not.toEqual(pin);
    fireEvent.click(map, { clientX: pin[0], clientY: pin[1] });
    expect(usePin).toBeEnabled();
    await userEvent.click(usePin);
    expect(document.querySelector("#Route path")).toHaveAttribute("d", "M" + expected.pts.map((pt) => pt.join(" ")).join(" L"));
    expect(screen.getByText("QH 1", { selector: ".destchip b" })).toBeVisible();
  });

  it("keeps the swapped Main Gate route open and asks for a new start on the building card", async () => {
    at("/map/route?from=main-gate&to=quezon-hall");
    await userEvent.click(await screen.findByRole("link", { name: "Swap" }));
    const route = routeFor("quezon-hall", "outline-entrancemaingate")!;
    expect(document.querySelector("#Route path")).toHaveAttribute("d", "M" + route.pts.map((p) => p.join(" ")).join(" L"));
    await userEvent.click(screen.getByRole("link", { name: "Swap" }));
    await userEvent.click(screen.getByRole("link", { name: "Quezon Hall" }));
    expect(screen.queryByText(/Check walking directions from/)).not.toBeInTheDocument();
    await userEvent.click(screen.getByRole("link", { name: "Choose a starting point" }));
    const picker = within(screen.getByRole("dialog"));
    expect(picker.getByText("Quezon Hall", { selector: ".destrow .h3" })).toBeVisible();
    expect(picker.getByRole("button", { name: /Choose a campus place/ })).toHaveAttribute("aria-expanded", "false");
  });

  it("keeps both CICT bends, reverses the sketch, and lets students change destination", async () => {
    at("/map/route?from=cict-building&to=quezon-hall&preview=1");
    const forward = [...routeFor("cict-building", "quezon-hall")!.pts];
    expect(document.querySelector("#Route path")).toHaveAttribute("d", "M" + forward.map((p) => p.join(" ")).join(" L"));
    await userEvent.click(screen.getByRole("link", { name: "Swap" }));
    expect(document.querySelector("#Route path")).toHaveAttribute("d", "M" + forward.reverse().map((p) => p.join(" ")).join(" L"));
    await userEvent.click(screen.getByRole("link", { name: "Change destination" }));
    await userEvent.type(screen.getByRole("textbox", { name: "Search campus" }), "ICT 106{Enter}");
    const result = await screen.findByRole("link", { name: /^ICT 106 ·/ });
    expect(result).toHaveAttribute("href", expect.stringContaining("from=quezon-hall&to=cict-building&room="));
  });

  it("preserves a panned camera link when opening QH 1 and returning to the preview", async () => {
    at("/map/route?from=cict-building&to=quezon-hall&preview=1&walk=done&camX=20&camY=-10");
    await userEvent.click(screen.getByRole("link", { name: "Open Floor 1" }));
    expect(screen.getByRole("link", { name: "Route" })).toHaveAttribute("href", expect.stringContaining("walk=done&preview=1&camX=20&camY=-10"));
    await userEvent.click(screen.getByRole("link", { name: "Route" }));
    expect(screen.getByRole("button", { name: "Replay" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Show the whole route" })).toBeInTheDocument();
  });

  it("checks Main Gate coverage for every mapped or inventoried destination", () => {
    const lines = fieldReport.split("## Segment log")[0]
      .split("\n").filter((line) => line.startsWith("| ") && !line.startsWith("| Building"));
    expect(lines).toHaveLength(50);
    for (const line of lines) {
      const name = line.split("|")[1].trim();
      const match = (Object.entries(W.places) as [string, { name: string; aka?: string[]; dbId?: string }][]).find(([, b]) =>
        [b.name, ...(b.aka ?? [])].some((label) => normalize(label) === normalize(name))
      );
      expect(match, name).toBeDefined();
      const [id, place] = match!;
      expect(routeBetween(bundledPaths, { buildingId: "landmark-entrance-main-gate" }, place.dbId ?? id), name).toBeNull();
      const sketch = routeFor("outline-entrancemaingate", id);
      expect(Boolean(sketch), name).toBe(id !== "outline-entrancemaingate" && Boolean(previewAccess[id]?.nodeId));
    }
  });

  it("routes between every connected entrance estimate without entering the verified graph", () => {
    const places = Object.keys(previewAccess).filter((id) => id !== "main-gate" && previewAccess[id].nodeId);
    expect(places).toHaveLength(41);
    for (const from of places) {
      for (const to of places) {
        if (from !== to) expect(routeFor(from, to), `${from} → ${to}`).toMatchObject({ verified: false });
      }
    }
    const pilot = routeFor("cict-building", "quezon-hall")!;
    const pixels = pilot.pts.slice(0, 4).map(([x, y]) => [Math.round(x * 4.12 - 32), Math.round(y * 4.12 - 418)]);
    expect(pixels).toEqual([[651, 843], [632, 832], [671, 782], [637, 754]]);
    expect(routeFor("quezon-hall", "cict-building")!.pts).toEqual([...pilot.pts].reverse());
    expect(routeFor("outline-entrancemaingate", "supply")).toMatchObject({ verified: false });
    expect(routeFor("coe", "nab")!.pts).toHaveLength(1);
  });

  it("connects each SQL record exactly once to its building and plan", () => {
    expect(catalog.buildings).toHaveLength(21);
    expect(catalog.rooms).toHaveLength(424);
    expect(catalog.plans).toHaveLength(49);
    expect(catalog.spots).toHaveLength(415);
    expect(new Set(catalog.rooms.map((r) => r.id)).size).toBe(424);
    for (const b of catalog.buildings) {
      const place = W.places[b.app];
      const rows = catalog.rooms.filter((r) => r.building_id === b.id);
      expect(Object.keys(place.rooms)).toEqual(rows.map((r) => r.id));
      for (const r of rows) {
        const view = place.rooms[r.id];
        const spot = catalog.spots.find((s) => s.place_id === r.id);
        expect(view.floor).toBe(r.floor);
        expect(place.plans[r.floor ?? 0]).toBeDefined();
        expect(view.rect).toEqual(spot ? [spot.x, spot.y, spot.w, spot.h] : null);
      }
    }
  });

  it.each([
    ["QH-1", "QH 1", 1, "Quezon Hall"],
    ["ICT-106", "ICT 106", 1, "CICT Building"],
    ["ICT306", "ICT 306", 3, "CICT Building"],
  ])("finds %s and highlights %s on Floor %s", async (query, label, floor, building) => {
    at("/map?q=" + query);
    const result = await screen.findByRole("link", { name: new RegExp("^" + label + " ·") });
    await userEvent.click(result);
    expect(screen.getByRole("heading", { name: label })).toBeInTheDocument();
    expect(screen.getByAltText(building + ", Floor " + floor + " plan")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: label + ", Floor " + floor })).toBeInTheDocument();
    await userEvent.click(screen.getByRole("button", { name: "Floor 2" }));
    expect(screen.queryByRole("button", { name: label + ", Floor " + floor })).not.toBeInTheDocument();
    await userEvent.click(screen.getByRole("button", { name: "Return to Floor " + floor }));
    expect(screen.getByRole("button", { name: label + ", Floor " + floor })).toBeInTheDocument();
  });

  it("opens a room with an unnumbered plan and no highlight", async () => {
    at("/map?q=MC%20LOBBY");
    await userEvent.click(await screen.findByRole("link", { name: /MC LOBBY/ }));
    expect(screen.getByText(/Floor not recorded · College of Communication/)).toBeInTheDocument();
    expect(screen.getByAltText("College of Communication, unnumbered floor plan")).toBeInTheDocument();
    expect(screen.getByText("Room position not recorded on the floor plan.")).toBeInTheDocument();
    expect(document.querySelector(".plan .hl")).toBeNull();
  });

  it("keeps QH 1 reachable when a named start has no verified route", async () => {
    at("/map/route?from=unlinked-start&to=quezon-hall&room=QH%201");
    expect(await screen.findByText(/Walking route unavailable/)).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Preview walk" })).not.toBeInTheDocument();
    await userEvent.click(screen.getByRole("link", { name: "View destination details" }));
    expect(screen.getByRole("button", { name: "QH 1, Floor 1" })).toBeInTheDocument();
  });

  it("uses ordered synthetic walkway points then returns from QH 1 to the completed route", async () => {
    const previous = { ...bundledPaths };
    Object.assign(bundledPaths, synthetic);
    try {
      at("/map/start?for=quezon-hall&room=QH%201&places=1");
      await userEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: "CICT Building" }));
      expect(screen.getByText("Walking route along verified walkways")).toBeInTheDocument();
      const projected = synthetic.nodes.map((n) => campusPoint([n.lng, n.lat]).join(" ")).join(" L");
      expect(document.querySelector("#Route path")).toHaveAttribute("d", "M" + projected);
      await userEvent.click(screen.getByRole("button", { name: "Preview walk" }));
      await userEvent.click(screen.getByRole("button", { name: "Skip to entrance" }));
      await userEvent.click(screen.getByRole("link", { name: "Open Floor 1" }));
      expect(screen.getByRole("button", { name: "QH 1, Floor 1" })).toBeInTheDocument();
      await userEvent.click(screen.getByRole("link", { name: "Route" }));
      expect(screen.getByRole("button", { name: "Replay" })).toBeInTheDocument();
      expect(document.querySelector("#Route path")).toHaveAttribute("d", "M" + projected);
    } finally {
      Object.assign(bundledPaths, previous);
    }
  });

  it("lets students zoom in, zoom out, wheel-zoom, and reset the camera in route mode", async () => {
    at("/map/route?from=cict-building&to=quezon-hall&preview=1&walk=done");
    const svg = await screen.findByRole("img", { name: "WVSU Main Campus map" });
    const vbWidth = () => Number(svg.getAttribute("viewBox")!.split(" ")[2]);
    const initialW = vbWidth();
    expect(initialW).toBeGreaterThan(0);

    await userEvent.click(screen.getByRole("button", { name: "Zoom in" }));
    const zoomedInW = vbWidth();
    expect(zoomedInW).toBeLessThan(initialW);
    expect(screen.getByRole("button", { name: "Show the whole route" })).toBeVisible();

    fireEvent.wheel(document.getElementById("routemap")!, { deltaY: -200 });
    expect(vbWidth()).toBeLessThan(zoomedInW);

    await userEvent.click(screen.getByRole("button", { name: "Zoom out" }));
    expect(vbWidth()).toBeGreaterThan(zoomedInW * 0.8);

    await userEvent.click(screen.getByRole("button", { name: "Show the whole route" }));
    expect(vbWidth()).toBeCloseTo(initialW, 1);
  });

  it("displays bundled building photos for Library, Nursing, COP, and Administration", async () => {
    for (const [id, name, file] of [
      ["library", "Library", "/wf/buildings/library.jpg"],
      ["nursing", "College of Nursing", "/wf/buildings/nursing.jpg"],
      ["cop", "COP Building", "/wf/buildings/cop.jpg"],
      ["administration", "Administration Building", "/wf/buildings/administration.jpg"],
    ] as const) {
      const view = at(`/map/place/${id}`);
      expect(await screen.findByRole("img", { name })).toHaveAttribute("src", file);
      view.unmount();
    }
  });
});
