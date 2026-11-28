import { render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router-dom";
import App from "../App";
import { W } from "./core";
import { bundledPaths, campusPoint, catalog } from "./data/mapCatalog";
import synthetic from "../../mobile/test/fixtures/wf_cict_route.json";

const at = (url: string) => render(<MemoryRouter initialEntries={[url]}><App /></MemoryRouter>);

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
    expect(screen.getByText("Quezon Hall entrance")).toBeInTheDocument();
  });

  it("connects each SQL record exactly once to its building and plan", () => {
    expect(catalog.buildings).toHaveLength(20);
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
    at("/map/start?for=quezon-hall&room=QH%201&places=1");
    await userEvent.click(within(screen.getByRole("dialog")).getByRole("button", { name: "CICT Building" }));
    expect(await screen.findByText(/No verified walking route/)).toBeInTheDocument();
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
});
