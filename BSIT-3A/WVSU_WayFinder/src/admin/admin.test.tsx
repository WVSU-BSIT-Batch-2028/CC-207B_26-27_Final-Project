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
  // The first admin render loads a lazy route and its dependencies.
  const email = await screen.findByRole("textbox", { name: "Email address" }, { timeout: 10_000 });
  await userEvent.type(email, user.email);
  await userEvent.type(screen.getByLabelText("Password"), "test-password");
  await userEvent.click(screen.getByRole("button", { name: "Sign in to Admin" }));
}

describe("administrator routes in the redesigned app", () => {
  it("opens Processes from the admin menu and shows stored drafts and published guides", async () => {
    let installed = false;
    await renderApp("/admin", vi.fn(async (input, init) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      expect(new Headers(init?.headers).get("Authorization")).toBe(`Bearer ${accessToken}`);
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(true);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_places") return json([{ id: "reg-office", name: "Registrar's Office", kind: "office", status: "verified" }]);
      if (pathname === "/rest/v1/rpc/wayfinder_admin_list_processes") {
        expect(init?.method).toBe("POST");
        expect(JSON.parse(String(init?.body))).toEqual({ p_limit: 500, p_after_id: null });
        if (!installed) return json({ code: "PGRST202", message: "Could not find the function in the schema cache" }, 404);
        return json([
          { id: "proc-draft", name: "Enrollment draft", status: "unverified", is_published: true, requirements: [], steps: [] },
          { id: "proc-transcript", name: "Transcript request", status: "verified", is_published: true,
            before_you_start: "Check your student number.", requirements: [{ position: 1, kind: "document", text: "Student ID" }],
            steps: [{ position: 1, title: "Submit the request", action: "File the form in person.", office_place_id: "reg-office" }],
          },
        ]);
      }
      throw new Error(`Unexpected request to ${pathname}`);
    }));

    await signIn();
    const menu = within(await screen.findByRole("navigation", { name: "Admin navigation" }));
    const processes = menu.getByRole("link", { name: /^Processes/ });
    expect(processes).toHaveAttribute("href", "/admin/processes");
    await userEvent.click(processes);
    expect(processes).toHaveAttribute("aria-current", "page");
    expect(await screen.findByRole("heading", { name: /^Processes/ })).toBeInTheDocument();
    expect(await screen.findByRole("alert")).toHaveTextContent(/migration 0020/);

    installed = true;
    await userEvent.click(screen.getByRole("button", { name: "Refresh" }));
    expect(await screen.findByText("Enrollment draft")).toBeVisible();
    expect(screen.getByText("Hidden from students", { selector: "small" })).toBeVisible();
    expect(screen.getByText("Visible to students", { selector: "small" })).toBeVisible();
    await userEvent.click(screen.getByText("Transcript request"));
    expect(screen.getByText("Check your student number.")).toBeVisible();
    expect(screen.getByText("Student ID")).toBeVisible();
    // The route timeline and the step instructions both name the step and its office.
    expect(screen.getAllByText("Submit the request")[0]).toBeVisible();
    // One meter in the list row and one in the expanded route; the transcript guide has 1 of 1 steps mapped.
    expect(screen.getAllByRole("progressbar", { name: "Steps mapped to offices" }).map((bar) => bar.getAttribute("aria-valuenow"))).toContain("1");
    expect(screen.getAllByText("Registrar's Office")[0]).toBeVisible();

    await userEvent.type(screen.getByRole("searchbox", { name: "Search processes" }), "draft");
    expect(screen.queryByText("Transcript request")).toBeNull();
    expect(screen.getByText("Enrollment draft")).toBeVisible();
  });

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
    const facultyId = "00000000-0000-0000-0000-000000000123";
    const college = { id: "test-college", kind: "college", name: "Test College", status: "verified" };
    const office = { id: "test-office", kind: "office", name: "Test Office", status: "verified" };
    await renderApp("/admin/faculty", vi.fn(async (input, init) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname.startsWith("/rest/")) expect(new Headers(init?.headers).get("Authorization")).toBe(`Bearer ${accessToken}`);
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(allowed);
      if (pathname === "/rest/v1/wayfinder_admin_places") return json([college, office]);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") {
        reads++;
        return json(record ? [record] : []);
      }
      if (pathname === "/rest/v1/rpc/save_wayfinder_faculty" && init?.method === "POST") {
        const body = JSON.parse(String(init.body));
        expect(body).toEqual({ p_id: record ? facultyId : null, p_full_name: "Test Faculty", p_position_title: "Instructor",
          p_college_id: college.id, p_office_id: office.id, p_official_email: null, p_office_hours: null,
          p_source: "School directory", p_status: record ? "demo" : "verified" });
        record = { id: facultyId, full_name: body.p_full_name, position_title: body.p_position_title,
          college_id: college.id, college_name: college.name, office_id: office.id, office_name: office.name,
          source: body.p_source, status: body.p_status, verified_by: body.p_status === "verified" ? user.id : null,
          verified_at: body.p_status === "verified" ? new Date().toISOString() : null };
        return json(record.id);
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
    await userEvent.selectOptions(form.getByRole("combobox", { name: /College \/ unit/ }), college.id);
    await userEvent.selectOptions(form.getByRole("combobox", { name: /Office location/ }), office.id);
    await userEvent.type(form.getByRole("textbox", { name: /Information source/ }), "School directory");
    await userEvent.click(form.getByRole("button", { name: "Published" }));
    await userEvent.click(form.getByRole("button", { name: /Add faculty|Save faculty/i }));
    expect(await screen.findByRole("cell", { name: /Test Faculty/ })).toBeInTheDocument();
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());

    await userEvent.click(screen.getByRole("button", { name: "Edit" }));
    const edit = within(screen.getByRole("dialog"));
    await userEvent.click(edit.getByRole("button", { name: "Sample" }));
    await userEvent.click(edit.getByRole("button", { name: "Save faculty" }));
    expect(await screen.findByRole("cell", { name: "Sample" })).toBeInTheDocument();
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());

    const existingReads = reads;
    allowed = false;
    await userEvent.click(screen.getByRole("button", { name: "Refresh" }));
    expect(await screen.findByRole("heading", { name: "Administrator sign in" })).toBeInTheDocument();
    expect(reads).toBe(existingReads);
  });

  it("confirms before deleting a faculty record and handles missing migration 0019", async () => {
    const facultyId = "00000000-0000-0000-0000-000000000456";
    let record: Record<string, unknown> | undefined = {
      id: facultyId,
      full_name: "Dr. Maria Santos",
      position_title: "Professor",
      status: "verified",
      source: "Official directory",
      verified_by: user.id,
      verified_at: "2026-12-01T00:00:00Z",
    };
    let failDelete = true;
    const deletePayloads: unknown[] = [];

    await renderApp("/admin/faculty", vi.fn(async (input, init) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(true);
      if (pathname === "/rest/v1/wayfinder_admin_places") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") return json(record ? [record] : []);
      if (pathname === "/rest/v1/rpc/delete_wayfinder_faculty" && init?.method === "POST") {
        const body = JSON.parse(String(init.body));
        deletePayloads.push(body);
        if (failDelete) {
          return json({ code: "PGRST202", message: "Could not find the function public.delete_wayfinder_faculty in the schema cache" }, 404);
        }
        record = undefined;
        return json(body.p_id);
      }
      if (pathname === "/auth/v1/logout") return new Response(null, { status: 204 });
      throw new Error(`Unexpected request to ${pathname}`);
    }));
    await signIn();

    expect(await screen.findByRole("cell", { name: /Dr\. Maria Santos/ })).toBeInTheDocument();

    // Opening and cancelling leaves the record intact.
    await userEvent.click(screen.getByRole("button", { name: "Delete Dr. Maria Santos" }));
    const cancelDialog = await screen.findByRole("dialog", { name: "Delete faculty record?" });
    expect(within(cancelDialog).getByText(/Are you sure you want to delete/i)).toBeInTheDocument();
    await userEvent.click(within(cancelDialog).getByRole("button", { name: "Cancel" }));
    expect(screen.queryByRole("dialog")).toBeNull();

    // Confirming shows migration 0019 message on PGRST202, then succeeds once available.
    await userEvent.click(screen.getByRole("button", { name: "Delete Dr. Maria Santos" }));
    const dialog = await screen.findByRole("dialog", { name: "Delete faculty record?" });
    await userEvent.click(within(dialog).getByRole("button", { name: "Delete faculty" }));
    expect(await within(dialog).findByRole("alert")).toHaveTextContent(/migration 0019 applied/);
    expect(within(screen.getByRole("table")).getByText("Dr. Maria Santos")).toBeInTheDocument();

    failDelete = false;
    await userEvent.click(within(dialog).getByRole("button", { name: "Delete faculty" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    expect(await screen.findByRole("status")).toHaveTextContent("Removed Dr. Maria Santos from the faculty directory.");
    expect(await screen.findByText("No faculty records yet")).toBeInTheDocument();
    expect(deletePayloads).toEqual([{ p_id: facultyId }, { p_id: facultyId }]);
  });

  it("creates and edits places through guarded endpoints and sends an exact edit token", async () => {
    const initialTimestamp = "2026-11-30T10:20:30.123456+00:00";
    const updatedTimestamp = "2026-11-30T10:20:32.421785+00:00";
    let saved: Record<string, unknown> | undefined;
    const requests = vi.fn<typeof fetch>(async (input, init) => {
      const { pathname, searchParams } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      expect(new Headers(init?.headers).get("Authorization")).toBe(`Bearer ${accessToken}`);
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(true);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_places") {
        expect(searchParams.get("select")).toContain("updated_at");
        expect(searchParams.get("select")).not.toContain("*");
        expect(searchParams.get("order")).toBe("name.asc,id.asc");
        expect(searchParams.get("limit")).toBe("500");
        expect(searchParams.get("offset")).toBe("0");
        return json(saved ? [saved] : []);
      }
      if (pathname === "/rest/v1/rpc/save_wayfinder_place") {
        expect(init?.method).toBe("POST");
        const body = JSON.parse(String(init?.body));
        expect(body.p_id).toMatch(/^wf-building-/);
        if (!saved) {
          expect(body).toEqual({ p_id: body.p_id, p_expected_updated_at: null, p_values: {
            kind: "building", name: "Synthetic Hall", short_name: "SH", status: "verified", source: "Campus inventory",
          } });
          saved = { id: body.p_id, ...body.p_values, updated_at: initialTimestamp };
        } else {
          expect(body).toEqual({ p_id: saved.id, p_expected_updated_at: initialTimestamp, p_values: {
            kind: "building", name: "Synthetic Hall", short_name: null, status: "archived",
          } });
          saved = { ...saved, ...body.p_values, updated_at: updatedTimestamp };
        }
        return json(body.p_id);
      }
      throw new Error(`Unexpected request to ${pathname}`);
    });
    await renderApp("/admin/directory", requests);
    await signIn();
    await userEvent.click(await screen.findByRole("button", { name: "Add location" }));
    const create = within(screen.getByRole("dialog"));
    await userEvent.type(create.getByRole("textbox", { name: /^Name/ }), "Synthetic Hall");
    await userEvent.type(create.getByRole("textbox", { name: /Short name/ }), "SH");
    await userEvent.type(create.getByRole("textbox", { name: /Source \/ reference/ }), "Campus inventory");
    await userEvent.click(create.getByRole("button", { name: "Published" }));
    await userEvent.click(create.getByRole("button", { name: "Save" }));
    expect(await screen.findByRole("cell", { name: /Synthetic Hall/ })).toBeInTheDocument();
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    await userEvent.click(screen.getByRole("button", { name: "Edit" }));
    const edit = within(screen.getByRole("dialog"));
    await userEvent.clear(edit.getByRole("textbox", { name: /Short name/ }));
    await userEvent.click(edit.getByRole("button", { name: "Archived" }));
    await userEvent.click(edit.getByRole("button", { name: "Save" }));
    expect(await screen.findByRole("cell", { name: "Archived" })).toBeInTheDocument();
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    expect(requests.mock.calls.some(([input]) => new URL(String(input)).pathname === "/rest/v1/places")).toBe(false);
  });

  it("explains a missing guarded place view and an unavailable save without bypassing either", async () => {
    let failure = { code: "PGRST202", message: "RPC missing", status: 404 };
    const requests = vi.fn<typeof fetch>(async (input) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(true);
      if (pathname === "/rest/v1/wayfinder_admin_places") return json({ code: "PGRST205", message: "View missing" }, 404);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") return json([]);
      if (pathname === "/rest/v1/rpc/save_wayfinder_place") return json(failure, failure.status);
      throw new Error(`Unexpected request to ${pathname}`);
    });
    await renderApp("/admin/directory", requests);
    await signIn();
    expect(await screen.findByRole("alert")).toHaveTextContent(/install the Stage C.1 place interface/);
    await userEvent.click(screen.getByRole("button", { name: "Add location" }));
    const form = within(screen.getByRole("dialog"));
    await userEvent.type(form.getByRole("textbox", { name: /^Name/ }), "Unsaved location");
    await userEvent.click(form.getByRole("button", { name: "Save" }));
    expect(await form.findByRole("alert")).toHaveTextContent(/refresh the API schema cache/);
    failure = { code: "PT409", message: "This place changed. Refresh the directory and reopen the editor.", status: 409 };
    await userEvent.click(form.getByRole("button", { name: "Save" }));
    expect(await form.findByRole("alert")).toHaveTextContent(/reopen the editor/);
    expect(form.getByRole("textbox", { name: /^Name/ })).toHaveValue("Unsaved location");
    const saves = requests.mock.calls.filter(([input]) => new URL(String(input)).pathname === "/rest/v1/rpc/save_wayfinder_place");
    expect(saves).toHaveLength(2);
    expect(saves[0][1]?.body).toEqual(saves[1][1]?.body);
    expect(requests.mock.calls.some(([input]) => new URL(String(input)).pathname === "/rest/v1/places")).toBe(false);
  });

  it("shows a published profile and opens its verified room in the redesigned map", async () => {
    const id = "00000000-0000-0000-0000-000000000123";
    await renderApp("/directory?tab=faculty&q=Sample", vi.fn(async (input) => {
      const { pathname, searchParams } = new URL(String(input));
      expect(searchParams.get("status")).toBe("eq.verified");
      if (pathname === "/rest/v1/places") {
        return json(searchParams.get("id")?.includes("bldg-quezon-hall")
          ? [{ id: "bldg-quezon-hall", kind: "building", name: "Quezon Hall", status: "verified" }]
          : [{ id: "room-quezon-hall-f1-qh1", kind: "room", name: "QH 1", floor: 1, parent_id: "bldg-quezon-hall", status: "verified" }]);
      }
      expect(pathname).toBe("/rest/v1/faculty_directory");
      return json([{ id, full_name: "Sample Instructor", position_title: "Instructor", college_id: null,
        official_email: "faculty@example.test", office_hours: "Monday, 10 AM", office_id: "room-quezon-hall-f1-qh1" }]);
    }));
    await userEvent.click(await screen.findByRole("link", { name: /Sample Instructor/ }));
    expect(await screen.findByRole("heading", { name: "Sample Instructor" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "faculty@example.test" })).toHaveAttribute("href", "mailto:faculty@example.test");
    expect(screen.getByText("Monday, 10 AM")).toBeInTheDocument();
    await userEvent.click(screen.getByRole("link", { name: "Show office on map" }));
    expect(screen.getByRole("button", { name: "QH 1, Floor 1" })).toBeInTheDocument();
  });

  it("edits a building card photo and coordinates from the Campus map tab", async () => {
    const updatedAt1 = "2026-12-01T10:00:00Z";
    const updatedAt2 = "2026-12-01T10:05:00Z";
    let building: Record<string, unknown> = {
      id: "wf-building-quezon",
      kind: "building",
      name: "Quezon Hall",
      status: "verified",
      source: "Campus inventory",
      lng: null,
      lat: null,
      photo_url: null,
      updated_at: updatedAt1,
      verified_at: updatedAt1,
    };

    await renderApp("/admin/campus-map", vi.fn(async (input, init) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(true);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_places") return json([building]);
      if (pathname === "/rest/v1/rpc/save_wayfinder_place" && init?.method === "POST") {
        const body = JSON.parse(String(init.body));
        expect(body).toEqual({
          p_id: "wf-building-quezon",
          p_expected_updated_at: updatedAt1,
          p_values: {
            kind: "building",
            name: "Quezon Hall",
            photo_url: "https://cdn.example.test/quezon.jpg",
            lng: 122.5621,
            lat: 10.7135,
            status: "verified",
          },
        });
        building = {
          ...building,
          photo_url: body.p_values.photo_url,
          lng: body.p_values.lng,
          lat: body.p_values.lat,
          updated_at: updatedAt2,
        };
        return json(body.p_id);
      }
      throw new Error(`Unexpected request to ${pathname}`);
    }));
    await signIn();

    expect(await screen.findByText(/Coordinates not added · No card photo/)).toBeInTheDocument();
    await userEvent.click(screen.getByRole("button", { name: "Edit photo and coordinates for Quezon Hall" }));

    const drawer = within(await screen.findByRole("dialog"));
    await userEvent.type(drawer.getByLabelText(/Card photo URL/), "https://cdn.example.test/quezon.jpg");
    await userEvent.type(drawer.getByLabelText("Longitude"), "122.5621");
    await userEvent.type(drawer.getByLabelText("Latitude"), "10.7135");
    await userEvent.click(drawer.getByRole("button", { name: "Save" }));

    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    expect(await screen.findByText(/10\.7135, 122\.5621 · Card photo set/)).toBeInTheDocument();
  });

  it("shows live Supabase building card photos on the student map card", async () => {
    await renderApp("/map/place/nursing", vi.fn(async (input) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/rest/v1/places") {
        return json([{ id: "bldg-college-of-nursing", photo_url: "https://cdn.example.test/nursing-live.jpg" }]);
      }
      throw new Error(`Unexpected request to ${pathname}`);
    }));

    const img = await screen.findByRole("img", { name: "College of Nursing" });
    await waitFor(() => expect(img).toHaveAttribute("src", "https://cdn.example.test/nursing-live.jpg"));
  });

  it("rejects non-https photo URLs, unpaired/out-of-range coordinates, and exposes sign out on Settings", async () => {
    const saves: unknown[] = [];
    await renderApp("/admin/buildings", vi.fn(async (input, init) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(true);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_places") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_processes") return json([]);
      if (pathname === "/rest/v1/rpc/save_wayfinder_place") {
        saves.push(init?.body);
        return json("wf-building-invalid");
      }
      if (pathname === "/auth/v1/logout") return new Response(null, { status: 204 });
      throw new Error(`Unexpected request to ${pathname}`);
    }));
    await signIn();

    await userEvent.click(await screen.findByRole("button", { name: "Add building" }));
    const drawer = within(await screen.findByRole("dialog"));
    await userEvent.type(drawer.getByRole("textbox", { name: /^Name/ }), "Invalid Hall");
    await userEvent.type(drawer.getByLabelText(/Card photo URL/), "javascript:alert(1)");
    await userEvent.click(drawer.getByRole("button", { name: "Save" }));
    expect(await drawer.findByRole("alert")).toHaveTextContent("Card photo URL must begin with https://.");

    await userEvent.clear(drawer.getByLabelText(/Card photo URL/));
    await userEvent.type(drawer.getByLabelText("Latitude"), "95");
    await userEvent.click(drawer.getByRole("button", { name: "Save" }));
    expect(await drawer.findByRole("alert")).toHaveTextContent("Enter both longitude and latitude");

    await userEvent.type(drawer.getByLabelText("Longitude"), "122.5");
    await userEvent.click(drawer.getByRole("button", { name: "Save" }));
    expect(await drawer.findByRole("alert")).toHaveTextContent("Latitude must be between -90 and 90.");
    expect(saves).toHaveLength(0);

    await userEvent.keyboard("{Escape}");
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());

    await userEvent.click(screen.getByRole("link", { name: "Settings" }));
    const settingsSignOuts = await screen.findAllByRole("button", { name: "Sign out" });
    expect(settingsSignOuts.length).toBeGreaterThanOrEqual(2);
  });

  it("deletes and bulk-updates locations with confirmation dialogs", async () => {
    let places: Record<string, unknown>[] = [
      { id: "wf-office-reg", kind: "office", name: "Registrar", status: "unverified", updated_at: "2026-12-01T10:00:00Z" },
      { id: "wf-room-101", kind: "room", name: "Room 101", status: "unverified", updated_at: "2026-12-01T10:00:00Z" },
    ];
    const deleteCalls: unknown[] = [];

    await renderApp("/admin/directory", vi.fn(async (input, init) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(true);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_places") return json(places);
      if (pathname === "/rest/v1/rpc/wayfinder_admin_processes") return json([]);
      if (pathname === "/rest/v1/rpc/save_wayfinder_place" && init?.method === "POST") {
        const body = JSON.parse(String(init.body));
        places = places.map((p) => (p.id === body.p_id ? { ...p, status: body.p_values.status } : p));
        return json(body.p_id);
      }
      if (pathname === "/rest/v1/rpc/delete_wayfinder_place" && init?.method === "POST") {
        const body = JSON.parse(String(init.body));
        deleteCalls.push(body);
        places = places.filter((p) => p.id !== body.p_id);
        return json(body.p_id);
      }
      throw new Error(`Unexpected request to ${pathname}`);
    }));
    await signIn();

    await screen.findByText("Room 101");
    await userEvent.click(screen.getAllByRole("checkbox", { name: "Select location" })[0]);
    await userEvent.click(within(screen.getByRole("region", { name: "Bulk location actions" })).getByRole("button", { name: "Publish" }));
    expect(await screen.findByRole("status")).toHaveTextContent("Updated 1 location to Published.");

    await userEvent.click(screen.getByRole("button", { name: "Delete Room 101" }));
    const dialog = await screen.findByRole("dialog", { name: "Delete location?" });
    expect(within(dialog).getByText(/Are you sure you want to delete/i)).toBeInTheDocument();
    await userEvent.click(within(dialog).getByRole("button", { name: "Delete location" }));

    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    expect(await screen.findByRole("status")).toHaveTextContent("Removed Room 101 from the directory.");
    expect(screen.queryByText("Room 101")).toBeNull();
    expect(deleteCalls).toEqual([{ p_id: "wf-room-101" }]);
  });

  it("uses in-app confirmation dialogs in ProcessEditor for publishing and deleting drafts", async () => {
    let guides = [
      { id: "proc-draft", name: "Draft Intake", status: "unverified", is_published: false, published_once: false, archived: false,
        revision: 1, source: "Registrar memo", requirements: [], steps: [{ position: 1, title: "Apply", action: "Submit" }] },
    ];
    const deleted: unknown[] = [];

    await renderApp("/admin/processes", vi.fn(async (input, init) => {
      const { pathname } = new URL(String(input));
      if (pathname === "/auth/v1/token") return json({ access_token: accessToken, refresh_token: "refresh", expires_at: expiresAt(), user });
      if (pathname === "/rest/v1/rpc/is_wayfinder_admin") return json(true);
      if (pathname === "/rest/v1/wayfinder_admin_faculty") return json([]);
      if (pathname === "/rest/v1/wayfinder_admin_places") return json([]);
      if (pathname === "/rest/v1/rpc/wayfinder_admin_list_processes") return json(guides);
      if (pathname === "/rest/v1/rpc/wayfinder_admin_delete_process" && init?.method === "POST") {
        const body = JSON.parse(String(init.body));
        deleted.push(body);
        guides = [];
        return json(body.p_id);
      }
      throw new Error(`Unexpected request to ${pathname}`);
    }));
    await signIn();

    await userEvent.click(await screen.findByText("Draft Intake"));
    await userEvent.click(screen.getByRole("button", { name: "Edit process" }));

    await userEvent.click(screen.getByRole("button", { name: "Verify & publish" }));
    const pubDialog = await screen.findByRole("dialog", { name: "Publish process guide?" });
    await userEvent.click(within(pubDialog).getByRole("button", { name: "Cancel" }));
    expect(screen.queryByRole("dialog")).toBeNull();

    await userEvent.click(screen.getByRole("button", { name: "Delete draft" }));
    const delDialog = await screen.findByRole("dialog", { name: "Delete draft guide?" });
    await userEvent.click(within(delDialog).getByRole("button", { name: "Delete draft" }));

    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    expect(await screen.findByRole("status")).toHaveTextContent("Draft process deleted.");
    expect(deleted).toEqual([{ p_id: "proc-draft" }]);
  });
});
