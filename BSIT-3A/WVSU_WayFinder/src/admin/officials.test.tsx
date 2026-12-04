import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter, Route, Routes } from "react-router-dom";
import { afterEach, describe, expect, it, vi } from "vitest";

const user = { id: "00000000-0000-0000-0000-00000000000a", email: "operator@example.test" };
const expiresAt = () => Math.floor(Date.now() / 1000) + 3600;
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status });

afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
  vi.resetModules();
});

async function renderApp(path: string, fetchMock: typeof fetch) {
  vi.stubEnv("VITE_SUPABASE_URL", "https://wayfinder.example.test");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "public-test-key");
  let restored = false;
  vi.stubGlobal("fetch", (input: RequestInfo | URL, init?: RequestInit) => {
    if (String(input) === "/api/admin/session" && !restored) {
      restored = true;
      return Promise.resolve(json({ message: "Sign in" }, 401));
    }
    return fetchMock(input, init);
  });
  const [{ default: AdminLayout }, { default: PeoplePage }] = await Promise.all([
    import("./components/AdminLayout"),
    import("./pages/PeoplePage"),
  ]);
  render(
    <MemoryRouter initialEntries={[path]}>
      <Routes>
        <Route path="/admin" element={<AdminLayout />}>
          <Route index element={<div>Overview</div>} />
          <Route path="people" element={<PeoplePage />} />
        </Route>
      </Routes>
    </MemoryRouter>,
  );
}

async function signIn() {
  const email = await screen.findByRole("textbox", { name: "Email address" }, { timeout: 10_000 });
  await userEvent.type(email, user.email);
  await userEvent.type(screen.getByLabelText("Password"), "test-password");
  await userEvent.click(screen.getByRole("button", { name: "Sign in to Admin" }));
}

describe("WVSU Officials admin CRUD", () => {
  it("displays WVSU Officials tab and supports creating, editing, and deleting officials", async () => {
    const officials: Array<{
      id: string;
      name: string;
      cred: string | null;
      role: string;
      unit: string;
      phone: string | null;
      tel: string | null;
      source_url: string | null;
      source_checked: string | null;
    }> = [
      {
        id: "11111111-1111-1111-1111-111111111111",
        name: "Joselito F. Villaruz",
        cred: "MD, PhD, FPPS",
        role: "SUC President IV",
        unit: "Office of the President",
        phone: "(033) 320-0870",
        tel: "+63333200870",
        source_url: "https://wvsu.edu.ph/directory",
        source_checked: "2026-11-27",
      },
    ];

    await renderApp("/admin", vi.fn(async (input, init) => {
      const { pathname } = new URL(String(input), "http://localhost");
      if (pathname === "/api/admin/login") return json({ expires_at: expiresAt(), user });
      if (pathname === "/api/admin/session") return json({ user, expires_at: expiresAt() });
      if (pathname === "/api/admin/rest/wayfinder_admin_places") return json([]);
      if (pathname === "/api/admin/rest/wayfinder_admin_faculty") return json([]);
      if (pathname === "/api/admin/rest/rpc/wayfinder_admin_list_processes") return json([]);
      if (pathname === "/api/admin/rest/rpc/wayfinder_admin_list_people") {
        return json(officials);
      }
      if (pathname === "/api/admin/rest/rpc/save_wayfinder_person" && init?.method === "POST") {
        const body = JSON.parse(String(init.body)) as { p_id: string | null; p_values: Record<string, string | null> };
        if (body.p_id === null) {
          const id = "22222222-2222-2222-2222-222222222222";
          officials.push({
            id,
            name: body.p_values.name ?? "",
            cred: body.p_values.cred ?? null,
            role: body.p_values.role ?? "",
            unit: body.p_values.unit ?? "",
            phone: body.p_values.phone ?? null,
            tel: body.p_values.tel ?? null,
            source_url: body.p_values.source_url ?? null,
            source_checked: body.p_values.source_checked ?? null,
          });
          return json(id);
        }
        const index = officials.findIndex((item) => item.id === body.p_id);
        if (index >= 0) {
          officials[index] = {
            ...officials[index],
            name: body.p_values.name ?? officials[index].name,
            cred: body.p_values.cred ?? null,
            role: body.p_values.role ?? officials[index].role,
            unit: body.p_values.unit ?? officials[index].unit,
            phone: body.p_values.phone ?? null,
            tel: body.p_values.tel ?? null,
            source_url: body.p_values.source_url ?? null,
            source_checked: body.p_values.source_checked ?? null,
          };
          return json(body.p_id);
        }
        return json({ message: "Official record not found" }, 404);
      }
      if (pathname === "/api/admin/rest/rpc/delete_wayfinder_person" && init?.method === "POST") {
        const body = JSON.parse(String(init.body)) as { p_id: string };
        const index = officials.findIndex((item) => item.id === body.p_id);
        if (index >= 0) {
          officials.splice(index, 1);
          return json(body.p_id);
        }
        return json({ message: "Official record not found" }, 404);
      }
      throw new Error(`Unexpected request to ${pathname}`);
    }));

    await signIn();

    const menu = within(await screen.findByRole("navigation", { name: "Admin navigation" }));
    const officialsLink = menu.getByRole("link", { name: /^WVSU Officials/ });
    expect(officialsLink).toHaveAttribute("href", "/admin/people");
    await userEvent.click(officialsLink);

    expect(await screen.findByRole("heading", { name: "WVSU Officials" })).toBeInTheDocument();
    expect(await screen.findByText("Joselito F. Villaruz")).toBeInTheDocument();

    // Create a new official
    await userEvent.click(screen.getByRole("button", { name: /Add official/i }));
    const drawer = within(screen.getByRole("dialog", { name: "Add official" }));
    await userEvent.type(drawer.getByLabelText(/Full name/i), "Maria Elena S. Reyes");
    await userEvent.type(drawer.getByLabelText(/Credentials/i), "PhD");
    await userEvent.type(drawer.getByLabelText(/Position \/ designation/i), "University Registrar");
    await userEvent.type(drawer.getByLabelText(/Office \/ unit/i), "Office of the University Registrar");
    await userEvent.type(drawer.getByLabelText(/Displayed phone number/i), "(033) 320-0870 loc. 1201");
    await userEvent.type(drawer.getByLabelText(/Dialable number/i), "+63333200870");
    await userEvent.click(drawer.getByRole("button", { name: /Save official/i }));

    expect(await screen.findByText("Maria Elena S. Reyes")).toBeInTheDocument();
    expect(screen.getByText("University Registrar")).toBeInTheDocument();
    expect(screen.getByText("(033) 320-0870 loc. 1201")).toBeInTheDocument();

    // Edit the newly created official
    const newRow = screen.getByText("Maria Elena S. Reyes").closest("tr")!;
    await userEvent.click(within(newRow).getByRole("button", { name: /Edit/i }));
    const editDrawer = within(screen.getByRole("dialog", { name: "Edit official" }));
    const roleInput = editDrawer.getByLabelText(/Position \/ designation/i);
    await userEvent.clear(roleInput);
    await userEvent.type(roleInput, "Chief University Registrar");
    await userEvent.click(editDrawer.getByRole("button", { name: /Save official/i }));

    expect(await screen.findByText("Chief University Registrar")).toBeInTheDocument();

    // Delete the official
    await userEvent.click(screen.getByRole("button", { name: "Delete Maria Elena S. Reyes" }));
    const confirmDialog = within(screen.getByRole("dialog", { name: "Remove official?" }));
    await userEvent.click(confirmDialog.getByRole("button", { name: "Delete official" }));

    await waitFor(() => {
      expect(screen.queryByText("Maria Elena S. Reyes")).not.toBeInTheDocument();
    });
  });
});
