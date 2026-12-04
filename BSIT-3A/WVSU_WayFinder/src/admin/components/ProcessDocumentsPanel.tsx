import { useRef, useState, type DragEvent } from "react";
import { useAdminData } from "../AdminData";
import type { ProcessDocument } from "../../lib/types";
import {
  PROCESS_DOCUMENT_ACCEPT,
  PROCESS_DOCUMENT_MAX_BYTES,
  formatFileSize,
  processDocumentKind,
  resolveProcessDocument,
} from "../../lib/processDocuments";
import AdminIcon from "./AdminIcon";

/**
 * Sample and template files for one guide. Documents are stored outside the guide's save, so uploading or removing
 * one never changes the guide's revision and never affects an open draft. The guide must be saved first.
 */
export default function ProcessDocumentsPanel({
  processId,
  documents,
  onAdded,
  onRemoved,
  disabled,
}: {
  processId: string | null;
  documents: ProcessDocument[];
  onAdded: (document: ProcessDocument) => void;
  onRemoved: (document: ProcessDocument) => void;
  disabled: boolean;
}) {
  const { uploadProcessDocument, deleteProcessDocument } = useAdminData();
  const inputRef = useRef<HTMLInputElement>(null);
  const [label, setLabel] = useState("");
  const [dragging, setDragging] = useState(false);
  const [uploading, setUploading] = useState(false);
  const [removingId, setRemovingId] = useState<string | null>(null);
  const [confirmingId, setConfirmingId] = useState<string | null>(null);
  const [error, setError] = useState("");

  if (!processId) {
    return (
      <div className="ape-doc-empty" role="note">
        <AdminIcon name="layers" size={22} />
        <div>
          <strong>Save the draft to attach templates</strong>
          <p>Documents attach to a saved guide. Save the draft, then reopen it to upload sample forms.</p>
        </div>
      </div>
    );
  }

  const busy = uploading || removingId !== null || disabled;

  async function upload(file: File) {
    setError("");
    if (!resolveProcessDocument(file)) {
      setError("Choose a PDF, Word, Excel, PowerPoint or image file.");
      return;
    }
    if (file.size > PROCESS_DOCUMENT_MAX_BYTES) {
      setError("Choose a document smaller than 10 MB.");
      return;
    }
    setUploading(true);
    try {
      const document = await uploadProcessDocument(processId!, file, label);
      onAdded(document);
      setLabel("");
      if (inputRef.current) inputRef.current.value = "";
    } catch (failure) {
      setError(failure instanceof Error ? failure.message : "The document could not be uploaded.");
    } finally {
      setUploading(false);
    }
  }

  function onDrop(event: DragEvent<HTMLLabelElement>) {
    event.preventDefault();
    setDragging(false);
    const file = event.dataTransfer.files?.[0];
    if (file && !busy) void upload(file);
  }

  async function remove(document: ProcessDocument) {
    setRemovingId(document.id);
    setError("");
    try {
      await deleteProcessDocument(document);
      onRemoved(document);
      setConfirmingId(null);
    } catch (failure) {
      setError(failure instanceof Error ? failure.message : "The document could not be removed.");
    } finally {
      setRemovingId(null);
    }
  }

  return (
    <div className="ape-docs">
      <label className="ape-field">
        <span className="admin-field-label">Label <em>optional, shown to students</em></span>
        <input
          value={label}
          maxLength={120}
          disabled={busy}
          placeholder="e.g. Enrollment form, Clearance template"
          onChange={(event) => setLabel(event.target.value)}
        />
      </label>

      <label
        className={`ape-dropzone${dragging ? " is-dragging" : ""}${busy ? " is-busy" : ""}`}
        onDragOver={(event) => { event.preventDefault(); if (!busy) setDragging(true); }}
        onDragLeave={() => setDragging(false)}
        onDrop={onDrop}
      >
        <input
          ref={inputRef}
          type="file"
          className="ape-file-input"
          accept={PROCESS_DOCUMENT_ACCEPT}
          disabled={busy}
          aria-label="Upload a sample or template document"
          onChange={(event) => {
            const file = event.target.files?.[0];
            if (file) void upload(file);
          }}
        />
        <span className="ape-dropzone-icon"><AdminIcon name="upload" size={24} /></span>
        <span className="ape-dropzone-copy">
          <strong>{uploading ? "Uploading…" : "Drop a file here or browse"}</strong>
          <small>Any form or template: PDF, Word, Excel, PowerPoint, PNG, JPG or WEBP · up to 10 MB</small>
        </span>
      </label>

      {error && <p role="alert" className="ape-doc-error">{error}</p>}

      {documents.length === 0 ? (
        <p className="ape-doc-none">No templates attached yet. Students will see this guide without downloads.</p>
      ) : (
        <ul className="ape-doc-list" aria-label="Attached documents">
          {documents.map((document) => (
            <li key={document.id} className="ape-doc-item">
              <span className="ape-doc-kind" aria-hidden="true">{processDocumentKind(document.mimeType)}</span>
              <span className="ape-doc-meta">
                <strong>{document.label}</strong>
                <small>{document.fileName} · {formatFileSize(document.sizeBytes)}</small>
              </span>
              <span className="ape-doc-actions">
                <a className="admin-button admin-button-outline" href={document.url} target="_blank" rel="noopener noreferrer">
                  <AdminIcon name="external" size={15} /> Open
                </a>
                {confirmingId === document.id ? (
                  <>
                    <button type="button" className="admin-button admin-button-outline ape-danger" disabled={removingId === document.id} onClick={() => void remove(document)}>
                      {removingId === document.id ? "Removing…" : "Confirm remove"}
                    </button>
                    <button type="button" className="admin-button admin-button-outline" disabled={removingId === document.id} onClick={() => setConfirmingId(null)}>Keep</button>
                  </>
                ) : (
                  <button type="button" className="admin-button admin-button-outline" disabled={busy} onClick={() => setConfirmingId(document.id)} aria-label={`Remove ${document.label}`}>
                    <AdminIcon name="trash" size={15} /> Remove
                  </button>
                )}
              </span>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
