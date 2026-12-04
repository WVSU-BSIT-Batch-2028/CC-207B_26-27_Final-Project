import { describe, expect, it } from "vitest";
import {
  PROCESS_DOCUMENT_ACCEPT,
  PROCESS_DOCUMENT_MAX_BYTES,
  PROCESS_DOCUMENT_MIME_TYPES,
  formatFileSize,
  processDocumentKind,
  processDocumentUrl,
  resolveProcessDocument,
} from "./processDocuments";

describe("process document rules", () => {
  it("accepts common templates by extension, even when the browser reports no type", () => {
    expect(resolveProcessDocument({ name: "Clearance.DOCX", type: "" })).toEqual({
      extension: "docx",
      mime: "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
      kind: "Word",
    });
    expect(resolveProcessDocument({ name: "budget.xlsx", type: "application/octet-stream" })?.mime)
      .toBe("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet");
    expect(resolveProcessDocument({ name: "form.pdf", type: "application/pdf" })?.kind).toBe("PDF");
    expect(resolveProcessDocument({ name: "scan.jpeg", type: "" })?.mime).toBe("image/jpeg");
  });

  it("rejects files it cannot store as documents", () => {
    expect(resolveProcessDocument({ name: "page.html", type: "text/html" })).toBeNull();
    expect(resolveProcessDocument({ name: "noextension", type: "application/pdf" })).toBeNull();
  });

  it("keeps the file picker and the bucket list in step with each other", () => {
    expect(PROCESS_DOCUMENT_ACCEPT.split(",")).toContain(".pptx");
    expect(PROCESS_DOCUMENT_MIME_TYPES).toContain("application/vnd.ms-powerpoint");
    expect(PROCESS_DOCUMENT_MIME_TYPES).not.toContain("text/html");
    expect(PROCESS_DOCUMENT_MAX_BYTES).toBe(10 * 1024 * 1024);
  });

  it("builds a public download URL named for the file", () => {
    expect(processDocumentUrl("https://x.example", "proc-a/1.pdf", "Enrollment form (2026).pdf"))
      .toBe("https://x.example/storage/v1/object/public/process-documents/proc-a/1.pdf?download=Enrollment%20form%20(2026).pdf");
  });

  it("labels kinds and sizes for people", () => {
    expect(processDocumentKind("application/vnd.ms-powerpoint")).toBe("PowerPoint");
    expect(processDocumentKind("application/x-unknown")).toBe("File");
    expect(formatFileSize(0)).toBe("0 KB");
    expect(formatFileSize(240 * 1024)).toBe("240 KB");
    expect(formatFileSize(1.4 * 1024 * 1024)).toBe("1.4 MB");
    expect(formatFileSize(10 * 1024 * 1024)).toBe("10 MB");
  });
});
