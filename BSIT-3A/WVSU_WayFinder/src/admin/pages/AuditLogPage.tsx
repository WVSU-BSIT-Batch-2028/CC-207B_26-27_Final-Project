import { useEffect, useEffectEvent, useState } from "react";
import { useAdminData } from "../AdminData";
import type { AuditEntry } from "../types";
const entities: Record<string,string> = {floor_plans:"Floor plans",floor_plan_rooms:"Room positions",building_features:"Building polygons",walk_nodes:"Walking nodes",walk_edges:"Walking paths",entrances:"Entrances",room_code_prefixes:"Room prefixes",places:"Locations",faculty_directory:"Faculty",people:"Officials",processes:"Processes",process_steps:"Process steps",process_requirements:"Requirements",wayfinder_admins:"Administrator access",users:"Accounts"};
const show = (value: unknown) => value == null ? "—" : typeof value === "object" ? JSON.stringify(value) : String(value);
export default function AuditLogPage() {
 const {loadAudit} = useAdminData();
 const load = useEffectEvent(loadAudit);
 const [rows,setRows] = useState<AuditEntry[]>([]), [query,setQuery] = useState(""), [search,setSearch] = useState("");
 const [entity,setEntity] = useState(""), [action,setAction] = useState("");
 const [before,setBefore] = useState<string>(), [refresh,setRefresh] = useState(0);
 const [busy,setBusy] = useState(true), [error,setError] = useState(""), [more,setMore] = useState(false);
 useEffect(() => {
  let active=true; setBusy(true); setError("");
  if (!before) setRows([]);
  load({query:search,entity,action,before}).then(data => {if(active) {setRows(old => before ? [...old,...data] : data);setMore(data.length===50);}}).catch(e => {if(active) setError(e instanceof Error ? e.message : "Unable to load audit history.");}).finally(() => {if(active) setBusy(false);});
  return () => {active=false;};
 },[search,entity,action,before,refresh]);
 return <>
  <div className="admin-page-heading"><div><h1>Audit log</h1><p>Permanent change history, visible only to active administrators.</p></div><button type="button" className="admin-button admin-button-outline" disabled={busy} onClick={() => {setBefore(undefined);setRefresh(n=>n+1);}}>Refresh</button></div>
  <form className="admin-category-toolbar" onSubmit={e=>{e.preventDefault();setBefore(undefined);setSearch(query.trim());setRefresh(n=>n+1);}}>
   <label className="admin-directory-search"><input type="search" aria-label="Search audit history" placeholder="Search record, ID or administrator" value={query} onChange={e=>setQuery(e.target.value)} /></label>
   <label>Record type<select value={entity} onChange={e=>{setEntity(e.target.value);setBefore(undefined);}}><option value="">All types</option>{Object.entries(entities).map(([key,label])=><option key={key} value={key}>{label}</option>)}</select></label>
   <label>Action<select value={action} onChange={e=>{setAction(e.target.value);setBefore(undefined);}}><option value="">All actions</option>{["created","updated","published","unpublished","archived","deleted"].map(a=><option key={a}>{a}</option>)}</select></label>
   <button className="admin-button admin-button-primary" type="submit">Search</button>
   <button className="admin-button admin-button-outline" type="button" onClick={()=>{setQuery("");setSearch("");setEntity("");setAction("");setBefore(undefined);}}>Clear filters</button>
  </form>
  <p className="admin-help-text">History starts when audit logging is enabled. A single save may have several entries; matching transaction IDs identify related changes. Times are shown in Asia/Manila.</p>
  {error && <div role="alert" className="admin-connection-error">{error}<button type="button" onClick={()=>setRefresh(n=>n+1)}>Retry</button></div>}
  {busy && <p role="status">Loading audit history…</p>}
  {!busy && !error && !rows.length && <div className="admin-empty">No audit entries match these filters.</div>}
  <section className="admin-panel" aria-label="Audit history">
   {rows.map(row => {
    const keys=[...new Set([...Object.keys(row.before_data || {}),...Object.keys(row.after_data || {})])].filter(k=>JSON.stringify(row.before_data?.[k])!==JSON.stringify(row.after_data?.[k]));
    return <details className="admin-audit-entry" key={row.id}><summary><strong>{row.record_label}</strong><span>{entities[row.entity] || row.entity} · {row.action}</span><time>{new Date(row.occurred_at).toLocaleString("en-PH",{timeZone:"Asia/Manila"})}</time><span>{row.actor_label}</span></summary>
     <p className="admin-help-text">Record: {row.record_id} · Transaction: {row.transaction_id}</p>
     <div className="admin-table-wrap"><table className="admin-table"><thead><tr><th>Changed field</th><th>Before</th><th>After</th></tr></thead><tbody>{keys.map(key=><tr key={key}><th>{key.replaceAll("_"," ")}</th><td>{show(row.before_data?.[key])}</td><td>{show(row.after_data?.[key])}</td></tr>)}</tbody></table></div>
    </details>;
   })}
  </section>
  {more && !error && <button className="admin-button admin-button-outline" disabled={busy} onClick={()=>setBefore(rows[rows.length-1]?.id)}>Load older entries</button>}
 </>;
}
