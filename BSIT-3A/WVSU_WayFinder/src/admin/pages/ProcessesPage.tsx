import DataTable from "../components/DataTable";
import ProcessEditor from "../components/ProcessEditor";
import { useEffect, useEffectEvent, useState } from "react";
import { useAdminData } from "../AdminData";
import AdminIcon from "../components/AdminIcon";
import type { AdminProcess } from "../types";

const verificationLabels: Record<AdminProcess["status"], string> = {
  demo: "Sample",
  unverified: "Needs review",
  verified: "Verified",
};

type ProcessList =
  | { state: "loading" }
  | { state: "error"; message: string }
  | { state: "ready"; guides: AdminProcess[] };

export default function ProcessesPage() {
  const { loadProcesses, places } = useAdminData();
  const load = useEffectEvent(() => loadProcesses());
  const [editing, setEditing] = useState<AdminProcess | null | undefined>(undefined);
  const [notice,setNotice] = useState("");
  const [list, setList] = useState<ProcessList>({ state: "loading" });
  const [refreshCount, setRefreshCount] = useState(0);
  const [visibility, setVisibility] = useState("all");
  const [query, setQuery] = useState("");

  useEffect(() => {
    let active = true;
    load().then((guides) => {
      if (active) setList({ state: "ready", guides });
    }).catch((error: unknown) => {
      if (active) setList({
        state: "error",
        message: error instanceof Error ? error.message : "The process guides could not be loaded.",
      });
    });
  return () => { active = false; };
  }, [refreshCount]);

  function refresh() {
    setList({ state: "loading" });
    setRefreshCount((count) => count + 1);
  }

  const needle = query.trim().toLowerCase();
  const guides = list.state === "ready" ? list.guides : [];
  const filtered = guides.filter((guide) => (visibility === "all" || (visibility === "visible") === (guide.isPublished && guide.status === "verified")) && [guide.name, guide.id, guide.summary].some((text) => text?.toLowerCase().includes(needle)));
  const placeNames = new Map(places.map(({ id, name }) => [id, name]));

    if (editing !== undefined) return <ProcessEditor guide={editing} onClose={() => setEditing(undefined)} onSaved={() => {setEditing(undefined); setNotice("Process saved successfully."); refresh();}} />;

  return (
    <>
      {notice && <p role="status" className="admin-success-notice">{notice}</p>}
      <div className="admin-page-heading">
        <div>
          <h1>Processes</h1>
          <p>Review university process guides and check which ones are visible to students.</p>
        </div>
        <button className="admin-button admin-button-primary" onClick={() => setEditing(null)}>Add process</button>
        <button type="button" className="admin-button admin-button-outline" onClick={refresh} disabled={list.state === "loading"}>
          <AdminIcon name="refresh" size={17} /> Refresh
        </button>
      </div>

      {guides.length > 0 && <div className="admin-category-toolbar">
        <label className="admin-directory-search">
          <AdminIcon name="search" size={19} />
          <input type="search" aria-label="Search processes" placeholder="Search processes" value={query} onChange={(event) => setQuery(event.target.value)} />
        </label>
        <label>Visibility<select value={visibility} onChange={e => setVisibility(e.target.value)}><option value="all">All guides</option><option value="visible">Visible to students</option><option value="hidden">Hidden from students</option></select></label>
        <span className="admin-result-count">{filtered.length} of {guides.length} guides</span>
      </div>}

      <section className="admin-panel" aria-label="Process guides">
        {list.state === "loading" && <div className="admin-empty admin-empty-compact" role="status">Loading process guides…</div>}
        {list.state === "error" && <div className="admin-empty admin-empty-compact" role="alert">
          <strong>Could not load process guides</strong>
          <p>{list.message}</p>
        </div>}
        {list.state === "ready" && filtered.length === 0 && <div className="admin-empty admin-empty-compact">
          <strong>{guides.length ? "No matching guides" : "No process guides in Supabase"}</strong>
        </div>}
        {list.state === "ready" && <DataTable rows={filtered} filename="processes.csv" exportRow={g=>({...g})} columns={[{key:"name",label:"Process guide",value:g=>g.name,render:(guide) => (
          <details className="admin-process-record" key={guide.id}>
            <summary>
              <span className="admin-record-icon"><AdminIcon name="processes" /></span>
              <span className="admin-process-name"><strong>{guide.name}</strong><small>{guide.id}</small></span>
              <span className="admin-process-state">
                <span className={`admin-status admin-status-${guide.status}`}>{guide.archived ? "Archived" : verificationLabels[guide.status]}</span>
                <small>{guide.isPublished && guide.status === "verified" ? "Visible to students" : "Hidden from students"}</small>
              </span>
              <AdminIcon name="chevron" size={18} />
            </summary>
            <div className="admin-process-details">
              <button className="admin-button admin-button-outline" onClick={() => setEditing(guide)}>Edit process</button>
              <p className="admin-help-text">Last updated: {guide.updatedAt ? new Date(guide.updatedAt).toLocaleString() : "Not recorded"} · By: {guide.updatedBy || "Not recorded"}</p>
              <p className="admin-help-text">Verified: {guide.verifiedAt ? new Date(guide.verifiedAt).toLocaleString() : "Not verified"} · By: {guide.verifiedBy || "Not recorded"}</p>
              {guide.summary && <p>{guide.summary}</p>}
              {guide.beforeYouStart && <section>
                <h2>Before you start</h2>
                <p>{guide.beforeYouStart}</p>
              </section>}
              <section>
                <h2>Requirements</h2>
                {guide.requirements.length ? <ul>{guide.requirements.map((requirement) => (
                  <li key={requirement.position}>
                    <strong>{requirement.kind === "document" ? "Document" : "Note"}</strong>
                    <p>{requirement.text}</p>
                  </li>
                ))}</ul> : <p>No requirements recorded.</p>}
              </section>
              <section>
                <h2>Steps</h2>
                {guide.steps.length ? <ol>{guide.steps.map((step) => (
                  <li key={step.position} value={step.position}>
                    <strong>{step.title}</strong>
                    <p>{step.action}</p>
                    {step.officePlaceId && <small>{placeNames.get(step.officePlaceId) ?? step.officePlaceId}</small>}
                  </li>
                ))}</ol> : <p>No steps recorded.</p>}
              </section>
              {guide.source && <section>
                <h2>Source</h2>
                <p>{guide.source}</p>
              </section>}
            </div>
          </details>
        )},{key:"status",label:"Status",value:g=>g.archived?"Archived":verificationLabels[g.status]},{key:"updated",label:"Updated",value:g=>g.updatedAt||""}]} />}
      </section>
    </>
  );
}
