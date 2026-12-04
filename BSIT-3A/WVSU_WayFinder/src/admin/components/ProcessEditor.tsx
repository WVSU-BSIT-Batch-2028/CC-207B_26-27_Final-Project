import { useEffect, useId, useState, type ReactNode } from "react";
import { useAdminData } from "../AdminData";
import type { AdminProcess } from "../types";
import type { ProcessDocument } from "../../lib/types";
import { formatFileSize } from "../../lib/processDocuments";
import AdminConfirmDialog from "./AdminConfirmDialog";
import AdminIcon from "./AdminIcon";
import ProcessDocumentsPanel from "./ProcessDocumentsPanel";
import RequirementAttachment from "./RequirementAttachment";
import { ProcessMappingMeter, ProcessRouteStops, ProcessRouteTimeline } from "./ProcessRouteView";

type PendingConfirm = "discard" | "publish" | "archive" | "delete";

export default function ProcessEditor({
  guide,
  onClose,
  onSaved,
  onDeleted,
}: {
  guide: AdminProcess | null;
  onClose: () => void;
  onSaved: () => void;
  onDeleted?: () => void;
}) {
  const { places, saveProcess, deleteProcess } = useAdminData();
  const [value, setValue] = useState<AdminProcess>(() =>
    guide ? structuredClone(guide) : { id: `proc-${crypto.randomUUID()}`, name: "", status: "unverified", isPublished: false, requirements: [], steps: [] }
  );
  // Documents are saved on their own, so they live beside the guide's form state and never enter a save.
  const [documents, setDocuments] = useState<ProcessDocument[]>(() => guide?.documents ?? []);
  const [preview, setPreview] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [confirmError, setConfirmError] = useState("");
  const [pendingConfirm, setPendingConfirm] = useState<PendingConfirm | null>(null);
  const [dirty, setDirty] = useState(false);
  const titleId = useId();

  useEffect(() => {
    const prevent = (event: BeforeUnloadEvent) => {
      if (dirty) {
        event.preventDefault();
        event.returnValue = "";
      }
    };
    window.addEventListener("beforeunload", prevent);
    return () => window.removeEventListener("beforeunload", prevent);
  }, [dirty]);

  const offices = places.filter((p) => p.kind === "office");
  const locked = Boolean(guide?.publishedOnce || guide?.isPublished);
  const canDeleteDraft = Boolean(guide && !guide.publishedOnce && !guide.isPublished);
  // A guide is saved once it has a database row. Documents can only attach to a saved guide.
  const savedProcessId = guide ? guide.id : null;
  const stateLabel = guide?.archived ? "Archived" : guide ? (guide.isPublished && guide.status === "verified" ? "Published" : "Draft") : "New";

  function change(next: Partial<AdminProcess>) {
    setValue((v) => ({ ...v, ...next }));
    setDirty(true);
  }

  // Functional updates: an upload finishes asynchronously, so the form state may have moved on by then.
  function patchRequirement(index: number, patch: Partial<AdminProcess["requirements"][number]>) {
    setValue((v) => ({ ...v, requirements: v.requirements.map((x, j) => (j === index ? { ...x, ...patch } : x)) }));
    setDirty(true);
  }

  function close() {
    if (!dirty) {
      onClose();
      return;
    }
    setConfirmError("");
    setPendingConfirm("discard");
  }

  function validateForMode(mode: "draft" | "publish" | "archive"): string | null {
    if (mode !== "archive" && (!value.name.trim() || value.steps.some((s) => !s.title.trim() || !s.action.trim()) || value.requirements.some((r) => !r.text.trim()))) {
      return "Enter a title and complete each requirement and step, or remove empty rows.";
    }
    if (mode === "publish" && (!value.source?.trim() || !value.steps.length)) {
      return "Publishing requires a verification source and at least one step.";
    }
    return null;
  }

  function requestSave(mode: "draft" | "publish" | "archive") {
    const validation = validateForMode(mode);
    if (validation) {
      setError(validation);
      return;
    }
    setError("");
    if (mode === "draft") {
      void executeSave("draft");
      return;
    }
    setConfirmError("");
    setPendingConfirm(mode);
  }

  async function executeSave(mode: "draft" | "publish" | "archive") {
    setBusy(true);
    setError("");
    setConfirmError("");
    try {
      const normalized: AdminProcess = {
        ...value,
        requirements: value.requirements.map((item, idx) => ({ ...item, position: idx + 1 })),
        steps: value.steps.map((item, idx) => ({ ...item, position: idx + 1 })),
      };
      await saveProcess(normalized, mode);
      setDirty(false);
      setPendingConfirm(null);
      onSaved();
    } catch (e) {
      const message = e instanceof Error ? e.message : "Could not save the guide.";
      setError(message);
      setConfirmError(message);
      setBusy(false);
    }
  }

  async function executeDeleteDraft() {
    if (!guide) return;
    setBusy(true);
    setConfirmError("");
    try {
      await deleteProcess(guide.id, guide.name, documents.map((document) => document.storagePath));
      setDirty(false);
      setPendingConfirm(null);
      onDeleted?.();
    } catch (e) {
      setConfirmError(e instanceof Error ? e.message : "Could not delete this draft.");
      setBusy(false);
    }
  }

  return (
    <section className="admin-panel admin-process-editor ape" aria-labelledby={titleId}>
      <header className="ape-head">
        <div className="ape-head-copy">
          <button type="button" className="ape-back" disabled={busy} onClick={close}>
            <AdminIcon name="arrow-left" size={16} /> Processes
          </button>
          <div className="ape-title-row">
            <h1 id={titleId}>{guide ? "Edit process" : "New process"}</h1>
            <span className={`ape-state ape-state-${stateLabel.toLowerCase()}`}>{stateLabel}</span>
          </div>
          <p>{guide?.archived ? "Archived guide. Publish it again to make it visible." : "Save a draft, or verify and publish it for students."}</p>
        </div>
        <button type="button" className="admin-button admin-button-outline" onClick={() => setPreview(!preview)}>
          <AdminIcon name="eye" size={17} /> {preview ? "Back to editing" : "Preview student content"}
        </button>
      </header>

      {error && <p role="alert" className="admin-connection-error ape-alert">{error}</p>}

      {preview ? (
        <article className="admin-process-preview ape-preview">
          <p className="admin-help-text">Preview only — unpublished changes</p>
          <h2>{value.name || "Untitled process"}</h2>
          <p>{value.summary}</p>
          <h3>Before you start</h3>
          <p>{value.beforeYouStart || "No additional instructions."}</p>
          <h3>Requirements</h3>
          <ul>{value.requirements.map((r, i) => <li key={i}>{r.kind}: {r.text}{r.documentId && documents.find((d) => d.id === r.documentId) ? <small> (attached: {documents.find((d) => d.id === r.documentId)!.fileName})</small> : null}</li>)}</ul>
          {documents.length > 0 && <>
            <h3>Templates and samples</h3>
            <ul>{documents.map((d) => <li key={d.id}>{d.label} <small>({d.fileName}, {formatFileSize(d.sizeBytes)})</small></li>)}</ul>
          </>}
          <h3>Steps</h3>
          <ol>{value.steps.map((s, i) => <li key={i}><strong>{s.title}</strong><p>{s.action}</p><p>{offices.find((o) => o.id === s.officePlaceId)?.name}</p></li>)}</ol>
          <p>Source: {value.source || "Not provided"}</p>
        </article>
      ) : (
        <fieldset disabled={busy} className="admin-process-fields ape-fields">
          <Section index={1} title="Overview" hint="What students read first. Keep it short and plain.">
            <div className="ape-grid-2">
              <label className="admin-field ape-span-2">Title<input value={value.name} onChange={(e) => change({ name: e.target.value })} /></label>
              <label className="admin-field ape-span-2">Summary<textarea rows={2} value={value.summary || ""} onChange={(e) => change({ summary: e.target.value })} /></label>
              <label className="admin-field ape-span-2">Before you start<textarea rows={3} value={value.beforeYouStart || ""} onChange={(e) => change({ beforeYouStart: e.target.value })} /></label>
              <label className="admin-field ape-span-2">Verification source (required to publish)<input value={value.source || ""} onChange={(e) => change({ source: e.target.value })} /></label>
            </div>
          </Section>

          <Section index={2} title="Templates and sample documents" hint="Forms and samples students can download. Any file type on the list works, and uploads take effect right away.">
            <ProcessDocumentsPanel
              processId={savedProcessId}
              documents={documents}
              disabled={busy}
              onAdded={(document) => setDocuments((current) => [...current, document])}
              onRemoved={(document) => {
                setDocuments((current) => current.filter((item) => item.id !== document.id));
                // Clear the link locally; the database clears it too when the file is removed.
                setValue((v) => ({ ...v, requirements: v.requirements.map((x) => (x.documentId === document.id ? { ...x, documentId: undefined } : x)) }));
              }}
            />
          </Section>

          <Section index={3} title="Requirements" hint="Documents to bring and notes to read before visiting an office.">
            <div className="ape-rows">
              {value.requirements.map((r, i) => (
                <div className="ape-row-group" key={i}>
                <div className="ape-row">
                  <span className="ape-row-index">{i + 1}</span>
                  <label className="admin-field">Type<select value={r.kind} onChange={(e) => change({ requirements: value.requirements.map((x, j) => (j === i ? { ...x, kind: e.target.value as "document" | "note" } : x)) })}><option value="document">Document</option><option value="note">Note</option></select></label>
                  <label className="admin-field ape-row-wide">Requirement {i + 1}<textarea rows={2} value={r.text} onChange={(e) => change({ requirements: value.requirements.map((x, j) => (j === i ? { ...x, text: e.target.value } : x)) })} /></label>
                  <button type="button" className="admin-button admin-button-outline ape-icon-action" aria-label={`Remove requirement ${i + 1}`} onClick={() => change({ requirements: value.requirements.filter((_, j) => j !== i).map((x, idx) => ({ ...x, position: idx + 1 })) })}>
                    <AdminIcon name="close" size={15} /> Remove requirement {i + 1}
                  </button>
                </div>
                {r.kind === "document" && (
                  <RequirementAttachment
                    processId={savedProcessId}
                    requirementText={r.text}
                    documents={documents}
                    attachedId={r.documentId}
                    disabled={busy}
                    onChange={(documentId) => patchRequirement(i, { documentId })}
                    onUploaded={(document) => {
                      setDocuments((current) => [...current, document]);
                      patchRequirement(i, { documentId: document.id });
                    }}
                  />
                )}
                </div>
              ))}
            </div>
            <button type="button" className="admin-button admin-button-outline ape-add" onClick={() => change({ requirements: [...value.requirements, { position: value.requirements.length + 1, kind: "document", text: "" }] })}>
              <AdminIcon name="plus" size={16} /> Add requirement
            </button>
          </Section>

          <Section index={4} title="Ordered steps" hint="The route students follow. Once published, titles, offices and order are locked to protect student progress.">
            {locked && <p className="ape-lock-note"><AdminIcon name="alert" size={16} /> Step titles, offices and order are locked to preserve student progress. Create a new guide for structural changes.</p>}
            <section className="admin-route-editor-preview ape-route" aria-label="Route preview">
              <h3>Route preview</h3>
              <ProcessMappingMeter steps={value.steps} places={places} />
              <ProcessRouteStops steps={value.steps} places={places} />
              <ProcessRouteTimeline steps={value.steps} places={places} />
            </section>
            <div className="ape-rows">
              {value.steps.map((s, i) => (
                <div className="ape-step" key={i}>
                  <span className="ape-step-index">{i + 1}</span>
                  <div className="ape-step-body">
                    <div className="ape-grid-2">
                      <label className="admin-field">Step title<input disabled={locked} value={s.title} onChange={(e) => change({ steps: value.steps.map((x, j) => (j === i ? { ...x, title: e.target.value } : x)) })} /></label>
                      <label className="admin-field">Responsible office<select disabled={locked} value={s.officePlaceId || ""} onChange={(e) => change({ steps: value.steps.map((x, j) => (j === i ? { ...x, officePlaceId: e.target.value || undefined } : x)) })}><option value="">No office / online step</option>{s.officePlaceId && !offices.some((o) => o.id === s.officePlaceId) && <option value={s.officePlaceId}>Unavailable office ({s.officePlaceId})</option>}{offices.map((o) => <option key={o.id} value={o.id}>{o.name}{o.status !== "verified" ? " (not published)" : ""}</option>)}</select></label>
                      <label className="admin-field ape-span-2">Instructions<textarea rows={2} value={s.action} onChange={(e) => change({ steps: value.steps.map((x, j) => (j === i ? { ...x, action: e.target.value } : x)) })} /></label>
                    </div>
                    <div className="ape-step-actions">
                      {[-1, 1].map((d) => (
                        <button type="button" key={d} className="admin-button admin-button-outline" disabled={locked || i + d < 0 || i + d >= value.steps.length} onClick={() => { const steps = [...value.steps]; [steps[i], steps[i + d]] = [steps[i + d], steps[i]]; change({ steps: steps.map((x, idx) => ({ ...x, position: idx + 1 })) }); }}>Move {d === -1 ? "up" : "down"}</button>
                      ))}
                      <button type="button" className="admin-button admin-button-outline ape-danger" disabled={locked} onClick={() => change({ steps: value.steps.filter((_, j) => j !== i).map((x, idx) => ({ ...x, position: idx + 1 })) })}>Remove step {i + 1}</button>
                    </div>
                  </div>
                </div>
              ))}
            </div>
            <button type="button" className="admin-button admin-button-outline ape-add" disabled={locked} onClick={() => change({ steps: [...value.steps, { position: value.steps.length + 1, title: "", action: "" }] })}>
              <AdminIcon name="plus" size={16} /> Add step
            </button>
          </Section>
        </fieldset>
      )}

      <footer className="ape-actionbar">
        <p className="ape-actionbar-note">Saving a draft hides a previously published guide. Archived guides can be edited and published again.</p>
        <div className="ape-actionbar-buttons">
          {canDeleteDraft && (
            <button
              type="button"
              className="admin-button admin-button-outline ape-danger"
              disabled={busy}
              onClick={() => { setConfirmError(""); setPendingConfirm("delete"); }}
            >
              Delete draft
            </button>
          )}
          {guide && !guide.archived && <button type="button" className="admin-button admin-button-outline" disabled={busy} onClick={() => requestSave("archive")}>Archive</button>}
          <button type="button" className="admin-button admin-button-outline" disabled={busy} onClick={() => requestSave("draft")}>{busy ? "Saving…" : "Save draft"}</button>
          <button type="button" className="admin-button admin-button-primary" disabled={busy} onClick={() => requestSave("publish")}>Verify & publish</button>
        </div>
      </footer>

      {pendingConfirm === "discard" && (
        <AdminConfirmDialog
          titleId="admin-process-discard-title"
          title="Discard unsaved changes?"
          confirmLabel="Discard changes"
          busyLabel="Discarding…"
          busy={false}
          onCancel={() => setPendingConfirm(null)}
          onConfirm={() => { setDirty(false); setPendingConfirm(null); onClose(); }}
        >
          Are you sure you want to close the editor? Unsaved changes to <strong>{value.name || "this process"}</strong> will be lost.
        </AdminConfirmDialog>
      )}

      {pendingConfirm === "publish" && (
        <AdminConfirmDialog
          titleId="admin-process-publish-title"
          title="Publish process guide?"
          confirmLabel="Publish guide"
          busyLabel="Publishing…"
          busy={busy}
          error={confirmError}
          onCancel={() => { if (!busy) setPendingConfirm(null); }}
          onConfirm={() => void executeSave("publish")}
        >
          Confirm that instructions and the verification source for <strong>{value.name || "this process"}</strong> are accurate. Once published, step titles, order, and offices lock to preserve student progress.
        </AdminConfirmDialog>
      )}

      {pendingConfirm === "archive" && (
        <AdminConfirmDialog
          titleId="admin-process-archive-title"
          title="Archive process guide?"
          confirmLabel="Archive guide"
          busyLabel="Archiving…"
          busy={busy}
          error={confirmError}
          onCancel={() => { if (!busy) setPendingConfirm(null); }}
          onConfirm={() => void executeSave("archive")}
        >
          Are you sure you want to archive <strong>{value.name || "this process"}</strong>? It will be hidden from students while existing student progress is retained.
        </AdminConfirmDialog>
      )}

      {pendingConfirm === "delete" && (
        <AdminConfirmDialog
          titleId="admin-process-delete-title"
          title="Delete draft guide?"
          confirmLabel="Delete draft"
          busyLabel="Deleting…"
          busy={busy}
          error={confirmError}
          onCancel={() => { if (!busy) setPendingConfirm(null); }}
          onConfirm={() => void executeDeleteDraft()}
        >
          Are you sure you want to permanently delete the unpublished draft <strong>{value.name || guide?.id}</strong>? This cannot be undone.
        </AdminConfirmDialog>
      )}
    </section>
  );
}

function Section({ index, title, hint, children }: { index: number; title: string; hint?: string; children: ReactNode }) {
  const headingId = useId();
  return (
    <section className="ape-section" aria-labelledby={headingId}>
      <header className="ape-section-head">
        <span className="ape-section-index" aria-hidden="true">{index}</span>
        <div>
          <h2 id={headingId}>{title}</h2>
          {hint && <p>{hint}</p>}
        </div>
      </header>
      <div className="ape-section-body">{children}</div>
    </section>
  );
}
