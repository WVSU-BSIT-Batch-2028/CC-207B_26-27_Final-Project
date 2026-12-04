import { cleanup, render, screen, within } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { afterEach, expect, it, vi } from "vitest";
import { Route, Routes } from "react-router-dom";
import { liveGetPlace, liveOffices, liveProcesses } from "../../lib/data/live";
import { StoreProvider } from "../core";
import { LivePlaceDetail, LivePlaces } from "./Places";

vi.mock("../../lib/data/live", async (original) => ({
  ...await original<object>(), liveList: vi.fn(), liveGetPlace: vi.fn(), liveOffices: vi.fn(), liveProcesses: vi.fn(),
}));
afterEach(cleanup);

const building = { id: "bldg-admin", kind: "building", name: "Administration Building", status: "verified" } as const;
const office = (id: string, name: string, floor: number | null) => ({
  place: { id, kind: "office", name, status: "verified", floor: floor ?? undefined },
  parent: building,
}) as never;

it("groups published offices by building with floors and up to three services each", async () => {
  vi.mocked(liveOffices).mockResolvedValue([
    office("off-registrar", "Registrar's Office", 1),
    office("off-cashier", "Cashier", 1),
    office("off-osa", "Office of Student Affairs", 2),
  ]);
  vi.mocked(liveProcesses).mockResolvedValue([{
    id: "proc-transcript", name: "Transcript request", isDemo: false, requirements: [], source: "Registrar memo",
    steps: [{ position: 1, title: "Submit", action: "File", officePlaceId: "off-registrar" }],
  }, {
    id: "proc-clearance", name: "Clearance", isDemo: false, requirements: [], source: "Registrar memo",
    steps: [{ position: 1, title: "Sign", action: "Sign", officePlaceId: "off-registrar" }],
  }]);

  const { container } = render(<MemoryRouter><LivePlaces kind="office" query="" /></MemoryRouter>);

  expect(await screen.findByText("3 published offices in 1 building")).toBeVisible();
  const group = container.querySelector("details.dgroup") as HTMLElement;
  // Groups are collapsed <details>, so their rows are in the DOM but not "visible" until opened.
  expect(within(group).getByRole("heading", { name: "Administration Building" })).toBeInTheDocument();
  expect(within(group).getByText("3 offices, floors 1 and 2")).toBeInTheDocument();
  expect(within(group).getByText("Registrar's Office")).toBeInTheDocument();
  expect(within(group).getByText("Services: Transcript request · Clearance")).toBeInTheDocument();
  expect(within(group).getByText("Floor 2")).toBeInTheDocument();
});

it("shows an unrecorded office location as its own group rather than hiding the office", async () => {
  vi.mocked(liveOffices).mockResolvedValue([{ place: { id: "off-loose", kind: "office", name: "Loose Office", status: "verified" } } as never]);
  vi.mocked(liveProcesses).mockResolvedValue([]);
  render(<MemoryRouter><LivePlaces kind="office" query="" /></MemoryRouter>);
  expect(await screen.findByText("Loose Office")).toBeInTheDocument();
  expect(screen.getByText("Office location not recorded")).toBeInTheDocument();
  expect(screen.getByText("Floor not recorded")).toBeInTheDocument();
});

it("searches offices by a service they provide", async () => {
  vi.mocked(liveOffices).mockResolvedValue([office("off-registrar", "Registrar's Office", 1), office("off-cashier", "Cashier", 1)]);
  vi.mocked(liveProcesses).mockResolvedValue([{
    id: "proc-transcript", name: "Transcript request", isDemo: false, requirements: [], source: "Registrar memo",
    steps: [{ position: 1, title: "Submit", action: "File", officePlaceId: "off-registrar" }],
  }]);
  render(<MemoryRouter><LivePlaces kind="office" query="transcript" /></MemoryRouter>);
  expect(await screen.findByText("Registrar's Office")).toBeVisible();
  expect(screen.queryByText("Cashier")).toBeNull();
});

it("opens a live office with its gold box on the building plan and asks whether to go there", async () => {
  vi.mocked(liveGetPlace).mockResolvedValue({
    place: { id: "office-administration-f1-registrar", kind: "office", name: "Registrar", status: "verified", floor: 1 },
    parent: { id: "bldg-administration", kind: "building", name: "Administration Building", status: "verified" },
  } as never);
  render(
    <MemoryRouter initialEntries={["/directory/place/office-administration-f1-registrar"]}>
      <StoreProvider mode="live">
        <Routes><Route path="/directory/place/:id" element={<LivePlaceDetail />} /></Routes>
      </StoreProvider>
    </MemoryRouter>,
  );
  expect(await screen.findByRole("heading", { name: "Registrar" })).toBeInTheDocument();
  expect(screen.getByText("Do you want to go to this place?")).toBeInTheDocument();
  expect(screen.getByRole("img", { name: "Registrar location" })).toHaveClass("hl");
  expect(screen.getByRole("link", { name: /Yes, take me there/ })).toHaveAttribute(
    "href", "/map/start?for=administration&room=office-administration-f1-registrar");
  expect(screen.getByRole("link", { name: /Show on map/ })).toHaveAttribute(
    "href", "/map/place/administration?room=office-administration-f1-registrar&settled=1");
});

it("explains when an office is not on any floor plan instead of offering a route", async () => {
  vi.mocked(liveGetPlace).mockResolvedValue({
    place: { id: "office-unplaced", kind: "office", name: "Unplaced Office", status: "verified" },
    parent: { id: "bldg-administration", kind: "building", name: "Administration Building", status: "verified" },
  } as never);
  render(
    <MemoryRouter initialEntries={["/directory/place/office-unplaced"]}>
      <StoreProvider mode="live">
        <Routes><Route path="/directory/place/:id" element={<LivePlaceDetail />} /></Routes>
      </StoreProvider>
    </MemoryRouter>,
  );
  expect(await screen.findByText("Map placement is not available yet")).toBeInTheDocument();
  expect(screen.queryByText("Do you want to go to this place?")).toBeNull();
});
