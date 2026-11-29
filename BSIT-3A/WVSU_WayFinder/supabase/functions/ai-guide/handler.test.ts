// @vitest-environment node
import { createGuideHandler, MODEL } from "./handler";

const config = { supabaseUrl: "https://wayfinder.example.test", publicKeys: ["legacy-public", "sb_publishable_new"], geminiKey: "fake-server-key" };
const headers = { apikey: "sb_publishable_new", "Content-Type": "application/json" };
const json = (value: unknown, status = 200, headers?: HeadersInit) => Response.json(value, { status, headers });
const reply = (value: unknown) => json({ candidates: [{ finishReason: "STOP", content: { parts: [{ text: JSON.stringify(value) }] } }] });
const post = (q: string, lang?: string) => new Request("https://app.example.test", {
  method: "POST", headers, body: JSON.stringify({ q, lang }),
});

const places = [
  { id: "admin", name: "Administration Building", kind: "building", status: "verified" },
  { id: "registrar", name: "Registrar", kind: "office", parent_id: "admin", floor: 1, status: "verified" },
  { id: "room-no", name: "Private draft room", kind: "room", room_code: "CB999", status: "unverified" },
];
function groundedReply(init?: RequestInit) {
  const payload = JSON.parse(String(init?.body));
  const { sources } = JSON.parse(payload.contents[0].parts[0].text);
  return reply({ refs: ["1"], answer: [sources[0].answerOptions.at(-1)] });
}

function fixture(model: (init?: RequestInit) => Response | Promise<Response> = groundedReply) {
  return vi.fn(async (input: RequestInfo | URL, init?: RequestInit): Promise<Response> => {
    const url = String(input);
    if (url.includes("/places?")) return json(places);
    if (url.includes("/faculty_directory?")) return json([
      { id: "faculty-1", full_name: "Ada Dela Cruz", position_title: "Instructor", office_id: "registrar", status: "verified", verified_by: "REDACT_ME" },
      { id: "faculty-2", full_name: "Hidden Dela Cruz", status: "demo" },
    ]);
    if (url.includes("/processes?")) return json([
      { id: "proc-transcript", name: "Transcript request", status: "verified", is_published: true,
        process_steps: [{ position: 2, title: "Claim", action: "Bring the receipt." }, { position: 1, title: "Apply", action: "Visit the Registrar." }],
        process_requirements: [{ position: 1, text: "Official receipt" }] },
      { id: "draft", name: "Private draft process", status: "verified", is_published: false },
    ]);
    return model(init);
  });
}

function useProviderClock() {
  vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout", "performance"] });
  // Native AbortSignal timeout timers are not driven by Vitest's fake clock.
  vi.spyOn(AbortSignal, "timeout").mockImplementation((ms) => {
    const controller = new AbortController();
    setTimeout(() => controller.abort(new DOMException("Timeout", "TimeoutError")), ms);
    return controller.signal;
  });
}

const lastTiming = () => JSON.parse(vi.mocked(console.info).mock.calls.at(-1)![0]);

describe("AI Guide Edge handler", () => {
  beforeEach(() => { vi.spyOn(console, "info").mockImplementation(() => {}); });
  afterEach(() => { vi.useRealTimers(); vi.restoreAllMocks(); });

  it("reads public fields using the public role and selects grounded evidence in the requested language", async () => {
    const fetcher = fixture();
    const handle = createGuideHandler({ ...config, edgeRegion: "ap-southeast-1", denoVersion: "2.1.4" }, fetcher);
    const response = await handle(post("Diin ang Registrer?", "hil"));
    const answer = await response.json();
    expect(response.status).toBe(200);
    expect(answer).toMatchObject({ evidenceVersion: 1, grounded: true, lang: "hil", answerMode: "ai",
      citations: [{ id: "registrar", label: "Registrar" }] });
    expect(answer.answer).toBe("Makita mo ang Registrar sa Administration Building, sa andana nga 1.");
    const calls = fetcher.mock.calls;
    const sourceCalls = calls.slice(0, 3);
    expect(sourceCalls.every(([url, init]) => String(url).includes("status=eq.verified") &&
      new Headers(init?.headers).get("apikey") === "legacy-public")).toBe(true);
    expect(sourceCalls.some(([url]) => String(url).includes("is_published=eq.true"))).toBe(true);
    expect(sourceCalls.some(([url]) => /verified_by|official_email|service_role/.test(String(url)))).toBe(false);
    const [url, init] = calls[3];
    expect(url).toBe(`https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`);
    expect(url).not.toContain(config.geminiKey);
    expect(init).toMatchObject({ method: "POST", redirect: "error" });
    expect(new Headers(init?.headers).get("x-goog-api-key")).toBe(config.geminiKey);
    expect(String(init?.body)).not.toMatch(/REDACT_ME|Private draft|Hidden Dela Cruz/);
    const payload = JSON.parse(String(init?.body));
    const context = JSON.parse(payload.contents[0].parts[0].text);
    expect(payload.generationConfig).toEqual({
      thinkingConfig: { thinkingLevel: "MINIMAL" }, maxOutputTokens: 384, responseMimeType: "application/json",
      responseJsonSchema: {
        type: "object", required: ["refs", "answer"], additionalProperties: false,
        properties: {
          refs: { type: "array", maxItems: 3, items: { type: "string", enum: context.sources.map((source: { ref: string }) => source.ref) } },
          answer: { type: "array", maxItems: 3, items: { type: "string" } },
        },
      },
    });
    expect(lastTiming()).toMatchObject({
      diagnostics_revision: "gemini-phases-v1", edge_region: "ap-southeast-1", deno_version: "2.1.4",
      gemini_stage: "complete", upstream_http_status: 200, finish_reason: "STOP", provider_error_code: null,
      gemini_request_bytes: new TextEncoder().encode(String(init?.body)).byteLength,
      candidate_record_count: context.sources.length, gemini_deadline_expired: false,
      gemini_config: { endpoint: url, model: MODEL, method: "POST", redirect: "error", timeout_ms: 30_000,
        thinking_level: "MINIMAL", max_output_tokens: 384, response_mime_type: "application/json",
        output_schema: "refs_and_answer", max_refs: 3 },
    });
    expect(JSON.stringify(lastTiming())).not.toMatch(/fake-server-key|sb_publishable_new|Diin ang Registrer|Administration Building/);
  });

  it("joins public faculty office records and renders published requirements and ordered steps", async () => {
    const fetcher = fixture();
    const handle = createGuideHandler(config, fetcher);
    const faculty = await (await handle(post("Saan ang opisina ni Ada Dela Cruz?", "tl"))).json();
    expect(faculty.answer).toContain("opisina ni Ada Dela Cruz ay Registrar, sa Administration Building");
    expect(faculty.answerMode).toBe("records");
    expect(faculty.citations[0].type).toBe("faculty");
    const process = await (await handle(post("How do I request a transcript?"))).json();
    expect(process.citations[0].type).toBe("process");
    expect(process.answer.indexOf("1. Apply")).toBeLessThan(process.answer.indexOf("2. Claim"));
    const requirements = await (await handle(post("What are the transcript requirements?"))).json();
    expect(requirements.answer).toContain("Official receipt");
    expect(fetcher.mock.calls.filter(([url]) => String(url).includes("/rest/v1/"))).toHaveLength(3);
  });

  it("does not call Gemini for missing evidence and fails closed on bad refs", async () => {
    const fetcher = fixture(() => reply({ refs: ["99"], answer: ["Invented hours"] }));
    const handle = createGuideHandler(config, fetcher);
    const unknown = await (await handle(post("Where is CB 999?"))).json();
    expect(unknown.grounded).toBe(false);
    expect(fetcher).toHaveBeenCalledTimes(3);
    expect(JSON.parse(vi.mocked(console.info).mock.calls[0][0])).toEqual({
      event: "ai_guide_timing", outcome: "insufficient_evidence",
      source_retrieval_ms: expect.any(Number), gemini_ms: null, answer_mode: "records",
    });
    const untrusted = await (await handle(post("Registrar"))).json();
    expect(untrusted).toMatchObject({ grounded: true, evidenceVersion: 1, answerMode: "records", fallbackReason: "invalid_output" });
    expect(untrusted.answer).not.toContain("Invented hours");
  });

  it("detects code switching without Gemini on exact locations and preserves Phase 1 language overrides", async () => {
    const fetcher = fixture();
    const handle = createGuideHandler(config, fetcher);
    const automatic = await (await handle(post("Can you tell me diin ang Registrar?"))).json();
    expect(automatic).toMatchObject({ lang: "hil", evidenceVersion: 1, grounded: true, answerMode: "records" });
    const manual = await (await handle(post("Can you tell me diin ang Registrar?", "en"))).json();
    expect(manual).toMatchObject({ lang: "en", evidenceVersion: 1, grounded: true, answerMode: "records",
      answer: "Registrar is in Administration Building, on floor 1.", citations: [{ type: "place", id: "registrar", label: "Registrar" }],
    });
    expect(fetcher).toHaveBeenCalledTimes(3);
  });

  it("uses only the database when the provider key is missing", async () => {
    const fetcher = fixture();
    const response = await createGuideHandler({ ...config, geminiKey: "" }, fetcher)(post("Registrar", "en"));
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ fallbackReason: "provider_unavailable", grounded: true });
    expect(fetcher).toHaveBeenCalledTimes(3);
  });

  it("rejects bad requests and exposes retry headers without disclosing provider details", async () => {
    const fetcher = fixture(() => json({ error: { status: "RESOURCE_EXHAUSTED", message: config.geminiKey,
      details: [{ answer: "secret-provider-details" }] } }, 429, { "Retry-After": "15" }));
    const handle = createGuideHandler(config, fetcher);
    expect((await handle(new Request("https://app.example.test", { method: "OPTIONS" }))).status).toBe(204);
    expect((await handle(new Request("https://app.example.test", { method: "POST" }))).status).toBe(401);
    expect((await handle(post("who", "es"))).status).toBe(400);
    expect((await handle(post("x".repeat(501)))).status).toBe(400);
    expect(await (await handle(post("Look up student@example.test"))).json()).toEqual({ error: "private_question" });
    expect((await handle(post("x".repeat(4100)))).status).toBe(413);
    expect(fetcher).not.toHaveBeenCalled();
    const limited = await handle(post("Registrar"));
    expect(limited.status).toBe(200);
    expect(limited.headers.get("Retry-After")).toBe("15");
    expect(limited.headers.get("Access-Control-Expose-Headers")).toBe("Retry-After");
    expect(await limited.json()).toMatchObject({ fallbackReason: "rate_limited", answerMode: "records", grounded: true });
    expect(lastTiming()).toMatchObject({
      outcome: "rate_limited", gemini_stage: "error_body", upstream_http_status: 429,
      provider_error_code: "RESOURCE_EXHAUSTED", gemini_body_ms: expect.any(Number), finish_reason: null,
    });
    expect(JSON.stringify(lastTiming())).not.toMatch(/fake-server-key|secret-provider-details/);
    expect((await handle(post("Registrar"))).status).toBe(200);
    expect(fetcher.mock.calls.filter(([url]) => String(url).includes(":generateContent"))).toHaveLength(1);
  });

  it("limits concurrency, releases provider slots, and caps requests per minute", async () => {
    let complete!: (response: Response) => void;
    const pending = new Promise<Response>((resolve) => { complete = resolve; });
    let calls = 0;
    const fetcher = fixture((init) => ++calls <= 2 ? pending.then((r) => r.clone()) : groundedReply(init));
    const handle = createGuideHandler(config, fetcher, () => 1_000_000);
    const first = handle(post("Registrar")), second = handle(post("Registrar"));
    await vi.waitFor(() => expect(calls).toBe(2));
    expect(await (await handle(post("Registrar"))).json()).toMatchObject({ fallbackReason: "rate_limited" });
    complete(reply({ refs: ["1"], answer: ["You’ll find Registrar in Administration Building, on floor 1."] }));
    expect((await first).status).toBe(200);
    expect((await second).status).toBe(200);
    for (let i = 0; i < 4; i++) expect((await handle(post("Registrar"))).status).toBe(200);
    expect((await handle(post("Registrar"))).headers.get("Retry-After")).toBe("60");
    for (let i = 0; i < 12; i++) expect((await handle(post("Registrar"))).status).toBe(200);
    expect((await handle(post("Registrar"))).status).toBe(429);
    expect(calls).toBe(6);
  });

  it("distinguishes unavailable source data and provider timeouts from insufficient evidence", async () => {
    const failingSources = vi.fn<typeof fetch>(async () => json({}, 503));
    const sourceFailure = await createGuideHandler(config, failingSources)(post("Registrar"));
    expect(sourceFailure.status).toBe(503);
    expect(await sourceFailure.json()).toEqual({ error: "sources_unavailable" });
    const timeout = fixture(() => { throw new DOMException("test timeout", "TimeoutError"); });
    const providerFailure = await createGuideHandler(config, timeout)(post("Registrar"));
    expect(providerFailure.status).toBe(200);
    expect(await providerFailure.json()).toMatchObject({ fallbackReason: "provider_timeout", grounded: true });
  });

  it("accepts a slow Gemini response, aborts at 30 seconds, and logs only safe timings", async () => {
    useProviderClock();
    let calls = 0;
    const fetcher = fixture((init) => new Promise((resolve, reject) => {
      init!.signal!.addEventListener("abort", () => reject(init!.signal!.reason), { once: true });
      if (++calls === 1) setTimeout(() => {
        const body = new ReadableStream({
          start(controller) {
            setTimeout(async () => {
              controller.enqueue(new Uint8Array(await groundedReply(init).arrayBuffer()));
              controller.close();
            }, 40);
          },
        });
        resolve(new Response(body));
      }, 11_300);
    }));
    const handle = createGuideHandler(config, fetcher);
    const slow = handle(post("Registrar"));
    await vi.advanceTimersByTimeAsync(11_340);
    expect(await (await slow).json()).toMatchObject({ grounded: true, citations: [{ id: "registrar" }] });
    const timing = vi.mocked(console.info);
    expect(JSON.parse(timing.mock.calls[0][0])).toMatchObject({
      event: "ai_guide_timing", outcome: "answered", source_retrieval_ms: expect.any(Number), gemini_ms: 11_340,
      gemini_headers_ms: 11_300, gemini_body_ms: 40, upstream_http_status: 200, gemini_stage: "complete",
    });

    const stalled = handle(post("Registrar"));
    await vi.advanceTimersByTimeAsync(29_999);
    expect(fetcher.mock.calls.at(-1)?.[1]?.signal?.aborted).toBe(false);
    await vi.advanceTimersByTimeAsync(1);
    const timedOut = await stalled;
    expect(timedOut.status).toBe(200);
    expect(await timedOut.json()).toMatchObject({ fallbackReason: "provider_timeout", answerMode: "records" });
    expect(JSON.parse(timing.mock.calls[1][0])).toMatchObject({
      event: "ai_guide_timing", outcome: "provider_timeout", source_retrieval_ms: expect.any(Number), gemini_ms: 30_000,
      gemini_headers_ms: null, gemini_body_ms: null, upstream_http_status: null,
      gemini_stage: "headers", gemini_deadline_expired: true, gemini_transport_error: "TimeoutError",
    });
  });

  it("identifies a body read that stalls after Gemini sends headers", async () => {
    useProviderClock();
    const fetcher = fixture((init) => new Promise((resolve) => setTimeout(() => {
      const body = new ReadableStream({
        start(controller) {
          controller.enqueue(new TextEncoder().encode('{"candidates":'));
          init!.signal!.addEventListener("abort", () => controller.error(init!.signal!.reason), { once: true });
        },
      });
      resolve(new Response(body));
    }, 20)));
    const pending = createGuideHandler(config, fetcher)(post("Registrar"));
    await vi.advanceTimersByTimeAsync(30_000);
    const response = await pending;
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ fallbackReason: "provider_timeout", grounded: true });
    expect(lastTiming()).toMatchObject({
      outcome: "provider_timeout", gemini_stage: "body", gemini_ms: 30_000,
      gemini_headers_ms: 20, gemini_body_ms: 29_980, upstream_http_status: 200,
      gemini_deadline_expired: true, gemini_transport_error: "TimeoutError", finish_reason: null,
    });
  });

  it("starts cooldown at the upstream 429 headers and bounds a stalled error body", async () => {
    useProviderClock();
    const cancel = vi.fn();
    const fetcher = fixture(() => new Response(new ReadableStream({ cancel }), {
      status: 429, headers: { "Retry-After": "15" },
    }));
    const handle = createGuideHandler(config, fetcher);
    const pending = handle(post("Registrar"));
    await vi.advanceTimersByTimeAsync(0);
    expect(await (await handle(post("Registrar"))).json()).toMatchObject({ fallbackReason: "rate_limited" });
    expect(fetcher.mock.calls.filter(([url]) => String(url).includes(":generateContent"))).toHaveLength(1);
    await vi.advanceTimersByTimeAsync(250);
    const response = await pending;
    expect(response.status).toBe(200);
    expect(response.headers.get("Retry-After")).toBe("15");
    expect(cancel).toHaveBeenCalledOnce();
    expect(lastTiming()).toMatchObject({
      gemini_stage: "error_body", upstream_http_status: 429, provider_error_code: null,
      gemini_body_ms: 250, gemini_deadline_expired: false,
    });
  });

  it.each([
    [() => json({ error: { status: "SECRET_UNRECOGNIZED_CODE" } }, 403), 403, "error_body", null],
    [() => new Response("secret-invalid-json"), 200, "response_json", null],
    [() => json({ candidates: [{ finishReason: "MAX_TOKENS" }] }), 200, "response_json", "MAX_TOKENS"],
    [() => json({ candidates: [{ finishReason: "STOP", content: { parts: [{ text: "secret-invalid-json" }] } }] }),
      200, "selection_json", "STOP"],
  ])("keeps provider errors generic and identifies the phase in the log", async (model, upstreamStatus, stage, finishReason) => {
    const response = await createGuideHandler(config, fixture(model))(post("Registrar"));
    expect(response.status).toBe(200);
    const fallbackReason = stage === "error_body" ? "provider_unavailable" : "invalid_output";
    const answer = await response.json();
    expect(answer).toMatchObject({ fallbackReason, grounded: true, answerMode: "records" });
    expect(answer.answer).not.toMatch(/SECRET_UNRECOGNIZED_CODE|secret-invalid-json/);
    expect(lastTiming()).toMatchObject({
      outcome: fallbackReason, upstream_http_status: upstreamStatus,
      gemini_stage: stage, finish_reason: finishReason, provider_error_code: null,
    });
    expect(JSON.stringify(lastTiming())).not.toMatch(/SECRET_UNRECOGNIZED_CODE|secret-invalid-json/);
  });
});
