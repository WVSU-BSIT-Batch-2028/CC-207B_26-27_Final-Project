import { useEffect, useId, useLayoutEffect, useRef, useState, type FormEvent, type KeyboardEvent } from "react";
import { Link, useNavigate } from "react-router-dom";
import { displayCampusLabel, isCampusId, MAX_QUESTION, type Citation, type ConversationContext, type GuideNavigation, type Lang, type LanguageChoice } from "../../../supabase/functions/ai-guide/logic";
import { GuideUnavailable, type GuideResult } from "../../lib/guideClient";
import { I, W, campusScheduleClock, day, enc, range, useWF, type Start } from "../core";
import { BUNDLED_ROOMS } from "../data/roomDirectory";
import { navigationLinks } from "./navigationActions";
import { classroomDestinations, findScheduledMeeting, personalIntent, personalOrigins, recordedValue, scheduleAnswer, type PersonalAnswer } from "./personalSchedule";
import "./askChat.css";

const suggestions: Record<Lang, string[]> = {
  en: ["Where is the Registrar?", "Where is QH 1?", "Where is CICT Building?", "How do I apply for LOA?"],
  tl: ["Saan ang Registrar?", "Saan ang QH 1?", "Saan ang CICT Building?", "Paano mag-apply ng LOA?"],
  hil: ["Diin ang Registrar?", "Diin ang QH 1?", "Diin ang CICT Building?", "Ano ang kinahanglanon para sa LOA?"],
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

const sourceKind = {
  place: { icon: "pin", label: "Campus location" },
  faculty: { icon: "user", label: "Faculty profile" },
  process: { icon: "list", label: "University process" },
};
const floorLabels = { en: "Floor", tl: "Palapag", hil: "Andana" };
const navLabels = {
  en: { details: "View destination details", choose_start: "Choose Starting Location", directions: "Open Navigation",
    current_location: "Use My Location", floor_plan: "View Floor Plan", change_start: "Change Starting Location",
    from: "From", current: "Your location", source: "Verified campus record", notice: "Check estimated access on campus." },
  tl: { details: "Tingnan ang Destinasyon", choose_start: "Pumili ng Panimulang Lugar", directions: "Buksan ang Nabigasyon",
    current_location: "Gamitin ang Lokasyon Ko", floor_plan: "Tingnan ang Floor Plan", change_start: "Palitan ang Panimulang Lugar",
    from: "Mula sa", current: "Lokasyon mo", source: "Beripikadong tala ng campus", notice: "Kumpirmahin sa campus ang tinatayang daanan." },
  hil: { details: "Tan-awa ang Destinasyon", choose_start: "Magpili sang Halinan", directions: "Buksan ang Nabigasyon",
    current_location: "Gamita ang Akon Lokasyon", floor_plan: "Tan-awa ang Floor Plan", change_start: "Ilisi ang Halinan",
    from: "Halin sa", current: "Imo lokasyon", source: "Napamatud-an nga rekord sang campus", notice: "Kumpirmaha sa campus ang ginabulubanta nga alagyan." },
};

function NavigationCard({ navigation, links, lang, source, selectedStart }: {
  navigation: GuideNavigation; links: ReturnType<typeof navigationLinks>; lang: Lang; source?: Citation; selectedStart: Start | null;
}) {
  const labels = navLabels[lang];
  const origin = navigation.origin?.kind === "current" ? labels.current :
    navigation.origin?.kind === "selected" ? selectedStart?.label : navigation.originLabel;
  const details = [navigation.buildingLabel !== navigation.destinationLabel && navigation.buildingLabel && displayCampusLabel(navigation.buildingLabel),
    navigation.roomCode && navigation.roomCode.replaceAll(" ", "") !== navigation.destinationLabel.replaceAll(" ", "") && navigation.roomCode,
    navigation.floor !== undefined && `${floorLabels[lang]} ${navigation.floor}`].filter(Boolean).join(" · ");
  const primary = links.find(({ action }) => action === "directions" || action === "choose_start") ?? links[0];
  return <div className="live-chat-nav" lang={lang === "tl" ? "fil" : lang}>
    <strong>{displayCampusLabel(navigation.destinationLabel)}</strong>
    {details && <p className="small">{details}</p>}
    {origin && <p className="small">{labels.from} {displayCampusLabel(origin)}</p>}
    <Link className="btn sm primary live-chat-nav-primary" to={primary.to}
      state={primary.action === "current_location" ? { requestLocation: true } : undefined}>{labels[primary.action]}</Link>
    <div className="live-chat-nav-actions">{links.filter((link) => link !== primary).map(({ action, to }) =>
      <Link key={action} className="live-chat-nav-secondary"
        to={to} state={action === "current_location" ? { requestLocation: true } : undefined}>{labels[action]}</Link>)}</div>
    <p className="small">{labels.notice}</p>
    {source && <p className="live-chat-attribution">{labels.source}</p>}
  </div>;
}

function SourceCard({ citation, lang }: { citation: Citation; lang: Lang }) {
  const id = useId();
  const to = destination(citation);
  const { icon, label } = sourceKind[citation.type];
  const details = [citation.location, citation.floor === undefined ? undefined : `${floorLabels[lang]} ${citation.floor}`]
    .filter(Boolean).join(" · ");
  const content = <>
    <span className="live-chat-source-icon"><I n={icon} /></span>
    <span className="live-chat-source-text">
      <span className="live-chat-source-kind">{label}</span>
      <strong id={id}>{displayCampusLabel(citation.label)}</strong>
      {details && <span id={`${id}-details`} className="live-chat-source-detail">{details}</span>}
    </span>
    {to && <I n="chev" />}
  </>;
  return to
    ? <Link className="live-chat-source" to={to} aria-labelledby={id} aria-describedby={details ? `${id}-details` : undefined}>{content}</Link>
    : <div className="live-chat-source">{content}</div>;
}

const processLabels = {
  en: ["View Full Procedure", "Source"],
  tl: ["Tingnan ang Buong Proseso", "Pinagmulan"],
  hil: ["Tan-awa ang Bug-os nga Proseso", "Ginkuhaan"],
};

function AnswerStatus({ value }: { value: GuideResult }) {
  const status = !value.grounded ? value.navigation?.destination.kind === "map" ? "Campus map location" : "Insufficient evidence" : value.answerMode === "ai" ? "AI-assisted answer" :
    value.answerMode === "records" ? (value.fallbackReason ? "AI unavailable · Verified records only" : "Verified records only") : "Verified answer";
  return <p className={`live-chat-state ${!value.grounded ? "is-insufficient" : value.answerMode === "ai" ? "is-ai" : ""}`}>
    <I n={!value.grounded ? "info" : value.answerMode === "ai" ? "ask" : "check"} />{status}
  </p>;
}

type Result =
  | { phase: "loading" }
  | { phase: "done"; value: GuideResult }
  | { phase: "personal"; value: PersonalAnswer }
  | { phase: "error"; error: GuideUnavailable };
type Turn = { id: number; question: string; label?: string; lang: LanguageChoice; context?: ConversationContext; result: Result };

export function LiveAskSheet({ back, open }: { back: string; open: boolean }) {
  const { auth } = useWF();
  return <AccountAskSheet key={`${auth.user?.id ?? "guest"}:${auth.accountVersion}`} back={back} open={open} />;
}

function PersonalReply({ answer, lang }: { answer: PersonalAnswer; lang: LanguageChoice }) {
  const { S, loading, accountError, reloadTimetable } = useWF();
  const origins = answer.origin ? personalOrigins(answer.origin) : undefined;
  return <article className="live-chat-reply" aria-label="Personal timetable answer">
    <p className="live-chat-state"><I n="cal" />Personal timetable</p>
    <p className="live-chat-copy">{answer.message}</p>
    {answer.action === "schedule" && <Link className="live-chat-retry" to="/schedule">Open My Schedule</Link>}
    {answer.action === "retry" && <button type="button" className="live-chat-retry" disabled={loading}
      onClick={() => void reloadTimetable()}>{loading ? "Refreshing timetable…" : "Refresh timetable"}</button>}
    {answer.meetings?.map(({ x, mi, m }) => {
      const room = recordedValue(m[3]);
      const professor = recordedValue(m[4]);
      const current = !loading && !accountError ? findScheduledMeeting(S.saved, m[5]) : undefined;
      const roomIsCurrent = current && current.m[3] === m[3] && current.m[6] === m[6];
      const destinations = roomIsCurrent ? classroomDestinations(room ?? "", m[6], origins?.current) : [];
      const starts = !origins ? [S.start] : origins.options.length ? origins.options : [null];
      const routes = destinations.flatMap(navigation => starts.map(start => ({ navigation, start, links: navigationLinks(navigation, start) })));
      const classroom = room ?? destinations[0]?.destinationLabel;
      return <div key={m[5] ?? `${x.code}-${mi}`} className="live-chat-nav">
        <strong>{x.code}{x.title && x.title !== x.code ? ` · ${x.title}` : ""}</strong>
        <p className="small">{day(m[0])} · {range(m[1], m[2])}</p>
        <p className="small">{classroom ? `Classroom: ${classroom}` : "Classroom not assigned or recorded."}</p>
        <p className="small">{professor ? `Professor: ${professor}` : "Professor not assigned or recorded."}</p>
        {current && <Link className="live-chat-nav-secondary" to={`/class/${enc(current.x.code)}/${current.mi}`}>View class details</Link>}
        {roomIsCurrent && (room || m[6]) && (
          destinations.length > 1 ? <p className="small">Multiple campus rooms match. Confirm the correct classroom before choosing a destination.</p> :
          !routes.some(({ links }) => links.length) && <p className="small">This classroom could not be resolved to a verified map destination.</p>
        )}
        {origins && routes.some(({ links }) => links.length) && (
          origins.options.length > 1 ? <p className="small">Which starting location did you mean?</p> :
          !origins.current && !origins.options.length && <p className="small">I couldn’t confirm that starting location. Choose a start on the map or try its campus name.</p>
        )}
        {routes.map(({ navigation, start, links }) => links.length > 0 && <NavigationCard key={`${navigation.destination.id}:${start?.id ?? ""}`}
          navigation={navigation} links={links} selectedStart={start} lang={lang === "auto" ? "en" : lang} />)}
      </div>;
    })}
  </article>;
}

function AccountAskSheet({ back, open }: { back: string; open: boolean }) {
  const { S, auth, loading: timetableLoading, accountError, services: { askGuide } } = useWF();
  const navigate = useNavigate();
  const [lang, setLang] = useState<LanguageChoice>("auto");
  const [input, setInput] = useState("");
  const [turns, setTurns] = useState<Turn[]>([]);
  const [cooldown, setCooldown] = useState(0);
  const [personalContext, setPersonalContext] = useState<Pick<PersonalAnswer, "meetingId"> | null>(null);
  const request = useRef<AbortController | null>(null);
  const nextId = useRef(0);
  const history = useRef<HTMLDivElement>(null);
  const dialog = useRef<HTMLDivElement>(null);
  const heading = useRef<HTMLHeadingElement>(null);
  const composer = useRef<HTMLTextAreaElement>(null);
  const latest = turns.at(-1);
  const waiting = cooldown > 0;
  const blocked = waiting && latest?.result.phase === "error";
  const loading = turns.some(({ result }) => result.phase === "loading");
  useLayoutEffect(() => () => request.current?.abort(), []);
  useEffect(() => {
    if (!open) return;
    const opener = document.activeElement;
    heading.current?.focus({ preventScroll: true });
    const panel = dialog.current;
    const viewport = window.visualViewport;
    function fitViewport() {
      if (!viewport || !panel) return;
      // A mobile keyboard can shrink the visible viewport without resizing the layout viewport.
      panel.style.setProperty("--chat-viewport", `${viewport.height}px`);
      panel.style.setProperty("--chat-occluded", `${Math.max(0, window.innerHeight - viewport.height - viewport.offsetTop)}px`);
    }
    fitViewport();
    viewport?.addEventListener("resize", fitViewport);
    viewport?.addEventListener("scroll", fitViewport);
    return () => {
      viewport?.removeEventListener("resize", fitViewport);
      viewport?.removeEventListener("scroll", fitViewport);
      if (opener instanceof HTMLElement && opener.isConnected) opener.focus({ preventScroll: true });
    };
  }, [open]);
  useEffect(() => {
    if (!cooldown) return;
    const timer = window.setTimeout(() => setCooldown(0), Math.max(0, cooldown - Date.now()));
    return () => window.clearTimeout(timer);
  }, [cooldown]);
  useEffect(() => {
    if (history.current) history.current.scrollTop = history.current.scrollHeight;
  }, [open, turns]);

  async function ask(value: string, retry?: Turn, label?: string) {
    const q = value.trim();
    if (!q || q.length > MAX_QUESTION || request.current) return;
    const intent = !retry && personalIntent(q, personalContext !== null);
    if (intent) {
      const access = auth.pending ? "pending" : !auth.user ? "guest" : timetableLoading ? "loading" : accountError ? "error" : "ready";
      const answer = scheduleAnswer(intent, access, S.saved, campusScheduleClock(), personalContext?.meetingId);
      const turn: Turn = { id: nextId.current++, question: q, lang, result: { phase: "personal", value: answer } };
      setPersonalContext({ meetingId: answer.meetingId });
      setTurns(all => [...all, turn]);
      setInput("");
      return;
    }
    if (!askGuide || blocked || (retry && waiting)) return;
    setPersonalContext(null);
    const controller = new AbortController();
    request.current = controller;
    const previous = turns.filter(({ result }) => result.phase === "done" || result.phase === "personal").at(-1);
    const turn: Turn = retry ?? {
      id: nextId.current++, question: q, label, lang, result: { phase: "loading" },
      context: previous?.result.phase === "done" ? previous.result.value.context : undefined,
    };
    const update = (result: Result) => setTurns((all) => all.map((entry) => entry.id === turn.id ? { ...turn, result } : entry));
    if (retry) update({ phase: "loading" });
    else {
      setTurns((all) => [...all, turn]);
      setInput("");
    }
    try {
      const answer = await askGuide(q, turn.lang, controller.signal, turn.context);
      if (!controller.signal.aborted) {
        if (answer.retryAfter) setCooldown(Date.now() + answer.retryAfter * 1000);
        update({ phase: "done", value: answer });
      }
    } catch (reason) {
      if (controller.signal.aborted) return;
      const error = reason instanceof GuideUnavailable ? reason : new GuideUnavailable("network");
      if (error.retryAfter) setCooldown(Date.now() + error.retryAfter * 1000);
      update({ phase: "error", error });
    } finally {
      if (request.current === controller) request.current = null;
    }
  }

  function reset() {
    request.current?.abort();
    request.current = null;
    setPersonalContext(null);
    setTurns([]);
    setInput("");
    heading.current?.focus({ preventScroll: true });
  }

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    void ask(input);
  }

  function panelKeys(event: KeyboardEvent<HTMLDivElement>) {
    if (event.key === "Escape" && !event.defaultPrevented && !event.nativeEvent.isComposing) {
      event.preventDefault();
      void navigate(back);
    }
    if (event.key !== "Tab") return;
    const items = Array.from(event.currentTarget.querySelectorAll<HTMLElement>(
      'a[href], button:not(:disabled), select:not(:disabled), textarea:not(:disabled), [tabindex="0"]',
    ));
    const [first] = items;
    const last = items.at(-1);
    if (event.shiftKey && (document.activeElement === first || !items.includes(document.activeElement as HTMLElement))) {
      event.preventDefault();
      last?.focus();
    } else if (!event.shiftKey && document.activeElement === last) {
      event.preventDefault();
      first?.focus();
    }
  }

  if (!open) return null;
  return <>
    <Link className="scrim ask-scrim" to={back} aria-label="Close AI Guide" tabIndex={-1} />
    <div ref={dialog} className="sheet ask-sheet live-chat" role="dialog" aria-modal="true" aria-label="Ask WayFinder" onKeyDown={panelKeys}>
      <div className="live-chat-head">
        <span className="live-chat-brand"><I n="ask" /></span>
        <h2 ref={heading} tabIndex={-1} className="h2 grow">Ask WayFinder</h2>
        {turns.length > 0 && <button type="button" className="live-chat-tool" onClick={reset} aria-label="New conversation" title="New conversation"><I n="plus" /></button>}
        <Link className="live-chat-tool" to={back} aria-label="Close"><I n="x" /></Link>
      </div>
      {askGuide && <div className="live-chat-toolbar">
        <label>
          Answer language
          <select value={lang} disabled={loading} onChange={(event) => setLang(event.target.value as LanguageChoice)}>
            <option value="auto">Automatic</option>
            <option value="en">English</option>
            <option value="tl">Filipino</option>
            <option value="hil">Hiligaynon</option>
          </select>
        </label>
      </div>}
      <div ref={history} className="live-chat-history" tabIndex={0} role="log" aria-label="Conversation history">
        {!askGuide && <p role="status">Public campus answers require a Supabase connection.</p>}
        {!turns.length && <div className="live-chat-empty">
          <h3>What can I help you find?</h3>
          <p>Ask about campus or your saved timetable.</p>
          <div className="live-chat-suggestions">{[...(askGuide ? suggestions[lang === "auto" ? "en" : lang] : []), "What is my next class?"].map((q, index) =>
            <button key={q} type="button" onClick={() => { history.current?.focus({ preventScroll: true }); void ask(q); }}>
              <I n={q === "What is my next class?" ? "cal" : ["pin", "door", "bldg", "list"][index]} /><span>{q}</span><I n="chev" />
            </button>
          )}</div>
        </div>}
        {turns.map((turn) => {
          const { question, result } = turn;
          const value = result.phase === "done" ? result.value : undefined;
          const links = value?.navigation ? navigationLinks(value.navigation, S.start) : [];
          const source = links.length && value?.navigation?.destination.kind === "place" ?
            value.citations.find(({ type, id }) => type === "place" && id === value.navigation?.destination.id) : undefined;
          const process = value?.process && isCampusId(value.process.id) ? value.process : undefined;
          const processSource = process && value?.citations.find(({ type, id }) => type === "process" && id === process.id);
          const showProcess = process && processSource && !value?.clarification &&
            value?.navigation?.destination.kind !== "map" && value?.citations[0] === processSource;
          const processChoices = value?.processChoices;
          const sources = value?.citations.filter((citation) => citation !== source && citation !== processSource &&
            !(citation.type === "process" && processChoices?.some(({ id }) => id === citation.id))) ?? [];
          return <div key={turn.id} className="live-chat-turn">
          <p className="live-chat-question"><span className="live-chat-sr">You: </span>{turn.label ?? question}</p>
          {result.phase === "personal" && <PersonalReply answer={result.value} lang={turn.lang} />}
          {result.phase === "loading" && <p role="status" className="live-chat-reply live-chat-loading"><span aria-hidden="true" />Checking verified campus records…</p>}
          {result.phase === "error" && <div className="live-chat-reply is-error">
            <p role="alert"><I n="alert" />{failureMessage(result.error)}</p>
            {result.error.reason !== "private-question" &&
              <button type="button" className="live-chat-retry" disabled={waiting || loading} onClick={() => void ask(question, turn)}>
                {waiting ? "Retry after the cooldown" : "Retry"}
              </button>}
          </div>}
          {value && <article className="live-chat-reply" aria-label="WayFinder answer">
            {(!links.length || !value.grounded || value.fallbackReason) && !value.clarification && !processChoices && !processSource && <AnswerStatus value={value} />}
            {showProcess ? <div className="live-chat-nav" lang={value.lang === "tl" ? "fil" : value.lang}>
              <strong>{processSource.label}</strong>
              <p className="live-chat-copy">{value.answer}</p>
              <Link className="btn sm primary live-chat-nav-primary" to={`/directory/process/${enc(process.id)}?verified=1`}>
                {processLabels[value.lang][0]}
              </Link>
              <p className="live-chat-attribution">{processLabels[value.lang][1]} · {process.source}</p>
            </div> : <p className="live-chat-copy" lang={value.lang === "tl" ? "fil" : value.lang}>
              {value.clarification || processChoices ? value.answer.split("\n")[0] : value.answer}
            </p>}
            {processChoices && <div className="live-chat-choices">
              {processChoices.map(({ id, label }, index) => <button key={id} className="live-chat-retry" type="button"
                disabled={latest !== turn || loading || blocked} onClick={() => void ask(String(index + 1), undefined, label)}>{label}</button>)}
            </div>}
            {value.clarification && <div className="live-chat-choices">
              {value.clarification.options.map(({ ref, label }, index) =>
                <button className="live-chat-retry" type="button" key={`${ref.kind}:${ref.id}`}
                  disabled={latest !== turn || loading || blocked}
                  onClick={() => void ask(String(index + 1), undefined, displayCampusLabel(label))}>{displayCampusLabel(label)}</button>)}
            </div>}
            {value.navigation && links.length > 0 && <NavigationCard navigation={value.navigation} links={links} lang={value.lang} source={source} selectedStart={S.start} />}
            {sources.length > 0 ? <ul className="live-chat-sources" aria-label="Verified sources">
              {sources.map((citation) => <li key={`${citation.type}:${citation.id}`}>
                <SourceCard citation={citation} lang={value.lang} />
              </li>)}
            </ul> : !value.grounded && !value.clarification && !value.navigation && <Link className="live-chat-retry" to="/directory">Browse the directory <I n="chev" /></Link>}
            {value.fallbackReason &&
              <button type="button" className="live-chat-retry" disabled={waiting || loading} onClick={() => void ask(question, turn)}>
                {waiting ? "Retry after the cooldown" : "Retry AI answer"}
              </button>}
          </article>}
          </div>;
        })}
      </div>
      <form className="live-chat-composer" onSubmit={submit}>
        <textarea ref={composer} rows={1} value={input} onChange={(event) => setInput(event.target.value)} maxLength={MAX_QUESTION}
          placeholder="Ask about campus or your timetable…" aria-label="Campus question"
          onKeyDown={(event) => {
            if (event.key === "Enter" && !event.shiftKey && !event.nativeEvent.isComposing) {
              event.preventDefault();
              void ask(input);
            }
          }} />
        <button type="submit" aria-label="Send" title="Send"
          disabled={!input.trim() || loading || ((!askGuide || blocked) && !personalIntent(input, personalContext !== null))}><I n="arrow" /></button>
      </form>
    </div>
  </>;
}
