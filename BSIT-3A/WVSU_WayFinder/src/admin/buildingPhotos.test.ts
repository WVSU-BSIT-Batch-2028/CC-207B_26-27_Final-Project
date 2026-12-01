import { afterEach, describe, expect, it, vi } from "vitest";

const session = {
  access_token: "test-auth-token",
  refresh_token: "refresh",
  expires_at: Math.floor(Date.now() / 1000) + 3600,
  user: { id: "00000000-0000-0000-0000-00000000000a", email: "operator@example.test" },
};

afterEach(() => { vi.unstubAllEnvs(); vi.unstubAllGlobals(); vi.resetModules(); });

async function loadApi(fetchMock: typeof fetch) {
  vi.stubEnv("VITE_SUPABASE_URL", "https://wayfinder.example.test");
  vi.stubEnv("VITE_SUPABASE_ANON_KEY", "public-test-key");
  vi.stubGlobal("fetch", fetchMock);
  return import("./adminApi");
}

describe("building photo uploads", () => {
  it("rejects unsupported types and files over 5 MB before any request", async () => {
    const fetchMock = vi.fn(async () => new Response("{}", { status: 201 }));
    const api = await loadApi(fetchMock as unknown as typeof fetch);
    const gif = new File(["gif"], "plan.gif", { type: "image/gif" });
    const large = new File([new Uint8Array(6 * 1024 * 1024)], "photo.png", { type: "image/png" });
    await expect(api.uploadBuildingPhoto(session, "bldg-cict-building", gif)).rejects.toThrow(/PNG, JPG or WEBP/);
    await expect(api.uploadBuildingPhoto(session, "bldg-cict-building", large)).rejects.toThrow(/smaller than 5 MB/);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("uploads to a random name in the place's folder and returns the public URL", async () => {
    const fetchMock = vi.fn(async () => new Response("{}", { status: 200 }));
    const api = await loadApi(fetchMock as unknown as typeof fetch);
    const photo = new File(["png"], "Screen Shot 5.31.09 AM.png", { type: "image/png" });
    const url = await api.uploadBuildingPhoto(session, "bldg-cict-building", photo);

    const [requestUrl, init] = fetchMock.mock.calls[0] as unknown as [string, RequestInit];
    const pattern = /^https:\/\/wayfinder\.example\.test\/storage\/v1\/object\/building-photos\/bldg-cict-building\/[0-9a-f-]{36}\.png$/;
    expect(requestUrl).toMatch(pattern);
    expect(init.method).toBe("POST");
    const headers = new Headers(init.headers);
    expect(headers.get("Authorization")).toBe("Bearer test-auth-token");
    expect(headers.get("Content-Type")).toBe("image/png");
    expect(url).toBe(requestUrl.replace("/object/building-photos/", "/object/public/building-photos/"));
    expect(url).not.toMatch(/Screen|Shot|AM/);
  });

  it("reports storage failures instead of returning a URL", async () => {
    const fetchMock = vi.fn(async () => new Response(JSON.stringify({ message: "new row violates row-level security policy" }), { status: 403 }));
    const api = await loadApi(fetchMock as unknown as typeof fetch);
    const photo = new File(["png"], "photo.png", { type: "image/png" });
    await expect(api.uploadBuildingPhoto(session, "bldg-cict-building", photo)).rejects.toThrow(/row-level security/);
  });
});
