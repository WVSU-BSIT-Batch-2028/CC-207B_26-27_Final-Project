import { render, screen, waitFor, within } from "@testing-library/react";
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
  await userEvent.type(await screen.findByRole("textbox", { name: "Email address" }), user.email);
  await userEvent.type(screen.getByLabelText("Password"), "test-password");
  await userEvent.click(screen.getByRole("button", { name: "Sign in to Admin" }));
}

describe("administrator routes in the redesigned app", () => {
  it("requires active membership even after valid password authentication", async () => {
    const requests: string[] = [];
    await renderApp("/admin/faculty", vi.fn(async (input) => {
      const { pathname } = new URL(String(input));
      requests.push(pathname);
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(false);
      if (pathname === "/auth/v1/logout") return new Response(null, { status: 204 });
      throw new Error(`Unexpected request to ${pathname}`);
    }));
    await signIn();
    expect(await screen.findByRole("alert")).toHaveTextContent(/not registered as a WayFinder administrator/);
    expect(screen.queryByRole("heading", { name: "Faculty" })).toBeNull();
    expect(localStorage.getItem("wvsu-wayfinder-admin-session-v1")).toBeNull();
    expect(requests).toEqual(["/auth/v1/token", "/rest/v1/rpc/is_wayfinder_admin", "/auth/v1/logout"]);
  });

  it("publishes faculty to the canonical table and exits when access is revoked", async () => {
    let allowed = true;
    let reads = 0;
    let record: Record<string, unknown> | undefined;
    await renderApp("/admin/faculty", vi.fn(async (input, init) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname.startsWith("/rest/")) expect(new Headers(init?.headers).get("Authorization")).toBe(`Bearer ${accessToken}`);
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(allowed);
      if (pathname === "/rest/v1/places") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") {
        reads++;
        return json(record ? [record] : []);
      }
      if (pathname === "/rest/v1/faculty" && init?.method === "POST") {
        const body = JSON.parse(String(init.body));
        expect(body).toMatchObject({ full_name: "Test Faculty", position_title: "Instructor", source: "School directory", status: "verified" });
        expect(body).not.toHaveProperty("verified_by");
        expect(body).not.toHaveProperty("verified_at");
        record = { ...body, id: "faculty-1", verified_by: user.id, verified_at: new Date().toISOString() };
        return new Response(null, { status: 201 });
      }
      if (pathname === "/auth/v1/logout") return new Response(null, { status: 204 });
      throw new Error(`Unexpected request to ${pathname}`);
    }));
    await signIn();
    expect(await screen.findByRole("heading", { name: "Faculty" })).toBeInTheDocument();
    expect(screen.queryByRole("application", { name: "WayFinder app" })).toBeNull();
    await userEvent.click(screen.getByRole("button", { name: "Add faculty" }));
    const form = within(screen.getByRole("dialog"));
    await userEvent.type(form.getByRole("textbox", { name: /Full name/ }), "Test Faculty");
    await userEvent.type(form.getByRole("textbox", { name: /Position/ }), "Instructor");
    await userEvent.type(form.getByRole("textbox", { name: /Information source/ }), "School directory");
    await userEvent.click(form.getByRole("button", { name: "Published" }));
    await userEvent.click(form.getByRole("button", { name: /Add faculty|Save faculty/i }));
    expect(await screen.findByRole("cell", { name: /Test Faculty/ })).toBeInTheDocument();
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());

    const existingReads = reads;
    allowed = false;
    await userEvent.click(screen.getByRole("button", { name: "Refresh" }));
    expect(await screen.findByRole("heading", { name: "Administrator sign in" })).toBeInTheDocument();
    expect(reads).toBe(existingReads);
  });

  it("shows a published profile and opens its verified room in the redesigned map", async () => {
    const id = "00000000-0000-0000-0000-000000000123";
    await renderApp("/directory?tab=faculty&q=Sample", vi.fn(async (input) => {
      const { pathname } = new URL(String(input));
      expect(pathname).toBe("/rest/v1/wayfinder_faculty");
      return json([{ id, full_name: "Sample Instructor", position_title: "Instructor", college_name: "College of ICT",
        official_email: "faculty@example.test", office_hours: "Monday, 10 AM", office_id: "room-quezon-hall-f1-qh1",
        office_name: "QH 1", office_floor: 1, office_parent_id: "bldg-quezon-hall", office_parent_name: "Quezon Hall" }]);
    }));
    await userEvent.click(await screen.findByRole("link", { name: /Sample Instructor/ }));
    expect(await screen.findByRole("heading", { name: "Sample Instructor" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "faculty@example.test" })).toHaveAttribute("href", "mailto:faculty@example.test");
    expect(screen.getByText("Monday, 10 AM")).toBeInTheDocument();
    await userEvent.click(screen.getByRole("link", { name: "Show office on map" }));
    expect(screen.getByRole("button", { name: "QH 1, Floor 1" })).toBeInTheDocument();
  });
});
