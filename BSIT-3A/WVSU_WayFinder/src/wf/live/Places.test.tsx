import { render, screen, cleanup, fireEvent } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router-dom";
import { afterEach, expect, it, vi } from "vitest";
import { liveList, liveGetPlace } from "../../lib/data/live";
import { StoreProvider } from "../core";
import { LivePlaces, LivePlaceDetail } from "./Places";
vi.mock("../../lib/data/live", async original => ({ ...await original<object>(), liveList: vi.fn(), liveGetPlace: vi.fn() }));
afterEach(cleanup);
it("shows saved server names and reloads changes when focus returns", async () => {
  vi.mocked(liveList).mockResolvedValue([{place:{id:"building-test",kind:"building",name:"Updated campus building",status:"verified"}}]);
  render(<MemoryRouter><LivePlaces kind="building" query="" /></MemoryRouter>);
  expect(await screen.findByText("Updated campus building")).toBeTruthy();
  vi.mocked(liveList).mockResolvedValue([{place:{id:"building-test",kind:"building",name:"Renamed campus building",status:"verified"}}]);
  fireEvent.focus(window);
  expect(await screen.findByText("Renamed campus building")).toBeTruthy();
  expect(screen.queryByText("Updated campus building")).toBeNull();
});
it("renders bundled building photos in LivePlaces and LivePlaceDetail when photoUrl is unset", async () => {
  vi.mocked(liveList).mockResolvedValue([{place:{id:"bldg-quezon-hall",kind:"building",name:"Quezon Hall",status:"verified"}}]);
  const list = render(<MemoryRouter><LivePlaces kind="building" query="" /></MemoryRouter>);
  expect(await screen.findByText("Quezon Hall")).toBeTruthy();
  expect(list.container.querySelector(".bc-img img")?.getAttribute("src")).toBe("/wf/buildings/quezon-hall.jpg");
  list.unmount();

  vi.mocked(liveGetPlace).mockResolvedValue({place:{id:"bldg-quezon-hall",kind:"building",name:"Quezon Hall",status:"verified"}});
  render(
    <MemoryRouter initialEntries={["/directory/place/bldg-quezon-hall"]}>
      <StoreProvider mode="live">
        <Routes><Route path="/directory/place/:id" element={<LivePlaceDetail />} /></Routes>
      </StoreProvider>
    </MemoryRouter>,
  );
  expect(await screen.findByRole("img", { name: "Quezon Hall" })).toHaveAttribute("src", "/wf/buildings/quezon-hall.jpg");
});
