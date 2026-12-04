import {useState} from "react";
import type {AdminPlace} from "../AdminData";
import {useAdminData,kindLabels,statusLabels} from "../AdminData";
import DataTable from "./DataTable";
import AdminConfirmDialog from "./AdminConfirmDialog";
export function StatusBadge({status}:{status:AdminPlace["status"]}) {return <span className={`admin-status admin-status-${status}`}>{statusLabels[status]}</span>;}
export default function AdminPlaceTable({places,onEdit,allPlaces=places}:{places:AdminPlace[];onEdit:(p:AdminPlace)=>void;allPlaces?:AdminPlace[]}) {
 const {deletePlace}=useAdminData();const [target,setTarget]=useState<AdminPlace|null>(null),[busy,setBusy]=useState(false),[error,setError]=useState("");
 return <><DataTable rows={places} filename="locations.csv" exportRow={p=>({...p})} columns={[
 {key:"name",label:"Name",value:p=>p.name,render:p=><div className="admin-record-name"><span><strong>{p.name}</strong><small>{p.roomCode||p.shortName||p.id}</small></span></div>},
 {key:"kind",label:"Type",value:p=>kindLabels[p.kind]},
 {key:"where",label:"Where",value:p=>allPlaces.find(b=>b.id===p.parentId)?.name||"—"},
 {key:"status",label:"Status",value:p=>statusLabels[p.status],render:p=><StatusBadge status={p.status}/>},
 {key:"updated",label:"Updated",value:p=>Date.parse(p.updatedAtToken)||0,render:p=>p.updatedAt}
 ]} actions={p=><><button className="admin-text-action" onClick={()=>onEdit(p)}>Edit</button><button className="admin-text-action admin-text-action-danger" aria-label={`Delete ${p.name}`} onClick={()=>{setTarget(p);setError("");}}>Delete</button></>}/>
 {target&&<AdminConfirmDialog titleId="delete-place-title" title="Permanently delete location?" confirmLabel="Delete location" busyLabel="Deleting…" busy={busy} error={error} onCancel={()=>{if(!busy)setTarget(null);}} onConfirm={()=>{setBusy(true);deletePlace(target).then(()=>setTarget(null)).catch(e=>setError(e.message)).finally(()=>setBusy(false));}}>Delete <strong>{target.name}</strong>? This cannot be undone. Linked records prevent deletion; archive the location instead if those links must remain.</AdminConfirmDialog>}
 </>;
}
