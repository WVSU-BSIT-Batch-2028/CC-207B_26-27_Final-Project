import { useEffect, useState } from "react";
import { useAdminData } from "../AdminData";
import type { AdminProcess } from "../types";
export default function ProcessEditor({ guide, onClose, onSaved }: { guide: AdminProcess | null; onClose: () => void; onSaved: () => void }) {
 const { places, saveProcess } = useAdminData();
 const [value,setValue] = useState<AdminProcess>(() => guide ? structuredClone(guide) : {id:`proc-${crypto.randomUUID()}`,name:"",status:"unverified",isPublished:false,requirements:[],steps:[]});
 const [preview,setPreview] = useState(false), [busy,setBusy] = useState(false), [error,setError] = useState("");
 const [dirty,setDirty] = useState(false);
 useEffect(() => {
  const prevent = (event: BeforeUnloadEvent) => { if (dirty) { event.preventDefault(); event.returnValue = ""; } };
  window.addEventListener("beforeunload",prevent);
  return () => window.removeEventListener("beforeunload",prevent);
 },[dirty]);
 const offices = places.filter(p => p.kind === "office");
 const locked = Boolean(guide?.publishedOnce || guide?.isPublished);
 function change(next: Partial<AdminProcess>) { setValue(v => ({...v,...next})); setDirty(true); }
 function close() { if (!dirty || window.confirm("Discard unsaved process changes?")) onClose(); }
 async function save(mode: "draft" | "publish" | "archive") {
  if (mode === "publish" && !window.confirm("Publish this guide? Confirm that its instructions and source have been verified.")) return;
  if (mode === "archive" && !window.confirm("Archive this guide? It will be hidden from students. Existing progress will be retained.")) return;
  if (mode !== "archive" && (!value.name.trim() || value.steps.some(s => !s.title.trim() || !s.action.trim()) || value.requirements.some(r => !r.text.trim()))) { setError("Enter a title and complete each requirement and step, or remove empty rows."); return; }
  if (mode === "publish" && (!value.source?.trim() || !value.steps.length)) { setError("Publishing requires a verification source and at least one step."); return; }
  setBusy(true); setError("");
  try { await saveProcess(value,mode); onSaved(); } catch(e) { setError(e instanceof Error ? e.message : "Could not save the guide."); setBusy(false); }
 }
 return <section className="admin-panel admin-process-editor" aria-label="Process editor">
  <div className="admin-page-heading"><div><h1>{guide ? "Edit process" : "New process"}</h1><p>{guide?.archived ? "Archived guide" : "Save a draft or verify and publish for students."}</p></div><button className="admin-button admin-button-outline" disabled={busy} onClick={close}>Cancel</button></div>
  {error && <p role="alert" className="admin-connection-error">{error}</p>}
  <button className="admin-button admin-button-outline" onClick={() => setPreview(!preview)}>{preview ? "Back to editing" : "Preview student content"}</button>
  {preview ? <article className="admin-process-preview"><p className="admin-help-text">Preview only — unpublished changes</p><h2>{value.name || "Untitled process"}</h2><p>{value.summary}</p><h3>Before you start</h3><p>{value.beforeYouStart || "No additional instructions."}</p><h3>Requirements</h3><ul>{value.requirements.map((r,i) => <li key={i}>{r.kind}: {r.text}</li>)}</ul><h3>Steps</h3><ol>{value.steps.map((s,i) => <li key={i}><strong>{s.title}</strong><p>{s.action}</p><p>{offices.find(o => o.id === s.officePlaceId)?.name}</p></li>)}</ol><p>Source: {value.source || "Not provided"}</p></article> : <fieldset disabled={busy} className="admin-process-fields">
   <label className="admin-field">Title<input value={value.name} onChange={e => change({name:e.target.value})} /></label>
   <label className="admin-field">Summary<textarea value={value.summary || ""} onChange={e => change({summary:e.target.value})} /></label>
   <label className="admin-field">Before you start<textarea value={value.beforeYouStart || ""} onChange={e => change({beforeYouStart:e.target.value})} /></label>
   <label className="admin-field">Verification source (required to publish)<input value={value.source || ""} onChange={e => change({source:e.target.value})} /></label>
   <h2>Requirements</h2>
   {value.requirements.map((r,i) => <div className="admin-process-edit-row" key={i}><label className="admin-field">Type<select value={r.kind} onChange={e => change({requirements:value.requirements.map((x,j) => j===i ? {...x,kind:e.target.value as "document" | "note"} : x)})}><option value="document">Document</option><option value="note">Note</option></select></label><label className="admin-field">Requirement {i+1}<textarea value={r.text} onChange={e => change({requirements:value.requirements.map((x,j) => j===i ? {...x,text:e.target.value} : x)})}/></label><button className="admin-button admin-button-outline" onClick={() => change({requirements:value.requirements.filter((_,j) => j!==i)})}>Remove requirement {i+1}</button></div>)}
   <button className="admin-button admin-button-outline" onClick={() => change({requirements:[...value.requirements,{position:value.requirements.length+1,kind:"document",text:""}]})}>Add requirement</button>
   <h2>Ordered steps</h2>{locked && <p>Step titles, offices and order are locked to preserve student progress. Create a new guide for structural changes.</p>}
   {value.steps.map((s,i) => <div className="admin-process-edit-row" key={i}><h3>Step {i+1}</h3><label className="admin-field">Step title<input disabled={locked} value={s.title} onChange={e => change({steps:value.steps.map((x,j) => j===i ? {...x,title:e.target.value} : x)})}/></label><label className="admin-field">Instructions<textarea value={s.action} onChange={e => change({steps:value.steps.map((x,j) => j===i ? {...x,action:e.target.value} : x)})}/></label><label className="admin-field">Responsible office<select disabled={locked} value={s.officePlaceId || ""} onChange={e => change({steps:value.steps.map((x,j) => j===i ? {...x,officePlaceId:e.target.value || undefined} : x)})}><option value="">No office / online step</option>{s.officePlaceId && !offices.some(o => o.id === s.officePlaceId) && <option value={s.officePlaceId}>Unavailable office ({s.officePlaceId})</option>}{offices.map(o => <option key={o.id} value={o.id}>{o.name}{o.status!=="verified" ? " (not published)" : ""}</option>)}</select></label><div className="admin-process-edit-actions">{[-1,1].map(d => <button key={d} className="admin-button admin-button-outline" disabled={locked || i+d<0 || i+d>=value.steps.length} onClick={() => {const steps=[...value.steps]; [steps[i],steps[i+d]]=[steps[i+d],steps[i]]; change({steps});}}>Move {d===-1 ? "up" : "down"}</button>)}<button className="admin-button admin-button-outline" disabled={locked} onClick={() => change({steps:value.steps.filter((_,j) => j!==i)})}>Remove step {i+1}</button></div></div>)}
   <button className="admin-button admin-button-outline" disabled={locked} onClick={() => change({steps:[...value.steps,{position:value.steps.length+1,title:"",action:""}]})}>Add step</button>
  </fieldset>}
  <div className="admin-process-edit-actions"><button className="admin-button admin-button-outline" disabled={busy} onClick={() => void save("draft")}>{busy ? "Saving…" : "Save draft"}</button><button className="admin-button admin-button-primary" disabled={busy} onClick={() => void save("publish")}>Verify & publish</button>{guide && !guide.archived && <button className="admin-button admin-button-outline" disabled={busy} onClick={() => void save("archive")}>Archive</button>}</div>
  <p className="admin-help-text">Saving a draft hides a previously published guide. Archived guides can be edited and published again.</p>
 </section>;
}
