import ProcessEditor from "../components/ProcessEditor";
import { useEffect, useEffectEvent, useState } from "react";
import { useAdminData } from "../AdminData";
import AdminIcon from "../components/AdminIcon";
import AdminPagination from "../components/AdminPagination";
import { ProcessMappingMeter, ProcessRouteStops, ProcessRouteTimeline } from "../components/ProcessRouteView";
import type { AdminProcess } from "../types";
import { formatFileSize, processDocumentKind } from "../../lib/processDocuments";
import "../processes.css";

const PROCESS_PAGE_SIZE = 25;

const verificationLabels: Record<AdminProcess["status"], string> = {
  demo: "Sample",
  unverified: "Needs review",
  verified: "Verified",
};

type ProcessList =
  | { state: "loading" }
  | { state: "error"; message: string }
  | { state: "ready"; guides: AdminProcess[] };

const isLive = (guide: AdminProcess) => Boolean(guide.isPublished && guide.status === "verified");

export default function ProcessesPage() {
  const { loadProcesses, places } = useAdminData();
  const load = useEffectEvent(() => loadProcesses());
  const [editing, setEditing] = useState<AdminProcess | null | undefined>(undefined);
  const [notice, setNotice] = useState("");
  const [list, setList] = useState<ProcessList>({ state: "loading" });
  const [refreshCount, setRefreshCount] = useState(0);
  const [visibility, setVisibility] = useState<"all" | "visible" | "hidden">("all");
  const [query, setQuery] = useState("");
  const [page, setPage] = useState(1);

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
  const filtered = guides.filter((guide) => (visibility === "all" || (visibility === "visible") === isLive(guide)) && [guide.name, guide.id, guide.summary].some((text) => text?.toLowerCase().includes(needle)));
  const totalPages = Math.max(1, Math.ceil(filtered.length / PROCESS_PAGE_SIZE));
  const currentPage = Math.min(page, totalPages);
  useEffect(() => {
    setPage((current) => (current > totalPages ? totalPages : current));
  }, [totalPages]);
  const pagedGuides = filtered.slice((currentPage - 1) * PROCESS_PAGE_SIZE, currentPage * PROCESS_PAGE_SIZE);
  const placeNames = new Map(places.map(({ id, name }) => [id, name]));

  const liveCount = guides.filter(isLive).length;
  const draftCount = guides.filter((guide) => !isLive(guide) && !guide.archived).length;
  const templateCount = guides.reduce((sum, guide) => sum + (guide.documents?.length ?? 0), 0);

  if (editing !== undefined) {
    return (
      <ProcessEditor
        guide={editing}
        onClose={() => setEditing(undefined)}
        onSaved={() => { setEditing(undefined); setNotice("Process saved successfully."); refresh(); }}
        onDeleted={() => { setEditing(undefined); setNotice("Draft process deleted."); refresh(); }}
      />
    );
  }

  return (
    <div className="apr">
      {notice && (
        <div className="admin-success-notice" role="status">
          <span><AdminIcon name="check" size={17} /> {notice}</span>
          <button type="button" className="admin-close-button" onClick={() => setNotice("")} aria-label="Dismiss notification">
            <AdminIcon name="close" size={16} />
          </button>
        </div>
      )}

      <div className="admin-page-heading">
        <div>
          <h1>Processes</h1>
          <p>Shape the step-by-step guides students follow. Upload the forms they need, check the route, and publish when it is verified.</p>
        </div>
        <div className="admin-page-heading-actions">
          <button type="button" className="admin-button admin-button-outline" onClick={refresh} disabled={list.state === "loading"}>
            <AdminIcon name="refresh" size={17} /> Refresh
          </button>
          <button type="button" className="admin-button admin-button-primary" onClick={() => setEditing(null)}>
            <AdminIcon name="plus" size={19} /> Add process
          </button>
        </div>
      </div>

      {list.state === "ready" && guides.length > 0 && (
        <dl className="apr-stats" aria-label="Process summary">
          <div className="apr-stat"><dt>Guides</dt><dd>{guides.length}</dd></div>
          <div className="apr-stat apr-stat-live"><dt>Visible to students</dt><dd>{liveCount}</dd></div>
          <div className="apr-stat apr-stat-draft"><dt>Drafts and review</dt><dd>{draftCount}</dd></div>
          <div className="apr-stat"><dt>Templates attached</dt><dd>{templateCount}</dd></div>
        </dl>
      )}

      {guides.length > 0 && (
        <div className="apr-toolbar">
          <label className="admin-directory-search apr-search">
            <AdminIcon name="search" size={19} />
            <input type="search" aria-label="Search processes" placeholder="Search by title, ID or summary" value={query} onChange={(event) => setQuery(event.target.value)} />
          </label>
          <div className="apr-segments" role="group" aria-label="Filter by visibility">
            {([["all", "All"], ["visible", "Visible"], ["hidden", "Hidden"]] as const).map(([value, label]) => (
              <button key={value} type="button" aria-pressed={visibility === value} onClick={() => setVisibility(value)}>{label}</button>
            ))}
          </div>
          <span className="apr-count">{filtered.length} of {guides.length} guides</span>
        </div>
      )}

      <section className="apr-list" aria-label="Process guides">
        {list.state === "loading" && <div className="admin-empty admin-empty-compact" role="status">Loading process guides…</div>}
        {list.state === "error" && <div className="admin-empty admin-empty-compact" role="alert">
          <strong>Could not load process guides</strong>
          <p>{list.message}</p>
        </div>}
        {list.state === "ready" && filtered.length === 0 && <div className="admin-empty admin-empty-compact apr-empty">
          <AdminIcon name="processes" size={26} />
          <strong>{guides.length ? "No matching guides" : "No process guides yet"}</strong>
          {!guides.length && <p>Add the first process to start building student guides.</p>}
        </div>}
        {pagedGuides.map((guide) => {
          const live = isLive(guide);
          const documents = guide.documents ?? [];
          return (
            <details className="apr-card" key={guide.id}>
              <summary>
                <span className="apr-card-icon"><AdminIcon name="processes" size={20} /></span>
                <span className="apr-card-main">
                  <strong>{guide.name}</strong>
                  <small>{guide.id}</small>
                </span>
                <span className="apr-card-badges">
                  <span className={`admin-status admin-status-${guide.status}`}>{guide.archived ? "Archived" : verificationLabels[guide.status]}</span>
                  <small className={`apr-visibility${live ? " is-live" : ""}`}>{live ? "Visible to students" : "Hidden from students"}</small>
                  <span className="apr-card-meta">{guide.steps.length} steps · {documents.length} {documents.length === 1 ? "template" : "templates"}</span>
                </span>
                <span className="apr-card-route"><ProcessMappingMeter steps={guide.steps} places={places} compact /></span>
                <span className="apr-card-chevron"><AdminIcon name="chevron" size={18} /></span>
              </summary>

              <div className="apr-card-body">
                <div className="apr-card-toolbar">
                  <p className="admin-help-text">
                    Last updated {guide.updatedAt ? new Date(guide.updatedAt).toLocaleString() : "not recorded"} by {guide.updatedBy || "not recorded"}
                    {" · "}Verified {guide.verifiedAt ? new Date(guide.verifiedAt).toLocaleString() : "not yet"}{guide.verifiedBy ? ` by ${guide.verifiedBy}` : ""}
                  </p>
                  <button type="button" className="admin-button admin-button-primary" onClick={() => setEditing(guide)}>
                    <AdminIcon name="edit" size={16} /> Edit process
                  </button>
                </div>

                {guide.summary && <p className="apr-lead">{guide.summary}</p>}

                <div className="apr-columns">
                  <div className="apr-col">
                    {guide.beforeYouStart && <section className="apr-block">
                      <h2>Before you start</h2>
                      <p>{guide.beforeYouStart}</p>
                    </section>}

                    <section className="apr-block" aria-label={`${guide.name} templates`}>
                      <h2>Templates and samples <span className="apr-block-count">{documents.length}</span></h2>
                      {documents.length ? (
                        <ul className="apr-docs">
                          {documents.map((document) => (
                            <li key={document.id}>
                              <span className="apr-doc-kind" aria-hidden="true">{processDocumentKind(document.mimeType)}</span>
                              <span className="apr-doc-meta">
                                <strong>{document.label}</strong>
                                <small>{document.fileName} · {formatFileSize(document.sizeBytes)}</small>
                              </span>
                              <a className="admin-button admin-button-outline" href={document.url} target="_blank" rel="noopener noreferrer">
                                <AdminIcon name="external" size={14} /> Open
                              </a>
                            </li>
                          ))}
                        </ul>
                      ) : <p className="apr-muted">No templates attached. Upload one from Edit process.</p>}
                    </section>

                    <section className="apr-block">
                      <h2>Requirements</h2>
                      {guide.requirements.length ? <ul className="apr-requirements">{guide.requirements.map((requirement) => (
                        <li key={requirement.position}>
                          <span className={`apr-chip apr-chip-${requirement.kind}`}>{requirement.kind === "document" ? "Document" : "Note"}</span>
                          <p>{requirement.text}</p>
                        </li>
                      ))}</ul> : <p className="apr-muted">No requirements recorded.</p>}
                    </section>
                  </div>

                  <div className="apr-col">
                    <section className="apr-block apr-route-section" aria-label={`${guide.name} route`}>
                      <h2>Route</h2>
                      <ProcessMappingMeter steps={guide.steps} places={places} />
                      <ProcessRouteStops steps={guide.steps} places={places} />
                      <ProcessRouteTimeline steps={guide.steps} places={places} />
                    </section>

                    <section className="apr-block">
                      <h2>Step instructions</h2>
                      {guide.steps.length ? <ol className="apr-steps">{guide.steps.map((step) => (
                        <li key={step.position} value={step.position}>
                          <strong>{step.title}</strong>
                          <p>{step.action}</p>
                          {step.officePlaceId && <small>{placeNames.get(step.officePlaceId) ?? step.officePlaceId}</small>}
                        </li>
                      ))}</ol> : <p className="apr-muted">No steps recorded.</p>}
                    </section>

                    {guide.source && <section className="apr-block">
                      <h2>Source</h2>
                      <p>{guide.source}</p>
                    </section>}
                  </div>
                </div>
              </div>
            </details>
          );
        })}
        <AdminPagination page={currentPage} pageSize={PROCESS_PAGE_SIZE} totalItems={filtered.length} onPageChange={setPage} />
      </section>
    </div>
  );
}
