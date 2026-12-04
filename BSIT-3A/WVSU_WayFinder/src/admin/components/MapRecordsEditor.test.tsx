import {render,screen,fireEvent,waitFor,cleanup} from "@testing-library/react";
import {it,expect,vi,afterEach} from "vitest";
import MapRecordsEditor from "./MapRecordsEditor";
import MapPicker from "./MapPicker";
const api=vi.hoisted(()=>({load:vi.fn(),save:vi.fn()}));
vi.mock("../AdminData",()=>({useAdminData:()=>({places:[],loadMapRecords:api.load,saveMapRecord:api.save})}));
afterEach(()=>{cleanup();vi.resetAllMocks();});
it("creates a draft walking node through the guarded map API",async()=>{
 api.load.mockResolvedValue([]);api.save.mockResolvedValue(undefined);render(<MapRecordsEditor/>);
 await waitFor(()=>expect(screen.getByRole("button",{name:"Add record"})).not.toBeDisabled());
 fireEvent.change(screen.getByLabelText("Record type"),{target:{value:"walk_nodes"}});fireEvent.click(screen.getByRole("button",{name:"Add record"}));
 fireEvent.change(screen.getByLabelText(/^ID/),{target:{value:"test-node"}});fireEvent.change(screen.getByLabelText(/^Longitude/),{target:{value:"122.56"}});fireEvent.change(screen.getByLabelText(/^Latitude/),{target:{value:"10.71"}});
 fireEvent.click(screen.getByRole("button",{name:"Save record"}));
 await waitFor(()=>expect(api.save).toHaveBeenCalledWith("walk_nodes","test-node",null,{id:"test-node",lng:122.56,lat:10.71,status:"unverified"},false));
 expect(await screen.findByText("Map record saved.")).toBeVisible();
});
it("supports placing coordinates by keyboard",()=>{
 const pick=vi.fn();render(<MapPicker onPick={pick}/>);const map=screen.getByRole("application",{name:"Campus coordinate picker"});fireEvent.keyDown(map,{key:"ArrowRight"});fireEvent.keyDown(map,{key:"Enter"});expect(pick).toHaveBeenCalledOnce();const [lng,lat]=pick.mock.calls[0][0];expect(lng).toBeGreaterThan(122);expect(lat).toBeGreaterThan(10);
});

it("defers loading until the map layers workspace opens and focuses editing",async()=>{
 api.load.mockResolvedValue([]);const {rerender}=render(<MapRecordsEditor active={false}/>);expect(api.load).not.toHaveBeenCalled();
 rerender(<MapRecordsEditor active/>);await screen.findByText("No floor plans yet");expect(api.load).toHaveBeenCalledTimes(7);
 fireEvent.click(screen.getByRole("button",{name:"Create the first record"}));expect(screen.queryByLabelText("Record type")).toBeNull();expect(screen.getByLabelText(/^ID/)).toHaveFocus();
 fireEvent.click(screen.getByRole("button",{name:"Cancel"}));expect(screen.getByLabelText("Record type")).toBeVisible();
});
