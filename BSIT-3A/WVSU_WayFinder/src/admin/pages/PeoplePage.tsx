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
    <section className="admin-panel admin-table-panel">{rows.length ? <div className="admin-table-wrap"><table className="admin-table"><thead><tr><th>Name</th><th>Role</th><th>Unit</th><th>Phone</th></tr></thead><tbody>{rows.map((person, index) => <tr key={`${person.name}-${index}`}><td><strong>{person.name}</strong>{person.cred && <small className="admin-table-secondary">{person.cred}</small>}</td><td>{person.role}</td><td>{person.unit}</td><td>{person.phone || "Not listed"}</td></tr>)}</tbody></table></div> : <div className="admin-empty"><strong>No matching people</strong><p>Try another name or clear the unit filter.</p></div>}</section>
  </>;
}
