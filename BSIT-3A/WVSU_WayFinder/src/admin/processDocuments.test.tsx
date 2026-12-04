import { render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router-dom";
import { afterEach, describe, expect, it, vi } from "vitest";

const user = { id: "00000000-0000-0000-0000-00000000000a", email: "operator@example.test" };
const accessToken = "test-auth-token";
const expiresAt = () => Math.floor(Date.now() / 1000) + 3600;
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status });

afterEach(() => { vi.unstubAllEnvs(); vi.unstubAllGlobals(); vi.resetModules(); });

async function renderApp(path: string, fetchMock: typeof fetch) {
  vi.stubEnv("VITE_SUPABASE_URL", "https://wayfinder.example.test");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "public-test-key");
  vi.stubGlobal("fetch", fetchMock);
  const { default: App } = await import("../App");
  render(<MemoryRouter initialEntries={[path]}><App /></MemoryRouter>);
}

async function signIn() {
  const email = await screen.findByRole("textbox", { name: "Email address" }, { timeout: 10_000 });
  await userEvent.type(email, user.email);
  await userEvent.type(screen.getByLabelText("Password"), "test-password");
  await userEvent.click(screen.getByRole("button", { name: "Sign in to Admin" }));
}

const transcript = {
  id: "proc-transcript", name: "Transcript request", status: "verified", is_published: true,
  before_you_start: "", requirements: [], revision: 3,
  steps: [{ position: 1, title: "Submit the request", action: "File the form in person.", office_place_id: null }],
};

describe("process sample and template documents in the admin", () => {
  it("uploads a template to a saved guide, lists it, and records it with the guide's ID", async () => {
    const rpcBodies: Record<string, unknown>[] = [];
    const storagePaths: string[] = [];
    await renderApp("/admin/processes", vi.fn(async (input, init) => {
      const url = new URL(String(input));
      const { pathname } = url;
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(true);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_places") return json([]);
      if (pathname === "/rest/v1/rpc/wayfinder_admin_list_processes") return json([transcript]);
      if (pathname === "/rest/v1/process_documents") return json([]);
      if (pathname.startsWith("/storage/v1/object/process-documents/") && init?.method === "POST") {
        storagePaths.push(pathname.replace("/storage/v1/object/process-documents/", ""));
        expect(new Headers(init.headers).get("Content-Type")).toBe("application/pdf");
        return json({ Key: "process-documents/x" });
      }
      if (pathname === "/rest/v1/rpc/wayfinder_admin_add_process_document" && init?.method === "POST") {
        rpcBodies.push(JSON.parse(String(init.body)));
        return json("doc-1");
      }
      throw new Error(`Unexpected request to ${pathname}`);
    }));

    await signIn();
    await userEvent.click(await screen.findByText("Transcript request"));
    await userEvent.click(screen.getByRole("button", { name: "Edit process" }));

    await userEvent.type(await screen.findByPlaceholderText("e.g. Enrollment form, Clearance template"), "Enrollment form");
    await userEvent.upload(screen.getByLabelText("Upload a sample or template document"), new File(["%PDF-1.4"], "enrollment.pdf", { type: "application/pdf" }));

    const list = await screen.findByRole("list", { name: "Attached documents" });
    expect(within(list).getByText("Enrollment form")).toBeVisible();
    expect(within(list).getByText(/enrollment\.pdf · 1 KB/)).toBeVisible();
    expect(storagePaths).toHaveLength(1);
    expect(storagePaths[0]).toMatch(/^proc-transcript\/[0-9a-f-]{36}\.pdf$/);
    expect(rpcBodies).toEqual([expect.objectContaining({
      p_process_id: "proc-transcript",
      p_storage_path: storagePaths[0],
      p_file_name: "enrollment.pdf",
      p_mime_type: "application/pdf",
      p_label: "Enrollment form",
    })]);
  });

  it("explains that a new guide needs a saved draft before it can take templates", async () => {
    await renderApp("/admin/processes", vi.fn(async (input) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(true);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_places") return json([]);
      if (pathname === "/rest/v1/rpc/wayfinder_admin_list_processes") return json([]);
      if (pathname === "/rest/v1/process_documents") return json([]);
      throw new Error(`Unexpected request to ${pathname}`);
    }));
    await signIn();
    await userEvent.click(await screen.findByRole("button", { name: /Add process/ }));
    expect(await screen.findByText("Save the draft to attach templates")).toBeVisible();
    expect(screen.queryByLabelText("Upload a sample or template document")).toBeNull();
  });

  it("reports the missing migration instead of failing silently when the upload cannot be recorded", async () => {
    const storageDeletes: string[] = [];
    await renderApp("/admin/processes", vi.fn(async (input, init) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(true);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_places") return json([]);
      if (pathname === "/rest/v1/rpc/wayfinder_admin_list_processes") return json([transcript]);
      if (pathname === "/rest/v1/process_documents") return json([]);
      if (pathname.startsWith("/storage/v1/object/process-documents/")) {
        if (init?.method === "DELETE") { storageDeletes.push(pathname); return json({}); }
        return json({ Key: "ok" });
      }
      if (pathname === "/rest/v1/rpc/wayfinder_admin_add_process_document") {
        return json({ code: "PGRST202", message: "Could not find the function in the schema cache" }, 404);
      }
      throw new Error(`Unexpected request to ${pathname}`);
    }));
    await signIn();
    await userEvent.click(await screen.findByText("Transcript request"));
    await userEvent.click(screen.getByRole("button", { name: "Edit process" }));
    await userEvent.upload(await screen.findByLabelText("Upload a sample or template document"), new File(["x"], "form.docx", {
      type: "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    }));
    expect(await screen.findByRole("alert")).toHaveTextContent(/migration 0024_process_documents\.sql/);
    // The orphaned upload is removed again when its record cannot be saved.
    expect(storageDeletes).toHaveLength(1);
    expect(storageDeletes[0]).toMatch(/^\/storage\/v1\/object\/process-documents\/proc-transcript\/.+\.docx$/);
  });
});
