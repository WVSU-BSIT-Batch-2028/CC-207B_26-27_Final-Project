import {render,screen,fireEvent,waitFor,cleanup} from "@testing-library/react";
import {it,expect,vi,afterEach} from "vitest";
import AuditLogPage from "./pages/AuditLogPage";
const load = vi.hoisted(()=>vi.fn());
vi.mock("./AdminData",()=>({useAdminData:()=>({loadAudit:load})}));
afterEach(()=>{cleanup();load.mockReset();});
it("shows change details and sends server filters",async()=>{
 load.mockResolvedValue([{id:"1",occurred_at:"2026-12-04T01:00:00Z",actor_label:"admin@test",entity:"places",record_id:"office",record_label:"Registrar",action:"updated",before_data:{name:"Office"},after_data:{name:"Registrar"},transaction_id:"42"}]);
 render(<AuditLogPage/>);
 expect(await screen.findByText("Record: office · Transaction: 42")).toBeTruthy();
 fireEvent.change(screen.getByLabelText("Record type"),{target:{value:"places"}});
 await waitFor(()=>expect(load).toHaveBeenLastCalledWith(expect.objectContaining({entity:"places"})));
 fireEvent.change(screen.getByLabelText("Search audit history"),{target:{value:"Registrar"}});
 fireEvent.click(screen.getByRole("button",{name:"Search"}));
 await waitFor(()=>expect(load).toHaveBeenLastCalledWith(expect.objectContaining({query:"Registrar"})));
 expect(screen.queryByRole("button",{name:"Delete"})).toBeNull();
});
it("explains failures and supports retry",async()=>{
 load.mockRejectedValueOnce(new Error("Migration required")).mockResolvedValue([]);
 render(<AuditLogPage/>);
 expect(await screen.findByRole("alert")).toBeTruthy();
 fireEvent.click(screen.getByText("Retry"));
 expect(await screen.findByText("No audit entries match these filters.")).toBeTruthy();
});
