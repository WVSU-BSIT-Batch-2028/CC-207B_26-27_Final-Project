import { isLang, isObject, type Citation, type GuideAnswer, type LanguageChoice } from "../../supabase/functions/ai-guide/logic";
import { functionsUrl, isLiveConfigured, publishableKey } from "./data/live";

export type GuideResult = GuideAnswer & { retryAfter?: number };
export type AskGuide = (q: string, lang: LanguageChoice, signal?: AbortSignal) => Promise<GuideResult>;

export class GuideUnavailable extends Error {
  constructor(public reason: string, public retryAfter = 0) { super(reason); }
}

function cooldownSeconds(response: Response) {
  const seconds = Number(response.headers.get("Retry-After"));
  return Number.isFinite(seconds) && seconds > 0 ? Math.min(86400, Math.ceil(seconds)) : 60;
}

export async function requestGuide(q: string, lang: LanguageChoice, {
  fetcher = fetch, signal, requireEvidence = false,
}: { fetcher?: typeof fetch; signal?: AbortSignal; requireEvidence?: boolean } = {}): Promise<GuideResult> {
  if (!isLiveConfigured) throw new GuideUnavailable("not-configured");
  const timeout = AbortSignal.timeout(45_000);
  try {
    const res = await fetcher(`${functionsUrl}/ai-guide`, {
      method: "POST", headers: { apikey: publishableKey, "Content-Type": "application/json" },
      body: JSON.stringify(lang === "auto" ? { q } : { q, lang }),
      signal: signal ? AbortSignal.any([signal, timeout]) : timeout,
    });
    if (!res.ok) {
      if (res.status === 429) {
        throw new GuideUnavailable("rate-limited", cooldownSeconds(res));
      }
      if (res.status === 504 || res.status === 408) throw new GuideUnavailable("timeout");
      const error: unknown = await res.json().catch(() => null);
      if (res.status === 400 && isObject(error) && error.error === "private_question") {
        throw new GuideUnavailable("private-question");
      }
      throw new GuideUnavailable(`HTTP ${res.status}`);
    }
    const body: unknown = await res.json();
    if (!isObject(body) || typeof body.answer !== "string" || !Array.isArray(body.citations)
      || (requireEvidence && (body.evidenceVersion !== 1 || !isLang(body.lang) || (lang !== "auto" && body.lang !== lang)
        || typeof body.grounded !== "boolean" || !body.answer.trim()))) throw new GuideUnavailable("bad-response");
    const citations = body.citations.filter((item): item is Citation =>
      isObject(item) && ["place", "process", "faculty"].includes(String(item.type))
      && typeof item.id === "string" && item.id.length > 0 && typeof item.label === "string" && item.label.length > 0);
    const grounded = body.grounded === true && citations.length > 0;
    if (requireEvidence && (citations.length !== body.citations.length
      || citations.length > 3 || body.grounded !== (citations.length > 0))) throw new GuideUnavailable("bad-response");
    const answerMode = body.answerMode === "records" || body.answerMode === "ai" ? body.answerMode : undefined;
    const reason = body.fallbackReason;
    const fallbackReason = answerMode === "records" && (reason === "provider_timeout" || reason === "provider_unavailable"
      || reason === "invalid_output" || reason === "rate_limited") ? reason : undefined;
    return {
      answer: body.answer, lang: isLang(body.lang) ? body.lang : lang === "auto" ? "en" : lang,
      citations: grounded ? citations : [], grounded,
      ...(answerMode && { answerMode }), ...(fallbackReason && { fallbackReason }),
      ...(fallbackReason === "rate_limited" && { retryAfter: cooldownSeconds(res) }),
    };
  } catch (error) {
    if (error instanceof GuideUnavailable) throw error;
    throw new GuideUnavailable(timeout.aborted ? "timeout" : "network");
  }
}
