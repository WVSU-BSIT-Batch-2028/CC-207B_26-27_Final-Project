import { render, screen, cleanup, fireEvent } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { afterEach, expect, it, vi } from "vitest";
import { liveList } from "../../lib/data/live";
import { LivePlaces } from "./Places";
vi.mock("../../lib/data/live", async original => ({ ...await original<object>(), liveList: vi.fn() }));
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
