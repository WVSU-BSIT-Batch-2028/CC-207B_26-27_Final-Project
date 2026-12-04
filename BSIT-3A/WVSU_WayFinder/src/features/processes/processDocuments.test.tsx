import { render, screen, within } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { describe, expect, it } from "vitest";
import type { ProcessGuide } from "../../lib/types";
import ProcessDetailPage from "./ProcessDetailPage";

const guide: ProcessGuide = {
  id: "proc-transcript",
  name: "Transcript request",
  summary: "Request an official transcript.",
  isDemo: false,
  requirements: [{ position: 1, kind: "document", text: "Student ID" }],
  steps: [{ position: 1, title: "Submit the request", action: "File the form at the Registrar." }],
  documents: [{
    id: "doc-1",
    label: "Transcript request form",
    fileName: "transcript-form.pdf",
    mimeType: "application/pdf",
    sizeBytes: 240 * 1024,
    storagePath: "proc-transcript/doc-1.pdf",
    url: "https://wayfinder.example.test/storage/v1/object/public/process-documents/proc-transcript/doc-1.pdf?download=transcript-form.pdf",
  }],
};

describe("student process guide templates", () => {
  it("offers each attached template as a named download", async () => {
    render(
      <MemoryRouter>
        <ProcessDetailPage id="proc-transcript" load={async () => ({ data: guide, mode: "live" })} />
      </MemoryRouter>,
    );
    const section = await screen.findByRole("article", { name: "Templates and sample documents" });
    expect(within(section).getByText("Transcript request form")).toBeVisible();
    expect(within(section).getByText(/transcript-form\.pdf · 240 KB/)).toBeVisible();
    expect(within(section).getByText("PDF")).toBeVisible();
    const download = within(section).getByRole("link", { name: "Download" });
    expect(download).toHaveAttribute("href", guide.documents![0].url);
    expect(download).toHaveAttribute("download", "transcript-form.pdf");
  });

  it("hides the templates section when a guide has none", async () => {
    render(
      <MemoryRouter>
        <ProcessDetailPage id="proc-transcript" load={async () => ({ data: { ...guide, documents: [] }, mode: "live" })} />
      </MemoryRouter>,
    );
    expect(await screen.findByRole("heading", { name: "Transcript request" })).toBeVisible();
    expect(screen.queryByRole("article", { name: "Templates and sample documents" })).toBeNull();
  });
});
