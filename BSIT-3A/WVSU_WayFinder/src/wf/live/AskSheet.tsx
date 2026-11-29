import { useEffect, useRef, useState, type FormEvent, type ReactNode } from "react";
import { Link } from "react-router-dom";
import { MAX_QUESTION, type Citation, type Lang, type LanguageChoice } from "../../../supabase/functions/ai-guide/logic";
import { GuideUnavailable, type GuideResult } from "../../lib/guideClient";
import { I, W, enc, useWF } from "../core";
import { BUNDLED_ROOMS } from "../data/roomDirectory";

const suggestions: Record<Lang, string[]> = {
  en: ["Where is the Registrar?", "Where is QH 1?", "How do I request a transcript?"],
  tl: ["Saan ang Registrar?", "Saan ang QH 1?", "Paano ako hihingi ng transcript?"],
  hil: ["Diin ang Registrar?", "Diin ang QH 1?", "Paano ako makapangayo sang transcript?"],
};

function destination(citation: Citation): string | null {
  const { type, id } = citation;
  if (type === "faculty") return `/directory/faculty/${enc(id)}`;
  if (type === "process") return ["proc-transcript", "transcript"].includes(id) ? "/directory/process/transcript" : null;
  const room = BUNDLED_ROOMS.find((entry) => entry.id === id);
  if (room) return `/map/place/${enc(room.app)}?room=${enc(room.id)}`;
  const place = Object.entries(W.places).find(([, record]: [string, any]) => record.dbId === id && record.shape);
  return place ? `/map/place/${enc(place[0])}` : null;
}

function failureMessage(error: GuideUnavailable) {
  if (error.reason === "rate-limited") return "The AI Guide is busy or has reached its usage limit. Please wait before trying again.";
  if (error.reason === "timeout") return "The AI Guide took too long to respond.";
  if (error.reason === "private-question") return "Remove email addresses and personal details, then try again.";
  if (error.reason === "bad-response") return "The AI Guide returned a response that couldn’t be verified.";
  return "The AI Guide couldn’t load an answer. You can retry or browse the directory.";
}

type Result =
  | { phase: "loading" }
  | { phase: "done"; value: GuideResult }
  | { phase: "error"; error: GuideUnavailable };

export function LiveAskSheet({ back, under }: { back: string; under: ReactNode }) {
  const { services: { askGuide } } = useWF();
  const [lang, setLang] = useState<LanguageChoice>("auto");
  const [input, setInput] = useState("");
  const [question, setQuestion] = useState("");
  const [result, setResult] = useState<Result | null>(null);
  const [waiting, setWaiting] = useState(false);
  const request = useRef<AbortController | null>(null);
  const retryAfter = result?.phase === "error" ? result.error.retryAfter : (result?.phase === "done" ? result.value.retryAfter ?? 0 : 0);
  const blocked = waiting && result?.phase === "error";
  useEffect(() => () => request.current?.abort(), []);
  useEffect(() => {
    if (!retryAfter) return;
    const timer = window.setTimeout(() => setWaiting(false), retryAfter * 1000);
    return () => window.clearTimeout(timer);
  }, [result, retryAfter]);

  async function ask(value: string, retry = false) {
    const q = value.trim();
    if (!askGuide || !q || q.length > MAX_QUESTION || request.current || blocked || (retry && waiting)) return;
    const controller = new AbortController();
    request.current = controller;
    setQuestion(q);
    setWaiting(false);
    setResult({ phase: "loading" });
    try {
      const answer = await askGuide(q, lang, controller.signal);
      if (!controller.signal.aborted) {
        setWaiting(Boolean(answer.retryAfter));
        setResult({ phase: "done", value: answer });
      }
    } catch (reason) {
      if (controller.signal.aborted) return;
      const error = reason instanceof GuideUnavailable ? reason : new GuideUnavailable("network");
      setWaiting(error.retryAfter > 0);
      setResult({ phase: "error", error });
    } finally {
      request.current = null;
    }
  }

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    void ask(input);
  }

  return <>
    {under}
    <Link className="scrim ask-scrim" to={back} aria-label="Close AI Guide" />
    <div className="sheet ask-sheet" role="dialog" aria-modal="true" aria-label="Ask WayFinder">
      <div className="ask-head">
        <span className="ask-badge"><I n="ask" /></span>
        <h2 className="h2 grow">Ask WayFinder</h2>
        <Link className="icon-btn" to={back} aria-label="Close"><I n="x" /></Link>
      </div>
      {!askGuide ? <p className="body" role="status">The AI Guide requires a Supabase connection.</p> : <>
        <p className="small">Ask about public campus information. Keep personal details out of your question.</p>
        <label className="small row" style={{ gap: 8, marginBlock: 12 }}>
          Answer language
          <select value={lang} disabled={result?.phase === "loading"} onChange={(event) => setLang(event.target.value as LanguageChoice)}>
            <option value="auto">Automatic</option>
            <option value="en">English</option>
            <option value="tl">Filipino</option>
            <option value="hil">Hiligaynon</option>
          </select>
        </label>
        {!result && <div className="ask-list">{suggestions[lang === "auto" ? "en" : lang].map((q) =>
          <button key={q} className="ask-q" type="button" onClick={() => void ask(q)}><span>{q}</span><I n="arrow" /></button>
        )}</div>}
        <form className="field ask-field" onSubmit={submit}>
          <input value={input} onChange={(event) => setInput(event.target.value)} maxLength={MAX_QUESTION}
            placeholder="Ask about a place, faculty member or process" aria-label="Campus question" />
          <button className="icon-btn" type="submit" aria-label="Send" disabled={!input.trim() || blocked || result?.phase === "loading"}><I n="arrow" /></button>
        </form>
      </>}
      {result && <div className="stack gap-12" style={{ marginBlock: 12 }}>
        <p className="bubble me">{question}</p>
        {result.phase === "loading" && <p role="status" className="body">Checking verified campus records…</p>}
        {result.phase === "error" && <div className="answer stack gap-12">
          <p className="body" role="alert">{failureMessage(result.error)}</p>
          {result.error.reason !== "private-question" &&
            <button type="button" className="btn outline" disabled={waiting} onClick={() => void ask(question)}>
              {waiting ? "Retry after the cooldown" : "Retry"}
            </button>}
        </div>}
        {result.phase === "done" && <article className="answer stack gap-12" aria-live="polite">
          {result.value.answerMode === "ai" && <p className="small">AI-assisted answer</p>}
          {result.value.answerMode === "records" && <p className="small">
            {result.value.fallbackReason ? "AI unavailable · Verified records only" : "Verified records only"}
          </p>}
          <p className="body" lang={result.value.lang === "tl" ? "fil" : result.value.lang} style={{ whiteSpace: "pre-line" }}>{result.value.answer}</p>
          {result.value.grounded ? <ul className="stack gap-8" aria-label="Verified sources">
            {result.value.citations.map((citation) => {
              const to = destination(citation);
              return <li key={`${citation.type}:${citation.id}`}>
                {to ? <Link className="link" to={to}>{citation.label}</Link> : <span className="small">{citation.label}</span>}
              </li>;
            })}
          </ul> : <Link className="link" to="/directory">Browse the directory</Link>}
          {result.value.fallbackReason &&
            <button type="button" className="btn outline" disabled={waiting} onClick={() => void ask(question, true)}>
              {waiting ? "Retry after the cooldown" : "Retry AI answer"}
            </button>}
        </article>}
      </div>}
    </div>
  </>;
}
