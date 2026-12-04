import { render, screen, fireEvent, cleanup } from "@testing-library/react";
import { afterEach, expect, it, vi } from "vitest";
import CategoryPage from "./pages/CategoryPage";
vi.mock("./AdminData", () => ({ kindLabels: {room:"Room"}, useAdminData: () => ({places:[
 {id:"a",kind:"building",name:"Building A"}, {id:"b",kind:"building",name:"Building B"},
 {id:"r1",kind:"room",name:"Alpha room",parentId:"a",floor:0,status:"verified",updatedAt:"2026-01-01"},
 {id:"r2",kind:"room",name:"Beta room",parentId:"b",floor:2,status:"unverified",updatedAt:"2026-02-01"}
]}) }));
vi.mock("./components/AdminPlaceTable", () => ({default: ({places}:any) => <div>{places.map((p:any) => <div key={p.id}>{p.name}</div>)}</div>}));
vi.mock("./components/PlaceFormDrawer", () => ({default: () => null}));
afterEach(cleanup);
it("combines building and floor filters and restores all rows on clear", () => {
 render(<CategoryPage kind="room" description="Rooms" />);
 fireEvent.change(screen.getByLabelText("Building"), {target:{value:"a"}});
 fireEvent.change(screen.getByLabelText("Floor"), {target:{value:"0"}});
 expect(screen.getByText("Alpha room")).toBeTruthy();
 expect(screen.queryByText("Beta room")).toBeNull();
 fireEvent.click(screen.getByText("Clear filters"));
 expect(screen.getByText("Beta room")).toBeTruthy();
});
