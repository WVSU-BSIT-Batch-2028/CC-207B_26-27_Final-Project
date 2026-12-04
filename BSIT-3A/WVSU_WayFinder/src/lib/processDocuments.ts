// Shared rules for process sample and template documents. The administrator uploads them and students
// download them. Keep these lists in step with the bucket and RPC limits in
// supabase/migrations/0024_process_documents.sql.

export const PROCESS_DOCUMENT_BUCKET = "process-documents";
export const PROCESS_DOCUMENT_MAX_BYTES = 10 * 1024 * 1024;

const TYPES: Record<string, { mime: string; kind: string }> = {
  pdf: { mime: "application/pdf", kind: "PDF" },
  doc: { mime: "application/msword", kind: "Word" },
  docx: { mime: "application/vnd.openxmlformats-officedocument.wordprocessingml.document", kind: "Word" },
  xls: { mime: "application/vnd.ms-excel", kind: "Excel" },
  xlsx: { mime: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", kind: "Excel" },
  ppt: { mime: "application/vnd.ms-powerpoint", kind: "PowerPoint" },
  pptx: { mime: "application/vnd.openxmlformats-officedocument.presentationml.presentation", kind: "PowerPoint" },
  png: { mime: "image/png", kind: "Image" },
  jpg: { mime: "image/jpeg", kind: "Image" },
  jpeg: { mime: "image/jpeg", kind: "Image" },
  webp: { mime: "image/webp", kind: "Image" },
};

/** Every MIME type the bucket accepts, de-duplicated. */
export const PROCESS_DOCUMENT_MIME_TYPES = [...new Set(Object.values(TYPES).map((t) => t.mime))];

/** Value for an <input type="file" accept>. Extensions are listed too, because some systems report blank MIME types. */
export const PROCESS_DOCUMENT_ACCEPT = Object.keys(TYPES).map((ext) => `.${ext}`).join(",");

export interface ResolvedProcessDocument {
  extension: string;
  mime: string;
  kind: string;
}

/**
 * Works out the extension and MIME type to store a file under. Browsers often report Word and Excel files
 * with a blank or generic type, so the extension decides when the reported type is missing or unknown.
 */
export function resolveProcessDocument(file: { name: string; type: string }): ResolvedProcessDocument | null {
  const extension = file.name.includes(".") ? file.name.split(".").pop()!.toLowerCase() : "";
  const byExtension = TYPES[extension];
  if (!byExtension) return null;
  const reported = file.type.toLowerCase();
  const mime = PROCESS_DOCUMENT_MIME_TYPES.includes(reported) ? reported : byExtension.mime;
  return { extension, mime, kind: byExtension.kind };
}

/** The public download URL for a stored document, named for the student's download. */
export function processDocumentUrl(supabaseUrl: string, storagePath: string, fileName: string): string {
  return `${supabaseUrl}/storage/v1/object/public/${PROCESS_DOCUMENT_BUCKET}/${storagePath}?download=${encodeURIComponent(fileName)}`;
}

/** The family of file a stored MIME type belongs to, for labels such as "PDF" or "Word". */
export function processDocumentKind(mime: string): string {
  return Object.values(TYPES).find((t) => t.mime === mime)?.kind ?? "File";
}

/** A short human size, such as "240 KB" or "1.4 MB". */
export function formatFileSize(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return "0 KB";
  if (bytes < 1024 * 1024) return `${Math.max(1, Math.round(bytes / 1024))} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(bytes < 10 * 1024 * 1024 ? 1 : 0)} MB`;
}
