import { afterEach, describe, expect, it, vi } from "vitest";

afterEach(() => { vi.unstubAllEnvs(); vi.unstubAllGlobals(); vi.resetModules(); });

const json = (body: unknown) => ({ ok: true, status: 200, json: async () => body });
const id = "00000000-0000-0000-0000-000000000042";
const profile = { id, full_name: "Verified Instructor", position_title: "Instructor", official_email: null,
  office_hours: null, office_id: "office-it", college_id: "college-cict" };

async function load(fetchMock: ReturnType<typeof vi.fn>) {
  vi.stubEnv("VITE_SUPABASE_URL", "https://example.supabase.co");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "anon");
  vi.stubGlobal("fetch", fetchMock);
  return await import("./live");
}

describe("the live faculty directory", () => {
  it("pages by name and UUID and searches the supported fields", async () => {
    const fetchMock = vi.fn(async (url: string) => {
      const { pathname, searchParams } = new URL(url);
      expect(pathname).toBe("/rest/v1/faculty_directory");
      expect(searchParams.get("order")).toBe("full_name.asc,id.asc");
      expect(searchParams.get("status")).toBe("eq.verified");
      expect(searchParams.get("or")).toContain("official_email.ilike.*example*");
      expect(searchParams.get("select")).not.toMatch(/source|verified_by|verified_at|\*/);
      const offset = Number(searchParams.get("offset"));
      return json(Array.from({ length: offset === 0 ? 100 : 1 }, (_, i) => ({ ...profile,
        id: `00000000-0000-0000-0000-${String(offset + i).padStart(12, "0")}`, office_id: null, college_id: null })));
    });
    const { liveSearchFaculty } = await load(fetchMock);
    expect(await liveSearchFaculty("example")).toHaveLength(101);
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("links only visible office records and their verified parent buildings", async () => {
    const fetchMock = vi.fn(async (url: string) => {
      const { pathname, searchParams } = new URL(url);
      expect(searchParams.get("status")).toBe("eq.verified");
      if (pathname.endsWith("/faculty_directory")) {
        expect(searchParams.get("id")).toBe(`eq.${id}`);
        return json([profile]);
      }
      expect(pathname).toBe("/rest/v1/places");
      const ids = searchParams.get("id") ?? "";
      if (ids.includes("bldg-cict")) return json([{ id: "bldg-cict", kind: "building", name: "CICT Building", status: "verified" }]);
      return json([{ id: "college-cict", kind: "college", name: "College of ICT", short_name: "CICT", status: "verified" },
        { id: "office-it", kind: "office", name: "IT Faculty Office", parent_id: "bldg-cict", status: "verified" }]);
    });
    const { liveGetFaculty } = await load(fetchMock);
    expect(await liveGetFaculty(id)).toMatchObject({ id, collegeCode: "CICT", office: { id: "office-it", parent: { id: "bldg-cict" } } });
  });

  it("keeps a college affiliation without presenting a hidden office on the map", async () => {
    const fetchMock = vi.fn(async (url: string) => json(url.includes("/faculty_directory?")
      ? [profile] : [{ id: "college-cict", kind: "college", name: "College of ICT", status: "verified" }]));
    const { liveGetFaculty } = await load(fetchMock);
    expect(await liveGetFaculty(id)).toMatchObject({ id, collegeUnit: "College of ICT", office: undefined });
  });
});
