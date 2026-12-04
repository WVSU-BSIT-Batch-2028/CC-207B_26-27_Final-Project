import { render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router-dom";
import { afterEach, describe, expect, it, vi } from "vitest";

const operator = { id: "00000000-0000-0000-0000-00000000000a", email: "operator@example.test" };
const expiresAt = () => Math.floor(Date.now() / 1000) + 3600;
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status });

afterEach(() => { vi.unstubAllEnvs(); vi.unstubAllGlobals(); vi.resetModules(); });

async function renderApp(path: string, fetchMock: typeof fetch) {
  vi.stubEnv("VITE_SUPABASE_URL", "https://wayfinder.example.test");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "public-test-key");
  let restored=false;
  vi.stubGlobal("fetch", (input:RequestInfo|URL,init?:RequestInit)=>{if(String(input)==="/api/admin/session"&&!restored){restored=true;return Promise.resolve(json({message:"Sign in"},401));}return fetchMock(input,init);});
  const { default: App } = await import("../App");
  render(<MemoryRouter initialEntries={[path]}><App /></MemoryRouter>);
}

async function signIn() {
  const email = await screen.findByRole("textbox", { name: "Email address" }, { timeout: 10_000 });
  await userEvent.type(email, operator.email);
  await userEvent.type(screen.getByLabelText("Password"), "test-password");
  await userEvent.click(screen.getByRole("button", { name: "Sign in to Admin" }));
}

const accounts = [
  { id: "00000000-0000-0000-0000-00000000000a", email: "operator@example.test", created_at: "2026-01-01T00:00:00Z",
    last_sign_in_at: "2026-12-01T08:00:00Z", email_confirmed_at: "2026-01-01T00:00:00Z", provider: "email", is_admin: true, is_active: true },
  { id: "00000000-0000-0000-0000-00000000000b", email: "student@wvsu.test", created_at: "2026-02-01T00:00:00Z",
    last_sign_in_at: null, email_confirmed_at: null, provider: "google", is_admin: false, is_active: false },
];

function baseMock(
  usersResponse: () => Response,
  rpcCalls: unknown[],
  deleteResponse?: (body: unknown) => Response,
) {
  return vi.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
    const { pathname } = new URL(String(input), "http://localhost");
    if (pathname === "/api/admin/login") return json({ expires_at: expiresAt(), user: operator });
    if (pathname === "/api/admin/session") return json({user:operator,expires_at:expiresAt()});
    if (pathname === "/api/admin/rest/wayfinder_admin_places") return json([]);
    if (pathname === "/api/admin/rest/wayfinder_admin_faculty") return json([]);
    if (pathname === "/api/admin/rest/rpc/wayfinder_admin_list_users" && init?.method === "POST") {
      rpcCalls.push(JSON.parse(String(init.body)));
      return usersResponse();
    }
    if (pathname === "/api/admin/rest/rpc/wayfinder_admin_delete_user" && init?.method === "POST") {
      const payload = JSON.parse(String(init.body));
      rpcCalls.push({ delete: payload });
      return deleteResponse ? deleteResponse(payload) : json(payload.p_user_id);
    }
    if (pathname === "/api/admin/rest/rpc/wayfinder_admin_set_user_role" && init?.method === "POST") {
      const payload = JSON.parse(String(init.body));
      rpcCalls.push({ role: payload });
      return json(payload.p_is_admin);
    }
    if (pathname === "/api/admin/rest/rpc/wayfinder_admin_set_role") { const body=JSON.parse(String(init?.body));rpcCalls.push({role:body});return json(body.p_user_id); }
    if (pathname === "/api/admin/logout") return new Response(null, { status: 204 });
    throw new Error(`Unexpected request to ${pathname}`);
  });
}

describe("administrator user directory page", () => {
  it("lists every account with its role, hides delete for the active session, and asks the guarded function for pages by ID", async () => {
    const rpcCalls: unknown[] = [];
    await renderApp("/admin/users", baseMock(() => json(accounts), rpcCalls));
    await signIn();

    expect(await screen.findByRole("heading", { name: "Users" })).toBeInTheDocument();
    const table = await screen.findByRole("table");
    const rows = within(table).getAllByRole("row").slice(1);
    expect(rows).toHaveLength(2);
    expect(within(rows[0]).getByText("operator@example.test")).toBeInTheDocument();
    expect(within(rows[0]).getByText("Administrator")).toBeInTheDocument();
    expect(within(rows[0]).getByText("Current session")).toBeInTheDocument();
    expect(within(rows[0]).queryByRole("button", { name: /Delete/i })).toBeNull();
    expect(within(rows[1]).getByText("student@wvsu.test")).toBeInTheDocument();
    expect(within(rows[1]).getByText("Account")).toBeInTheDocument();
    expect(within(rows[1]).getByText("Never")).toBeInTheDocument();
    expect(within(rows[1]).getByRole("button", { name: "Delete student@wvsu.test" })).toBeInTheDocument();
    expect(screen.queryByText(/password/i, { selector: "td" })).toBeNull();
    expect(rpcCalls).toEqual([{ p_search: null, p_limit: 500, p_after_id: null }]);
  });

  it("confirms before deleting an account and removes it from the list", async () => {
    const rpcCalls: unknown[] = [];
    await renderApp("/admin/users", baseMock(() => json(accounts), rpcCalls));
    await signIn();

    await screen.findByRole("table");
    await userEvent.click(screen.getByRole("button", { name: "Delete student@wvsu.test" }));

    const dialog = await screen.findByRole("dialog", { name: "Delete account?" });
    expect(within(dialog).getByText(/Are you sure you want to delete/i)).toBeInTheDocument();
    expect(within(dialog).getByText("student@wvsu.test")).toBeInTheDocument();

    // Cancelling closes the modal without invoking the delete RPC.
    await userEvent.click(within(dialog).getByRole("button", { name: "Cancel" }));
    expect(screen.queryByRole("dialog")).toBeNull();
    expect(screen.getByText("student@wvsu.test")).toBeInTheDocument();

    // Confirming calls the delete RPC and updates the table and counts.
    await userEvent.click(screen.getByRole("button", { name: "Delete student@wvsu.test" }));
    const confirmDialog = await screen.findByRole("dialog", { name: "Delete account?" });
    await userEvent.click(within(confirmDialog).getByRole("button", { name: "Delete account" }));

    expect(await screen.findByText((_, node) => node?.textContent === "1 of 1 accounts")).toBeInTheDocument();
    expect(await screen.findByRole("status")).toHaveTextContent("Deleted account student@wvsu.test.");
    expect(screen.queryByRole("dialog")).toBeNull();
    expect(screen.queryByText("student@wvsu.test")).toBeNull();
    expect(rpcCalls).toContainEqual({ delete: { p_user_id: "00000000-0000-0000-0000-00000000000b" } });
  });

  it("explains when migration 0018 is missing during delete and keeps the user row", async () => {
    await renderApp(
      "/admin/users",
      baseMock(
        () => json(accounts),
        [],
        () => json({ code: "PGRST202", message: "Could not find the function public.wayfinder_admin_delete_user in the schema cache" }, 404),
      ),
    );
    await signIn();

    await screen.findByRole("table");
    await userEvent.click(screen.getByRole("button", { name: "Delete student@wvsu.test" }));
    const dialog = await screen.findByRole("dialog", { name: "Delete account?" });
    await userEvent.click(within(dialog).getByRole("button", { name: "Delete account" }));

    expect(await within(dialog).findByRole("alert")).toHaveTextContent(/migration 0018 applied/);
    expect(within(screen.getByRole("table")).getByText("student@wvsu.test")).toBeInTheDocument();
  });

  it("handles nullable auth emails cleanly while searching", async () => {
    const withNull = [
      ...accounts,
      { id: "00000000-0000-0000-0000-00000000000c", email: null, created_at: "2026-03-01T00:00:00Z",
        last_sign_in_at: null, email_confirmed_at: null, provider: "phone", is_admin: false, is_active: false },
    ];
    await renderApp("/admin/users", baseMock(() => json(withNull), []));
    await signIn();

    await screen.findByRole("table");
    await userEvent.type(screen.getByLabelText("Search users"), "student");
    expect(within(screen.getByRole("table")).getByText("student@wvsu.test")).toBeInTheDocument();
  });

  it("grants and revokes administrator membership with confirmation and filters by role", async () => {
    const rpcCalls: unknown[] = [];
    await renderApp("/admin/users", baseMock(() => json(accounts), rpcCalls));
    await signIn();

    await screen.findByRole("table");
    await userEvent.click(screen.getByRole("button", { name: "Make student@wvsu.test admin" }));
    const grantDialog = await screen.findByRole("dialog", { name: "Grant administrator access?" });
    await userEvent.click(within(grantDialog).getByRole("button", { name: "Make admin" }));

    expect(await screen.findByRole("status")).toHaveTextContent("Granted administrator access to student@wvsu.test.");
    expect(rpcCalls).toContainEqual({ role: { p_user_id: "00000000-0000-0000-0000-00000000000b", p_is_admin: true } });
    expect(screen.getByRole("button", { name: "Revoke admin for student@wvsu.test" })).toBeInTheDocument();

    await userEvent.selectOptions(screen.getByLabelText("Role"), "admin");
    expect(within(screen.getByRole("table")).getAllByRole("row").slice(1)).toHaveLength(2);
  });

  it("explains when the database function has not been installed yet", async () => {
    await renderApp("/admin/users", baseMock(
      () => json({ code: "PGRST202", message: "Could not find the function public.wayfinder_admin_list_users in the schema cache" }, 404),
      [],
    ));
    await signIn();

    expect(await screen.findByRole("alert")).toHaveTextContent(/migration 0015 applied/);
    expect(screen.queryByRole("table")).toBeNull();
  });
});

it("filters role and confirmation and confirms promotion",async()=>{
 const calls:unknown[]=[];await renderApp("/admin/users",baseMock(()=>json(accounts),calls));await signIn();
 await screen.findByText("student@wvsu.test");await userEvent.selectOptions(screen.getByLabelText("Role"),"admin");expect(screen.queryByText("student@wvsu.test")).toBeNull();
 await userEvent.selectOptions(screen.getByLabelText("Role"),"all");await userEvent.selectOptions(screen.getByLabelText("Email confirmation"),"unconfirmed");expect(within(screen.getByRole("table")).queryByText(operator.email)).toBeNull();
 await userEvent.click(screen.getByRole("button",{name:"Make admin"}));const dialog=screen.getByRole("dialog",{name:"Grant administrator access?"});expect(calls.some((c:any)=>c.role)).toBe(false);await userEvent.click(within(dialog).getByRole("button",{name:"Confirm role change"}));expect(calls).toContainEqual({role:{p_user_id:accounts[1].id,p_active:true}});
});
