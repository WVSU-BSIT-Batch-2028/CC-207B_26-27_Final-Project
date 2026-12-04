import { Link, useParams } from "react-router-dom";
import { CheckIcon, DocIcon, PinIcon } from "../../components/Icons";
import LoadError from "../../components/LoadError";
import Notice from "../../components/Notice";
import { DataBadge } from "../../components/PlaceCard";
import { getProcess } from "../../lib/data";
import { formatFileSize, processDocumentKind } from "../../lib/processDocuments";
import { progressStore, useProgress } from "../../lib/progress";
import { useAsync } from "../../lib/usePlaces";

export default function ProcessDetailPage({ id, load = getProcess, back = "/processes", officeRoute }: {
  id?: string; load?: typeof getProcess; back?: string; officeRoute?: (id: string) => Promise<string | null>;
} = {}) {
  const { processId = "" } = useParams();
  const key = id ?? processId;
  const res = useAsync(key, () => load(key));
  const progress = useProgress(key);
  const guide = res.state === "done" ? res.result.data : null;
  const officeIds = [...new Set(guide?.steps.flatMap(({ officePlaceId }) => officePlaceId ? [officePlaceId] : []))];
  const officeLinks = useAsync(JSON.stringify(officeIds), async () => ({
    data: new Map(await Promise.all(officeIds.map(async (officeId) =>
      [officeId, await officeRoute!(officeId).catch(() => null)] as const))),
    mode: "live",
  }), !!officeRoute && officeIds.length > 0);

  if (res.state === "loading") return <p className="muted" role="status">Loading…</p>;
  if (res.state === "error") return <section>{id === undefined && <Link to={back} className="back">← Processes</Link>}<LoadError what="this guide" onRetry={res.reload} /></section>;
  const p = res.result.data;
  if (!p) return <section><Link to={back} className="back">← Processes</Link><div className="card empty"><h2>Guide not available</h2><p className="muted">It may not be published yet.</p></div></section>;

  const docs = p.requirements.filter((r) => r.kind === "document");
  const notes = p.requirements.filter((r) => r.kind === "note");
  const done = progress.filter((position) => p.steps.some((step) => step.position === position));
  const current = p.steps.find((s) => !done.includes(s.position));
  const pct = p.steps.length ? Math.round((done.length / p.steps.length) * 100) : 0;
  const officeLink = (officeId?: string) => {
    if (!officeId) return;
    if (!officeRoute) return `/map?to=${encodeURIComponent(officeId)}`;
    if (officeLinks.state === "done") return officeLinks.result.data.get(officeId) ?? undefined;
  };

  return (
    <section className="process-detail">
      {id === undefined && <Link to={back} className="back">← Processes</Link>}
      <p className="eyebrow">STUDENT PROCESS</p>
      <div className="title-row"><h1 className="page-title">{p.name}</h1><DataBadge status={p.isDemo ? "demo" : "verified"} /></div>
      {p.summary && <p className="muted">{p.summary}</p>}
      {p.source && <p className="small">Source · {p.source}</p>}
      {res.result.notice && <Notice>{res.result.notice}</Notice>}

      <div className="process-grid">
        <div>
          <article className="card before">
            <div className="card-head"><span className="kind"><DocIcon /> Before you start</span></div>
            {p.beforeYouStart && <p>{p.beforeYouStart}</p>}
            {notes.map((n) => <p key={n.position}>{n.text}</p>)}
            <h3 className="sub-label">{p.isDemo ? "Required documents" : "Document checklist"}</h3>
            {docs.length ? <ul className="dots">{docs.map((d) => {
              const attached = d.documentId ? p.documents?.find((doc) => doc.id === d.documentId) : undefined;
              return (
                <li key={d.position}>
                  {d.text}
                  {attached && <> · <a className="link" href={attached.url} target="_blank" rel="noopener noreferrer">Download {attached.label} <span className="small">({attached.fileName})</span></a></>}
                </li>
              );
            })}</ul> : <p className="muted small">No documents listed.</p>}
          </article>
          {p.documents && p.documents.length > 0 && (
            <article className="card process-templates" aria-label="Templates and sample documents">
              <div className="card-head">
                <span className="kind"><DocIcon /> Templates and samples</span>
                <span className="badge">{p.documents.length}</span>
              </div>
              <p className="small muted">Download the form, fill it in, and bring it to the office listed in the steps.</p>
              <ul className="template-list">
                {p.documents.map((d) => (
                  <li key={d.id} className="template-item">
                    <span className="template-kind">{processDocumentKind(d.mimeType)}</span>
                    <span className="template-meta">
                      <strong>{d.label}</strong>
                      <small>{d.fileName} · {formatFileSize(d.sizeBytes)}</small>
                    </span>
                    <a className="btn ghost" href={d.url} download={d.fileName}>Download</a>
                  </li>
                ))}
              </ul>
            </article>
          )}
        </div>
        <div>
          <div className="card progress-card" aria-label="Progress">
            <span><strong>{done.length} of {p.steps.length}</strong> steps completed</span>
            <span className="bar"><span style={{ width: `${pct}%` }} /></span>
          </div>
          <ol className="steps">
            {p.steps.map((s) => {
              const isDone = done.includes(s.position);
              const isCurrent = current?.position === s.position;
              const to = officeLink(s.officePlaceId);
              return (
                <li key={s.position} className={`step${isDone ? " done" : ""}${isCurrent ? " current" : ""}`}>
                  <span className="step-dot">{isDone ? <CheckIcon /> : s.position}</span>
                  <div className={isCurrent ? "card step-card" : "step-card plain"}>
                    <div className="card-head">
                      <span className="step-no">STEP {s.position}</span>
                      {isCurrent && <span className="badge current-badge">Current</span>}
                      {isDone && <span className="badge verified">Done</span>}
                    </div>
                    <strong className="place-name">{s.title}</strong>
                    <p className="muted">{s.action}</p>
                    <div className="actions">
                      {to ? (
                        <Link className={isCurrent ? "btn primary" : "btn ghost"} to={to}><PinIcon /> Show office on map</Link>
                      ) : (
                        <span className="tbc small-tbc">Office location unconfirmed</span>
                      )}
                      <button className="btn ghost" onClick={() => progressStore.toggle(p.id, s.position)} aria-pressed={isDone}>
                        {isDone ? "Mark not done" : "Mark step complete"}
                      </button>
                    </div>
                  </div>
                </li>
              );
            })}
          </ol>
          {done.length > 0 && <button className="link-btn" onClick={() => progressStore.reset(p.id)}>Reset progress</button>}
        </div>
      </div>

      {id === undefined && (current ? (
        <div className="next-step-bar" role="region" aria-label="Next step">
          <div>
            <span className="eyebrow">NEXT STEP</span>
            <strong className="place-name">{current.title}</strong>
            <span className="muted small">{current.action}</span>
          </div>
          <div className="next-step-actions">
            {officeLink(current.officePlaceId) && <Link className="btn gold" to={officeLink(current.officePlaceId)!}>Take me there</Link>}
            <button className="btn ghost" onClick={() => progressStore.toggle(p.id, current.position)}><CheckIcon /> Mark step complete</button>
          </div>
        </div>
      ) : (
        <Notice tone="info">All steps completed. 🎉</Notice>
      ))}
    </section>
  );
}
