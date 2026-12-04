import { useState } from "react";
import { useAdminData } from "../AdminData";
import type { ProcessDocument } from "../../lib/types";
import { PROCESS_DOCUMENT_ACCEPT, PROCESS_DOCUMENT_MAX_BYTES, formatFileSize, resolveProcessDocument } from "../../lib/processDocuments";
import AdminIcon from "./AdminIcon";

/**
 * Attaches a sample or template file to one document requirement. Pick a file already uploaded to this guide,
 * or upload a new one, which is attached to this requirement straight away. The guide must be saved first.
 */
export default function RequirementAttachment({
  processId,
  requirementText,
  documents,
  attachedId,
  disabled,
  onChange,
  onUploaded,
}: {
  processId: string | null;
  requirementText: string;
  documents: ProcessDocument[];
  attachedId?: string;
  disabled: boolean;
  onChange: (documentId: string | undefined) => void;
  onUploaded: (document: ProcessDocument) => void;
}) {
  const { uploadProcessDocument } = useAdminData();
  const [uploading, setUploading] = useState(false);
  const [error, setError] = useState("");
  const attached = documents.find((document) => document.id === attachedId);
  const busy = uploading || disabled;

  async function upload(file: File) {
    setError("");
    if (!processId) return;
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
      const document = await uploadProcessDocument(processId, file, requirementText.trim().slice(0, 120));
      onUploaded(document);
    } catch (failure) {
      setError(failure instanceof Error ? failure.message : "The file could not be uploaded.");
    } finally {
      setUploading(false);
    }
  }

  return (
    <div className="ape-attach">
      <label className="admin-field ape-attach-select">
        Attached file
        <select value={attached ? attached.id : ""} disabled={busy || documents.length === 0} onChange={(event) => onChange(event.target.value || undefined)}>
          <option value="">{documents.length ? "No file attached" : "No files uploaded to this guide yet"}</option>
          {documents.map((document) => (
            <option key={document.id} value={document.id}>{document.label} · {document.fileName}</option>
          ))}
        </select>
      </label>

      <div className="ape-attach-row">
        {processId ? (
          <label className={`admin-button admin-button-outline ape-attach-upload${busy ? " is-disabled" : ""}`}>
            <AdminIcon name="upload" size={15} /> {uploading ? "Uploading…" : "Upload a file for this requirement"}
            <input
              type="file"
              className="ape-file-input"
              accept={PROCESS_DOCUMENT_ACCEPT}
              disabled={busy}
              aria-label={`Upload a file for requirement: ${requirementText || "untitled"}`}
              onChange={(event) => {
                const file = event.target.files?.[0];
                event.target.value = "";
                if (file) void upload(file);
              }}
            />
          </label>
        ) : (
          <span className="ape-doc-none">Save the draft to upload a file for this requirement.</span>
        )}
        {attached && (
          <span className="ape-attach-current">
            <a className="link" href={attached.url} target="_blank" rel="noopener noreferrer">
              <AdminIcon name="external" size={14} /> Open {attached.fileName}
            </a>
            <small>{formatFileSize(attached.sizeBytes)}</small>
          </span>
        )}
      </div>
      {error && <p role="alert" className="ape-doc-error">{error}</p>}
    </div>
  );
}
