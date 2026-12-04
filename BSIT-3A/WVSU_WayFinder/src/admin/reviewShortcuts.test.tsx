import { render, screen, fireEvent, cleanup } from "@testing-library/react";
import { MemoryRouter, Routes, Route, useLocation, useNavigate } from "react-router-dom";
import { afterEach, expect, it, vi } from "vitest";
import Overview from "./pages/OverviewPage";
import Directory from "./pages/DirectoryPage";
vi.mock("./AdminData", () => ({ kindLabels:{office:"Office"}, statusLabels:{unverified:"Needs review"}, useAdminData: () => ({activities:[],places:[{id:"pending",name:"Pending office",kind:"office",status:"unverified"},{id:"public",name:"Published office",kind:"office",status:"verified"}]}) }));
vi.mock("./components/PlaceFormDrawer", () => ({default: ({place}:any) => <div role="dialog">Editing {place.name}</div>}));
vi.mock("./components/AdminPlaceTable", () => ({StatusBadge: () => <span>Needs review</span>, default: ({places}:any) => <div>{places.map((p:any) => <div key={p.id}>{p.name}</div>)}</div>}));
afterEach(cleanup);
it("opens the selected pending record for review", () => {
 render(<MemoryRouter><Overview /></MemoryRouter>);
 fireEvent.click(screen.getByRole("button",{name:"Review Pending office"}));
 expect(screen.getByRole("dialog").textContent).toBe("Editing Pending office");
});
it("view all opens only unverified directory records", () => {
 render(<MemoryRouter><Routes><Route path="/" element={<Overview />} /><Route path="/admin/directory" element={<Directory />} /></Routes></MemoryRouter>);
 fireEvent.click(screen.getByRole("link",{name:"View all"}));
 expect(screen.getByText("Pending office")).toBeTruthy();
 expect(screen.queryByText("Published office")).toBeNull();
 fireEvent.click(screen.getByRole("button",{name:/^All /}));
 expect(screen.getByText("Published office")).toBeTruthy();
});

it("opens a pending record by its name",()=>{render(<MemoryRouter><Overview/></MemoryRouter>);fireEvent.click(screen.getByRole("button",{name:"Pending office"}));expect(screen.getByRole("dialog")).toHaveTextContent("Editing Pending office");});
function QueryProbe(){const location=useLocation(),navigate=useNavigate();return <><output data-testid="query">{location.search}</output><button onClick={()=>navigate("/admin/directory?q=Published")}>Open published search</button></>;}
it("keeps local search in sync with the URL and clears it",()=>{
 render(<MemoryRouter initialEntries={["/admin/directory?q=Pending"]}><Directory/><QueryProbe/></MemoryRouter>);
 expect(screen.getByLabelText("Search directory")).toHaveValue("Pending");
 fireEvent.change(screen.getByLabelText("Search directory"),{target:{value:"office"}});expect(screen.getByTestId("query")).toHaveTextContent("q=office");
 fireEvent.click(screen.getByRole("button",{name:"Clear directory search"}));expect(screen.getByTestId("query")).toBeEmptyDOMElement();
 fireEvent.click(screen.getByText("Open published search"));expect(screen.getByLabelText("Search directory")).toHaveValue("Published");expect(screen.queryByText("Pending office")).toBeNull();
});
