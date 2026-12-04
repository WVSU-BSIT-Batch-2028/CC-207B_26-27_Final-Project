import DataTable from "../components/DataTable";
import { useState } from "react";
import { WF } from "../../wf/data/data";
import AdminIcon from "../components/AdminIcon";

interface Person { name: string; cred?: string; role: string; unit: string; phone?: string; }
const people: Person[] = WF.people;
export default function PeoplePage() {
  const [query, setQuery] = useState("");
  const [unit, setUnit] = useState("");
  const needle = query.trim().toLowerCase();
  const rows = people.filter(person => (!unit || person.unit === unit) && (!needle || [person.name, person.cred, person.role, person.unit, person.phone].some(value => value?.toLowerCase().includes(needle))));
  return <>
    <div className="admin-page-heading"><div><h1>People</h1><p>Campus contacts shown in the student People directory.</p></div></div>
    <div className="admin-category-toolbar">
      <label className="admin-directory-search"><AdminIcon name="search" /><input aria-label="Search people" placeholder="Search name, role, unit or phone" value={query} onChange={event => setQuery(event.target.value)} /></label>
      <label>Unit<select value={unit} onChange={event => setUnit(event.target.value)}><option value="">All units</option>{[...new Set(people.map(person => person.unit))].sort().map(value => <option key={value}>{value}</option>)}</select></label>
      <button className="admin-button admin-button-outline" onClick={() => { setQuery(""); setUnit(""); }}>Clear filters</button>
      <span className="admin-result-count">{rows.length} of {people.length} contacts</span>
    </div>
    <p className="admin-help-text">These contacts come from the shared student directory file. Editing them in the portal is not yet supported.</p>
    <section className="admin-panel admin-table-panel"><DataTable rows={rows.map(p=>({...p,id:p.name+"-"+p.unit}))} filename="people.csv" columns={[{key:"name",label:"Name",value:p=>p.name},{key:"role",label:"Role",value:p=>p.role},{key:"unit",label:"Unit",value:p=>p.unit},{key:"phone",label:"Phone",value:p=>p.phone||"Not listed"}]} /></section>
  </>;
}
