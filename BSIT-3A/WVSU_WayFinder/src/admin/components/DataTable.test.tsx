import {render,screen,within} from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import {it,expect,vi} from "vitest";
import DataTable from "./DataTable";
import {csvCell} from "../csv";
it("pages records, sorts columns and exports selected rows across pages",async()=>{
 const create=vi.fn(()=>"blob:test");Object.defineProperty(URL,"createObjectURL",{value:create,configurable:true});Object.defineProperty(URL,"revokeObjectURL",{value:vi.fn(),configurable:true});vi.spyOn(HTMLAnchorElement.prototype,"click").mockImplementation(()=>{});
 const rows=Array.from({length:60},(_,i)=>({id:String(i),name:`Record ${i+1}`}));
 const {rerender}=render(<DataTable rows={rows} columns={[{key:"name",label:"Name",value:r=>r.name}]} />);
 expect(within(screen.getByRole("table")).getAllByRole("row")).toHaveLength(26);
 await userEvent.click(screen.getByRole("checkbox",{name:"Select all rows on this page"}));
 await userEvent.click(screen.getByRole("button",{name:"Next"}));await userEvent.click(screen.getByRole("checkbox",{name:"Select Record 26"}));
 await userEvent.click(screen.getByRole("button",{name:"Export selected (26)"}));expect(create).toHaveBeenCalledOnce();
 await userEvent.click(screen.getByRole("button",{name:/Name/}));await userEvent.click(screen.getByRole("button",{name:/Name/}));expect(screen.getByText("Record 60")).toBeVisible();
 rerender(<DataTable rows={rows.slice(0,2)} columns={[{key:"name",label:"Name",value:r=>r.name}]} />);expect(screen.getByRole("button",{name:"Export selected (0)"})).toBeDisabled();expect(screen.getByRole("button",{name:"Next"})).toBeDisabled();vi.restoreAllMocks();
});
it("escapes CSV and neutralizes spreadsheet formulas",()=>{expect(csvCell('=HYPERLINK("url")')).toBe('"\'=HYPERLINK(""url"")"');expect(csvCell('a,b')).toBe('"a,b"');});
