/* 05–16, 06A–06D, 33: Home, scan → review → save, schedule, class, notifications, lock screen, class reminder. */
import { useEffect, useId, useRef, useState, type FormEvent } from "react";
import { Link, Navigate, useLocation, useNavigate, useParams, useSearchParams } from "react-router-dom";
import {
  CAMPUS, DAY3, I, Needle, W, addNote, buildingOf, day, enc, fmtMin, initials, me, mins, movedNote, pfName, range,
  campusScheduleClock, sched, unread, upcoming, useWF, type Meeting, type State, type Subject,
} from "../core";
import { Bar, LockupBar, Tabs, Toast, toastHtml } from "../ui/chrome";
import { floorLabel, resolveRoom } from "../data/mapCatalog";
import { copySchedule, reminderNote } from "../demo/schedule";
import { Unavailable } from "../ui/Unavailable";
import { DeleteClassDialog, MeetingTimeDialog } from "./ClassActions";

function useScheduleClock() {
  const { S, demo } = useWF();
  const [date, setDate] = useState(() => new Date());
  useEffect(() => {
    if (demo) return;
    const timer = window.setInterval(() => setDate(new Date()), 30_000);
    return () => window.clearInterval(timer);
  }, [demo]);
  return demo
    ? { today: Number(W.today.day), now: S.now }
    : campusScheduleClock(date);
}

/* ---------- shared: the CICT → Quezon Hall route in miniature ---------- */
export function MiniRoute() {
  const r = W.routes["cict-building>quezon-hall"], xs = r.pts.map((q: number[]) => q[0]), ys = r.pts.map((q: number[]) => q[1]);
  const pad = 10, x0 = Math.min(...xs) - pad - 8, y0 = Math.min(...ys) - pad, w = Math.max(...xs) - x0 + pad + 14, h = Math.max(...ys) - y0 + pad;
  const near = CAMPUS.shapes.filter((s: any) => !s.line && s.cx > x0 - 40 && s.cx < x0 + w + 40 && s.cy > y0 - 40 && s.cy < y0 + h + 40);
  const d = "M" + r.pts.map((q: number[]) => q.join(" ")).join(" L"), e = r.pts[r.pts.length - 1], s0 = r.pts[0];
  return (
    <svg viewBox={`${x0} ${y0} ${w} ${h}`} preserveAspectRatio="xMidYMid slice" aria-hidden="true">
      <rect x={x0 - 50} y={y0 - 50} width={w + 100} height={h + 100} fill="#F2EADB" />
      {near.map((s: any, i: number) => <path key={i} d={s.d} fill={s.name === "Quezon Hall" ? "#F3B53A" : s.name === "CICT Building" ? "#9FC3E8" : "#E1D7C3"} stroke={s.name === "Quezon Hall" ? "#B87900" : "#CDBFA4"} strokeWidth=".5" />)}
      <path d={d} fill="none" stroke="#fff" strokeWidth="5" strokeLinejoin="round" strokeLinecap="round" />
      <path className="mini-line" d={d} fill="none" stroke="#123A9C" strokeWidth="2.6" strokeLinejoin="round" strokeLinecap="round" pathLength={1} />
      <circle cx={s0[0]} cy={s0[1]} r="3.6" fill="#2E6FB8" stroke="#fff" strokeWidth="1.4" /><circle cx={e[0]} cy={e[1]} r="4.2" fill="#F3B53A" stroke="#132D6B" strokeWidth="1.2" />
    </svg>
  );
}

/* ---------- class reminder: 15 minutes before class a notification slides in from the top ---------- */
/** Sends the sample reminder (today's CIT 251 moved to QH 1, you're still at CICT). Returns false when there's no schedule. */
export function useSendReminder() {
  const { set, demo } = useWF();
  return (force: boolean) => demo && set((d) => {
    if (!d.signed || !d.saved) return;
    if (!force && d.notified) return;
    const n = reminderNote(d);
    if (!n) return;
    d.notified = true; d.now = W.reminderDemo.at;
    addNote(d, n);
    d.toast = null; (d as State & { push?: number }).push = Date.now();
  });
}
export function PushHost() {
  const { S, set } = useWF(), nav = useNavigate();
  const stamp = (S as State & { push?: number }).push;
  const [state, setState] = useState<"in" | "out" | "">("");
  useEffect(() => { if (!stamp) return; setState("in"); const t = setTimeout(() => setState("out"), 12000); return () => clearTimeout(t); }, [stamp]);
  const r = W.reminderDemo, x = S.saved?.find((c) => c.code === r.code && c.row !== undefined);
  const m = x?.m[r.meeting];
  if (!stamp || !x || !m) return null;
  const b = W.places[buildingOf(m[3]) || ""];
  const hide = () => { setState("out"); set((d) => { delete (d as State & { push?: number }).push; }); };
  const y0 = useRef<number | null>(null);
  return (
    <div id="push" className={`push-wrap ${state}`} onPointerDown={(e) => { y0.current = e.clientY; }} onPointerUp={(e) => { if (y0.current != null && e.clientY - y0.current < -24) hide(); y0.current = null; }}>
      <div className="push" role="group" aria-label="Class reminder">
        <span className="push-ic"><img src="/wf/logo.png" alt="" /></span>
        <span className="push-body"><span className="push-top"><b>WayFinder</b><span>now</span></span>
          <span className="push-title">{x.code} in 15 min</span>
          <span className="push-text">Moved to <b>{m[3]}</b>, {b ? b.name : ""}.</span>
          <span className="push-actions">
            <button className="push-btn primary" type="button" onClick={() => { hide(); nav(`/map/route?from=${r.from}&to=${buildingOf(m[3])}&room=${enc(r.room)}`); }}><I n="map" /> Show on map</button>
            <button className="push-btn" type="button" onClick={() => { hide(); nav(`/class/${enc(x.code)}/${r.meeting}`); }}>View class</button>
          </span></span>
        <button className="push-x" type="button" aria-label="Dismiss" onClick={hide}><I n="x" /></button>
      </div>
    </div>
  );
}

/* ---------- Home: one glance tells you what's next, where, and how to get there ---------- */
export function Home() {
  const { S, set, demo, email } = useWF(), [p] = useSearchParams(), send = useSendReminder(), loc = useLocation();
  const { today, now } = useScheduleClock();
  useEffect(() => {
    if (!demo) return;
    if (p.get("returning")) set((d) => { d.signed = true; d.saved = d.saved || copySchedule(); });
    if (p.get("first")) set((d) => { d.firstTime = true; if (d.saved?.every(subject => subject.row !== undefined)) d.saved = null; });
  }, []); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { if (!demo || S.notified || !S.saved || !S.signed) return; const t = setTimeout(() => { if (window.location.pathname === "/home") send(false); }, 3500); return () => clearTimeout(t); }, [demo, S.notified, S.saved, S.signed, loc.key]); // eslint-disable-line react-hooks/exhaustive-deps
  const suite = useRef<HTMLDivElement>(null); const [card, setCard] = useState(0);
  useEffect(() => { const su = suite.current; if (!su) return; let t = 0; const on = () => { clearTimeout(t); t = window.setTimeout(() => { const cards = [...su.children] as HTMLElement[]; setCard(cards.reduce((best, c, k) => Math.abs(c.offsetLeft - su.scrollLeft - 12) < Math.abs(cards[best].offsetLeft - su.scrollLeft - 12) ? k : best, 0)); }, 60); }; su.addEventListener("scroll", on); return () => { clearTimeout(t); su.removeEventListener("scroll", on); }; }, []);
  const s = sched(S), list = upcoming(S, today), next = list.find((it) => mins(it.m[1]) > now), current = list.find((it) => mins(it.m[1]) <= now && mins(it.m[2]) > now);
  const startsIn = next ? mins(next.m[1]) - now : 0, moved = next && movedNote(S, next.x.code, next.mi);
  const hour = Math.floor(now / 60), greet = hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening";
  let free = 0, freeAt: number[] | null = null; for (let i = 1; i < list.length; i++) { const g = mins(list[i].m[1]) - mins(list[i - 1].m[2]); if (g > 0) { free += g; if (!freeAt) freeAt = [mins(list[i - 1].m[2]), mins(list[i].m[1])]; } }
  const week = s ? s.reduce((a, x) => a + x.m.length, 0) : 0;
  // Nothing left today: look ahead to the next day that has classes (the Flutter app does the same).
  let laterDay = today, later: ReturnType<typeof upcoming> = [];
  if (week > 0 && !next && !current) {
    for (let offset = 1; offset <= 7 && !later.length; offset++) { laterDay = ((today - 1 + offset) % 7) + 1; later = upcoming(S, laterDay); }
  }
  const featured = next ?? current ?? later[0] ?? null, inProgress = Boolean(current) && featured === current;
  const futureDay = !next && !current && later.length > 0, tomorrow = (today % 7) + 1, dayDistance = (laterDay - today + 7) % 7;
  const minutesLeft = current ? mins(current.m[2]) - now : 0, span = current ? Math.max(1, mins(current.m[2]) - mins(current.m[1])) : 1;
  const dialValue = futureDay ? (dayDistance === 0 ? 7 : dayDistance) : inProgress ? minutesLeft : startsIn;
  const dialUnit = futureDay ? (dialValue === 1 ? "day to start" : "days to start") : inProgress ? "min left" : "min to start";
  const dialFrac = futureDay ? (8 - dialValue) / 7 : inProgress ? Math.min(1, Math.max(0, 1 - minutesLeft / span)) : next ? Math.max(0.06, Math.min(1, 1 - startsIn / 60)) : 0;
  const laterHeading = laterDay === tomorrow ? (later.length === 1 ? "Class tomorrow" : "Classes tomorrow") : `Next ${day(laterDay)}`;
  const C = 2 * Math.PI * 42;
  const b = featured ? W.places[buildingOf(featured.m[3]) || ""] : null, n = unread(S), who = demo ? me(S) : S.profile;
  return (
    <section className="view has-tabs home2"><div className="scroll"><div className="home-wrap">
      <div className="hx">
        <div className="hx-top rise" style={{ ["--d" as string]: 0 }}><img className="hx-logo" src="/wf/logo-lockup.png" alt="WVSU WayFinder" width={881} height={399} />
          <span className="hx-actions"><Link className="bell" to="/notifications" aria-label={`Notifications${n ? `, ${n} new` : ""}`}><I n="bell" />{n ? <span className="bell-n">{n}</span> : null}</Link>
            <Link className="avatar" to="/profile?view=1" state={{ fromHome: true }} aria-label={who ? `Your profile, ${pfName(who)}` : "Profile"}>{who ? initials(who) : <I n="user" />}</Link></span></div>
        <p className="eyebrow rise" style={{ ["--d" as string]: 1 }}>{day(today).toUpperCase()} · {fmtMin(now)}</p>
        <h1 className="hx-title rise" style={{ ["--d" as string]: 1 }}>{who ? `${greet}, ${who.first}.` : `${greet}.`}</h1>
        <p className="hx-sub rise" style={{ ["--d" as string]: 2 }}>{current && next ? <>{current.x.code} is on now in {current.m[3]}. Next: <b>{next.x.code} in {startsIn} minutes</b>.</> : next ? <>{list.length} classes today. The first starts in <b>{startsIn} minutes</b>.</> : current ? <>{current.x.code} is on now until <b>{fmtMin(mins(current.m[2]))}</b>.</> : futureDay && featured ? <>No more classes today. Next: <b>{featured.x.code} {laterDay === tomorrow ? "tomorrow" : day(laterDay)} at {featured.m[1]}</b>.</> : "Let’s get your classes in one place."}</p>
        <Link className="hx-search rise" style={{ ["--d" as string]: 2 }} to="/map?focus=search"><I n="search" /><span>Search buildings, rooms, offices</span></Link>
        {featured ? (
          <article className="nextcard rise" style={{ ["--d" as string]: 3 }} aria-label={inProgress ? "Class in progress" : "Next class"}>
            <div className="nc-head"><span className="tag gold"><Needle size={14} /> {inProgress ? "IN CLASS NOW" : "NEXT CLASS"}</span><Link className="nc-link" to="/schedule">My schedule <I n="chev" /></Link></div>
            <div className="nc-main">
              <div className="dial" role="img" aria-label={`${dialValue} ${dialUnit}`}>
                <svg viewBox="0 0 100 100" aria-hidden="true"><circle cx="50" cy="50" r="42" fill="none" stroke="#E6EEF9" strokeWidth="9" />
                  <circle className="dial-arc" cx="50" cy="50" r="42" fill="none" stroke="url(#dialg)" strokeWidth="9" strokeLinecap="round" strokeDasharray={C.toFixed(1)} strokeDashoffset={(C * (1 - dialFrac)).toFixed(1)} style={{ ["--c" as string]: C.toFixed(1) }} transform="rotate(-90 50 50)" />
                  <defs><linearGradient id="dialg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stopColor="#3F8FD2" /><stop offset="1" stopColor="#1B3C8A" /></linearGradient></defs></svg>
                <span className="dial-num">{dialValue}</span><span className="dial-unit">{dialUnit}</span></div>
              <div className="nc-info"><p className="nc-code">{featured.x.code}</p><p className="nc-title">{featured.x.title}</p><p className="nc-time">{futureDay ? `${day(featured.m[0])} · ` : ""}{range(featured.m[1], featured.m[2])}</p></div>
            </div>
            {moved && <p className="moved"><I n="alert" /><span>Moved today from <b>{moved.from}</b> to <b>{moved.to}</b></span></p>}
            <div className={`nc-room${moved ? " is-moved" : ""}`}><div><p className="label">ROOM</p><p className="room">{featured.m[3]}</p></div>
              <div className="nc-bldg"><p className="label">BUILDING</p><p className="h3">{b ? b.name : "Not recorded"}</p><p className="small">{floorLabel(resolveRoom(b, featured.m[3])?.floor ?? null)}</p></div></div>
            <Link className="btn primary wide" to={`/class/${enc(featured.x.code)}/${featured.mi}`}><I n="pin" /> Find classroom</Link>
            {moved && next && <Link className="btn outline wide" to={`/map/route?from=${W.reminderDemo.from}&to=${buildingOf(next.m[3])}&room=${enc(next.m[3])}`}><I n="route" /> Show the way from CICT</Link>}
          </article>
        ) : (
          <article className="nextcard rise" style={{ ["--d" as string]: 3 }}>
            <span className="tag"><I n="cal" /> GET STARTED</span>
            <h2 className="h2" style={{ marginTop: 12 }}>{!demo && s?.length ? "No upcoming classes today" : "Add your class schedule"}</h2>
            <p className="body" style={{ marginTop: 6 }}>{demo ? "Scan your timetable once. WayFinder shows your next class and where it meets." : "Upload your PDF or timetable photo, review the classes, and save your schedule."}</p>
            <Link className="btn primary wide" to="/scan" style={{ marginTop: 16 }}><I n="camera" /> {demo ? "Scan timetable" : "Upload timetable"}</Link>
            <Link className={demo ? "link" : "btn primary wide"} to="/manual" style={{ marginTop: demo ? 4 : 16, alignSelf: "center" }}>Add a class by hand</Link>
          </article>
        )}
      </div>
      {week > 0 && <>
        <div className="statrow rise" style={{ ["--d" as string]: 4 }}>
          <div className="stat"><p className="stat-num">{list.length}</p><p className="stat-lbl">classes today</p></div>
          <div className="stat"><p className="stat-num">{free >= 60 ? <>{Math.round(free / 60)}<small>h</small></> : <>{free}<small>m</small></>}</p><p className="stat-lbl">{freeAt ? `free ${fmtMin(freeAt[0]).replace(/ (AM|PM)/, "")}–${fmtMin(freeAt[1])}` : "no gaps"}</p></div>
          <div className="stat"><p className="stat-num">{week}</p><p className="stat-lbl">meetings this week</p></div></div>
        <section className="hsec"><div className="hsec-head"><h2 className="h2">{futureDay ? laterHeading : "Today"}</h2>
            {futureDay ? <Link className="nc-link" to={`/schedule?view=week&day=${laterDay}`}>View day in My Schedule <I n="chev" /></Link>
              : <Link className="nc-link" to={`/schedule?view=week&day=${today}`}>Week view <I n="chev" /></Link>}</div>
          <ol className="tl2-list">{(futureDay ? later : list.filter((it) => mins(it.m[2]) > now)).map((it) => (
            <li key={`${it.si}-${it.mi}`}><Link className={`tl2${it === featured ? " is-next" : ""}`} to={`/class/${enc(it.x.code)}/${it.mi}`}>
              <span className="tl2-time">{it.m[1]}</span><span className="tl2-dot" aria-hidden="true" />
              <span className="tl2-body"><span className="tl2-code">{it.x.code}{it === featured && <> <span className="tag gold sm">{inProgress ? "Now" : "Next"}</span></>}</span><span className="small clamp1">{it.x.title}</span></span>
              <span className="room-sm">{it.m[3]}</span></Link></li>))}</ol></section>
      </>}
      <section className="hsec"><div className="hsec-head"><h2 className="h2">Get around campus</h2></div>
        <div className="suite" role="list" id="suite" ref={suite}>
          <Link className="suite-card" role="listitem" to={demo ? "/map/route?from=cict-building&to=quezon-hall&preview=1" : "/map"}><div className="sc-prev map">{demo ? <MiniRoute /> : <span className="suite-icon"><I n="map" /></span>}</div>
            <div className="sc-body"><p className="sc-title">{demo ? "Walk to Quezon Hall" : "Campus map"} <I n="chev" /></p><p className="small">{demo ? "Preview the path from CICT, turn by turn." : "Browse campus buildings and floor plans."}</p><span className="tag">WALK</span></div></Link>
          <Link className="suite-card" role="listitem" to="/directory"><div className="sc-prev dir"><div className="sc-row"><b>Registrar</b><span>Admin · F1</span></div><div className="sc-row"><b>Admission Office</b><span>Admin · F1</span></div><div className="sc-row"><b>CAS-SC Office</b><span>Student’s Center · F2</span></div></div>
            <div className="sc-body"><p className="sc-title">Directory <I n="chev" /></p><p className="small">Find an office and see which building and floor.</p><span className="tag">FIND</span></div></Link>
          <Link className="suite-card" role="listitem" to="/ask"><div className="sc-prev ask">{demo ? <><span className="q">Where is my Wednesday CIT 213 class?</span><span className="a"><Needle size={12} /> ICT 306 · 7:00 AM</span></> : <span className="suite-icon"><I n="ask" /></span>}</div>
            <div className="sc-body"><p className="sc-title">Ask WayFinder <I n="chev" /></p><p className="small">{demo ? "Ask where and when your classes meet." : "Ask about verified campus places, people and processes."}</p><span className="tag">ASK</span></div></Link>
        </div>
        <div className="suite-dots" role="tablist" aria-label="Get around campus cards">{[0, 1, 2].map((i) => <button key={i} role="tab" aria-selected={i === card} aria-label={`Card ${i + 1} of 3`} onClick={() => { const su = suite.current, c = su && su.children[i] as HTMLElement; if (su && c) su.scrollTo({ left: c.offsetLeft - 12, behavior: "smooth" }); }} />)}</div></section>
      {s && s.length > 0 && <div className="banner"><span className="banner-ico"><I n="cal" /></span><div className="grow"><p className="eyebrow">{demo ? "SY 2026–2027 · 1ST SEMESTER" : email ? "MY TIMETABLE" : "LOCAL SCHEDULE"}</p><p className="h3">{s.length} subjects saved</p><p className="small">{email ? "Synced with your account." : "Saved in this browser."}</p></div><Link className="btn sm outline" to={demo ? "/scan" : "/schedule"}>{demo ? "Rescan" : "Open schedule"}</Link></div>}
    </div></div><Tabs on="Home" /><Toast /></section>
  );
}

export function Scan() {
  const { S, set, stageUpload, auth } = useWF(), nav = useNavigate(), [params] = useSearchParams();
  const [fileName, setFileName] = useState("");
  const [error, setError] = useState("");
  const fileRef = useRef<HTMLInputElement>(null);
  const busy = useRef(false);
  const cancelled = useRef(false);
  useEffect(() => {
    cancelled.current = false;
    return () => { cancelled.current = true; };
  }, []);

  async function read(file: File) {
    if (busy.current) return;
    busy.current = true;
    setFileName(file.name);
    setError("");
    try {
      const { importTimetable } = await import("../demo/timetableImport");
      const result = await importTimetable(file);
      if (cancelled.current || auth.pending) return;
      if (!result.subjects.length) {
        setError("No class meetings were found. Try a clear screenshot or PDF with the subject table visible.");
        return;
      }
      stageUpload(file);
      set(d => {
        d.draft = result.subjects;
        d.draftWarnings = result.warnings;
        d.openSubj = [];
        d.lastEdit = null;
      });
      nav(params.get("replace") === "1" ? "/scan/review?replace=1" : "/scan/review");
    } catch (failure) {
      if (!cancelled.current) {
        setError(failure instanceof Error && /^(?:Choose|The local timetable)/.test(failure.message)
          ? failure.message : "This timetable couldn’t be read. Try a clear image or an unlocked PDF.");
      }
    } finally {
      busy.current = false;
      if (!cancelled.current) setFileName("");
    }
  }

  return (
    <section className="view"><Bar title="Upload timetable" back="/schedule" backLabel="Schedule" />
      <div className="scroll" style={{ top: 60 }}><div className="pad stack gap-16 scan-page">
        <div>
          <h1 className="sr-only">Upload your timetable</h1>
          <p className="scan-kicker">TIMETABLE SCAN</p>
          <p className="scan-intro">Choose your IUIS timetable or Certificate of Registration. Review every meeting before saving.</p>
        </div>
        {S.saved?.length ? <div className="note info"><I n="info" /><span>{params.get("replace") === "1" ? "Saving replaces your current timetable after confirmation." : "New classes will be added to your current timetable. Duplicates are skipped."}</span></div> : null}

        {fileName ? (
          <div className="scan-reading card" role="status">
            <div className="scan-row">
              <span className="scan-badge scan-badge-sm"><I n="camera" /></span>
              <div>
                <p className="scan-title">Reading your schedule…</p>
                <p className="scan-sub">Scanning {fileName} for classes and rooms</p>
              </div>
            </div>
            <div className="scan-progress"><span /></div>
          </div>
        ) : (
          <div className="scan-card">
            <div className="scan-row">
              <span className="scan-badge"><I n="upload" /></span>
              <div>
                <p className="scan-title">Upload a photo, screenshot or PDF</p>
                <p className="scan-sub">PDF, PNG, JPG or WebP · Up to 20 MB</p>
              </div>
            </div>
            <div className="scan-hints">
              <p className="scan-hints-label">BEST SCAN RESULTS</p>
              <p className="scan-hint"><I n="check" /><span>Keep the full subject code, day, time and room columns visible</span></p>
              <p className="scan-hint"><I n="check" /><span>Unlocked PDFs or sharp portal screenshots extract cleanly</span></p>
            </div>
            <input ref={fileRef} type="file" className="sr-only" aria-label="Timetable file" accept=".pdf,.jpg,.jpeg,.png,.webp" disabled={Boolean(fileName)} onChange={event => {
              const file = event.currentTarget.files?.[0];
              event.currentTarget.value = "";
              if (file) void read(file);
            }} />
            <button type="button" className="btn primary wide scan-choose" onClick={() => fileRef.current?.click()}>
              <I n="upload" /> Choose file
            </button>
          </div>
        )}

        {error && <p className="note warn" role="alert">{error}</p>}
        <Link className="link" to="/manual" style={{ alignSelf: "center" }}>Add classes by hand instead</Link>
      </div></div><Toast /></section>
  );
}

export function Reading() {
  return <Navigate to="/scan" replace />;
}

/* ---------- Review imported meetings before saving ---------- */
export function Review() {
  const { S, set, saveTimetable, stageUpload } = useWF(), [p, setP] = useSearchParams(), nav = useNavigate();
  const editKey = p.get("edit");
  const [editError, setEditError] = useState("");
  const [saving,setSaving]=useState(false);
  const leaving = useRef(false);
  useEffect(() => { setEditError(""); set((d) => { if (!d.draft) return; if (editKey && !d.openSubj.includes(+editKey.split("-")[0])) d.openSubj.push(+editKey.split("-")[0]); if (p.get("all") === "1") d.openSubj = (d.draft || []).map((_, i) => i); }); }, [editKey]); // eslint-disable-line react-hooks/exhaustive-deps
  if (!S.draft?.length) return leaving.current ? null : <Navigate to="/scan" replace />;
  const D = S.draft, total = D.reduce((a, x) => a + x.m.length, 0), allOpen = S.openSubj.length === D.length;
  const toggle = (si: number) => set((d) => { const i = d.openSubj.indexOf(si); if (i >= 0) d.openSubj.splice(i, 1); else d.openSubj.push(si); });
  const saveEdit = (e: FormEvent<HTMLFormElement>, si: number, mi: number) => {
    e.preventDefault(); const data = new FormData(e.currentTarget);
    const start = String(data.get("start")).trim().toUpperCase();
    const end = String(data.get("end")).trim().toUpperCase();
    const time = /^(?:[1-9]|1[0-2])(?::[0-5]\d)? [AP]M$/;
    if (!time.test(start) || !time.test(end) || mins(end) <= mins(start)) {
      setEditError("Enter times like 7:00 AM with the end after the start.");
      return;
    }
    set((d) => { const Dd = d.draft!, prev = Dd[si].m[mi].slice() as Meeting;
      Dd[si].m[mi] = [Number(data.get("day")), start, end, String(data.get("room")).trim(), ...prev.slice(4)] as Meeting;
      d.lastEdit = { key: `${si}-${mi}`, prev, label: `${Dd[si].code} ${day(prev[0])}` }; });
    setP(p.get("replace") === "1" ? {replace:"1"} : {}, { replace: true });
  };
  return (
    <section className="view review"><Bar title="Check your classes" back={p.get("replace") === "1" ? "/scan?replace=1" : "/scan"} backLabel="Upload" />
      <div className="scroll review-scroll" style={{ top: 60 }}><div className="pad stack gap-12" style={{ paddingBottom: 20 }}>
        <div className="row" style={{ alignItems: "flex-end" }}><h1 className="h1" style={{ flex: 1 }}>{D.length} {D.length === 1 ? "subject" : "subjects"}, {total} {total === 1 ? "meeting" : "meetings"}</h1></div>
        <div className="row" style={{ justifyContent: "space-between" }}><p className="small" style={{ flex: 1 }}>Open a subject to check its days, times and rooms.</p>
          <button className="link" type="button" style={{ minHeight: 40, padding: "0 4px", flex: "none" }} onClick={() => set((d) => { d.openSubj = allOpen ? [] : D.map((_, i) => i); })}>{allOpen ? "Collapse all" : `Show all ${total}`}</button></div>
        {!!S.draftWarnings?.length && <div className="note warn"><ul>{S.draftWarnings.map(warning => <li key={warning}>{warning}</li>)}</ul></div>}
        {D.map((x, si) => {
          const open = S.openSubj.includes(si), rooms = [...new Set(x.m.map((m) => m[3]))], editedHere = S.lastEdit && +S.lastEdit.key.split("-")[0] === si;
          return (
            <article key={x.code} className={`card subj${open ? " open" : ""}${editedHere ? " has-edit" : ""}`}>
              <button className="subj-head" type="button" aria-expanded={open} aria-controls={`subj-${si}`} onClick={() => toggle(si)}>
                <span className="grow"><span className="row" style={{ gap: 8 }}><span className="h3">{x.code}</span>{editedHere && <span className="pill gold" style={{ height: 22, fontSize: 12 }}>Edited</span>}</span><span className="small clamp1">{x.title}</span>
                  <span className="subj-sum">{x.m.map((m) => DAY3(m[0])).join(" · ")} <span aria-hidden="true">|</span> {rooms.join(", ")}</span></span>
                <span className="count">{x.m.length}<small>meeting{x.m.length > 1 ? "s" : ""}</small></span><I n="caret" cls="ico caret" /></button>
              {open && <div className="subj-body stack gap-8" id={`subj-${si}`}>{x.m.map((m, mi) => {
                const key = `${si}-${mi}`, edited = S.lastEdit && S.lastEdit.key === key;
                if (editKey === key) return (
                  <form key={key} className="card stack gap-12" style={{ padding: 14, background: "var(--cream)", borderColor: "var(--navy-2)" }} onSubmit={(e) => saveEdit(e, si, mi)}>
                    <p className="h3">Edit {x.code} · {day(m[0])}</p>
                    <label className="stack gap-8 label">Day<select name="day" defaultValue={m[0]}>{[1, 2, 3, 4, 5, 6, 7].map(k => <option key={k} value={k}>{day(k)}</option>)}</select></label>
                    <label className="stack gap-8 label">Room<span className="field"><input name="room" defaultValue={m[3]} autoComplete="off" autoFocus /></span></label>
                    <div className="row" style={{ gap: 10 }}><label className="stack gap-8 label" style={{ flex: 1 }}>Starts<span className="field"><input name="start" defaultValue={m[1]} /></span></label><label className="stack gap-8 label" style={{ flex: 1 }}>Ends<span className="field"><input name="end" defaultValue={m[2]} /></span></label></div>
                    {editError && <p role="alert" className="note warn">{editError}</p>}
                    <div className="row" style={{ gap: 10 }}><Link className="btn outline sm" style={{ flex: 1 }} to={p.get("replace") === "1" ? "/scan/review?replace=1" : "/scan/review"} replace>Cancel</Link><button className="btn primary sm" style={{ flex: 1 }} type="submit">Save meeting</button></div></form>);
                return (
                  <div key={key} className="stack gap-8">
                    <div className={`meeting${edited ? " edited" : ""}`}><span className="stack" style={{ gap: 2 }}><span className="h3" style={{ fontSize: 15 }}>{day(m[0])}</span><span className="small">{range(m[1], m[2])}</span></span><span className="room-sm">{m[3]}</span>
                      <Link className="icon-btn" to={`/scan/review?edit=${key}${p.get("replace") === "1" ? "&replace=1" : ""}`} replace aria-label={`Edit ${x.code} ${day(m[0])}`}><I n="edit" /></Link></div>
                    {edited && <div className="note ok undo-note" role="status"><I n="check" /><span style={{ flex: 1 }}>Updated {S.lastEdit!.label}.</span><button className="link" style={{ minHeight: 40, padding: "0 4px" }} onClick={() => set((d) => { const [a, b] = d.lastEdit!.key.split("-").map(Number); d.draft![a].m[b] = d.lastEdit!.prev; d.lastEdit = null; })}><I n="undo" /> Undo</button></div>}
                  </div>);
              })}</div>}
            </article>);
        })}
      </div></div>
      <div className="review-actions">{editError && <p role="alert">{editError}</p>}<button className="btn primary wide" disabled={saving} onClick={async () => {
        const replace=p.get('replace')==='1';
        if(replace && !window.confirm('Replace all current classes with this reviewed timetable?'))return;
        setSaving(true);try {await saveTimetable(D,replace,true);leaving.current=true;set(d=>{d.draft=null;d.draftWarnings=[];d.lastEdit=null;});nav(`/schedule?view=week&day=${Math.min(...D.flatMap(s=>s.m.map(m=>m[0])))}&saved=1`);}
        catch {setEditError('Could not save your timetable. Check your connection and try again.');}finally{setSaving(false);}
      }}><I n="check" /> {saving ? 'Saving…' : 'Save schedule'}</button>
        <div className="row" style={{ gap: 8, justifyContent: "center" }}><Link className="link" to={p.get("replace") === "1" ? "/scan?replace=1" : "/scan"}>Choose another file</Link><span aria-hidden="true" style={{ color: "var(--line-2)" }}>·</span>
          <button className="link" onClick={() => { const had = !!S.saved; stageUpload(null); leaving.current = true; set((d) => { d.draft = null; d.draftWarnings = []; d.lastEdit = null; d.toast = `<svg class="ico" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.5h.01"/></svg><span>Scan cancelled. Your schedule didn’t change.</span>`; }); nav(had ? "/schedule" : "/home"); }}>Cancel</button></div></div>
    </section>
  );
}

/* ---------- 33 add a class by hand ---------- */
export function Manual() {
  const { set, demo, saveTimetable } = useWF(), nav = useNavigate(), [d0, setD] = useState(3);
  const [error, setError] = useState("");
  const submit = async (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault(); const f = new FormData(e.currentTarget), subj = String(f.get("subject") || "").trim(), room = String(f.get("room") || "").trim();
    const start = String(f.get("start") || "").trim().toUpperCase(), end = String(f.get("end") || "").trim().toUpperCase();
    const time = /^(?:[1-9]|1[0-2])(?::[0-5]\d)? [AP]M$/;
    if (!subj || !room || !time.test(start) || !time.test(end) || mins(end) <= mins(start)) {
      setError("Enter a subject and room, and use times like 7:00 AM with the end after the start.");
      return;
    }
    const match=/^[A-Za-z]{2,9}\s*[- ]?\s*\d{1,4}[A-Za-z]?\b/.exec(subj);
    const code=match?.[0] || subj, title=match ? subj.slice(match[0].length).trim() || code : subj;
    try { await saveTimetable([{code,title,m:[[d0,start,end,room]]}]);set(d=>{d.toast=toastHtml('Class saved');if(!demo){d.view='week';d.weekDay=d0;}}); }
    catch {setError('Could not save this class. Please try again.');return;}
    nav(demo ? "/schedule" : `/schedule?view=week&day=${d0}`);
  };
  return (
    <section className="view"><Bar title="Add a class" back="/home" />
      <div className="scroll" style={{ top: 60 }}><form className="pad stack gap-16" style={{ paddingBottom: 28 }} onSubmit={submit}>
        <h1 className="h1">Add a class</h1>
        <label className="stack gap-8 label">Subject<span className="field"><input name="subject" placeholder="e.g. CIT 213 Human Computer Interaction 2" /></span></label>
        <div className="stack gap-8 label">Day<span className="seg" role="group" aria-label="Day of the week">{[1, 2, 3, 4, 5, 6, 7].map((k) => <button key={k} type="button" aria-pressed={k === d0} onClick={() => setD(k)}>{day(k).slice(0, 3)}</button>)}</span></div>
        <div className="row" style={{ gap: 10 }}><label className="stack gap-8 label" style={{ flex: 1 }}>Starts<span className="field"><input name="start" placeholder="7:00 AM" /></span></label><label className="stack gap-8 label" style={{ flex: 1 }}>Ends<span className="field"><input name="end" placeholder="10:00 AM" /></span></label></div>
        <label className="stack gap-8 label">Room<span className="field"><input name="room" placeholder="e.g. ICT 306" /></span></label>
        {error && <p className="note warn" role="alert">{error}</p>}
        <button className="btn primary wide" type="submit">Save class</button><Link className="link" to="/home" style={{ alignSelf: "center" }}>Cancel</Link>
      </form></div></section>
  );
}

/* ---------- 12–14 schedule: week at a glance, then the day as a rail ---------- */
type It = { x: Subject; si: number; mi: number; m: Meeting };
function DayRail({ items, isToday, S, now }: { items: It[]; isToday: boolean; S: State; now: number }) {
  const first = mins(items[0].m[1]), last = Math.max(...items.map((it) => mins(it.m[2])));
  const s0 = Math.floor(Math.min(first, isToday ? now : first) / 60) * 60, s1 = Math.ceil(last / 60) * 60, K = 1.05;
  const y = (m: number) => +((m - s0) * K).toFixed(1);
  const hours: number[] = []; for (let h = s0; h <= s1; h += 60) hours.push(h);
  const next = isToday ? items.find((it) => mins(it.m[1]) > now) : null;
  const ends:number[]=[],lanes=new Map<It,number>();
  for(const item of items){let lane=ends.findIndex(t=>t<=mins(item.m[1]));if(lane<0){lane=ends.length;ends.push(0);}ends[lane]=mins(item.m[2]);lanes.set(item,lane);}
  const gaps: number[][] = []; for (let i = 1; i < items.length; i++) { const a = mins(items[i - 1].m[2]), b = mins(items[i].m[1]); if (ends.length===1 && b - a >= 30) gaps.push([a, b]); }
  return (
    <div className="rail" style={{ height: Math.round((s1 - s0) * K + 8) }}>
      {hours.map((h) => <span key={h} className="rail-h" style={{ top: y(h) }}><span>{fmtMin(h)}</span></span>)}
      {gaps.map(([a, b]) => <div key={a} className="rail-free" style={{ top: y(a), height: +((b - a) * K - 6).toFixed(1) }}><span>Free for {b - a >= 60 ? `${Math.floor((b - a) / 60)} h${(b - a) % 60 ? ` ${(b - a) % 60} min` : ""}` : `${b - a} min`}</span></div>)}
      {items.map((it) => { const a = mins(it.m[1]), b = mins(it.m[2]), isNext = it === next, past = isToday && b <= now, onNow = isToday && a <= now && b > now, mv = movedNote(S, it.x.code, it.mi);
        return (
          <Link key={`${it.si}-${it.mi}`} className={`rail-b${isNext ? " next" : ""}${onNow ? " on-now" : ""}${past ? " past" : ""}${b - a < 100 ? " short" : ""}`} style={{ top: y(a), height: Math.max(28,+((b - a) * K - 6).toFixed(1)), left: `calc(100% * ${lanes.get(it)!/ends.length})`, width: `calc(100% / ${ends.length} - 4px)`, right:"auto", overflow:"hidden" }} to={`/class/${enc(it.x.code)}/${it.mi}`}>
            <span className="rb-main"><span className="rb-code">{it.x.code}{isNext ? " · next" : onNow ? " · now" : ""}</span>{mv && <span className="rb-moved">Moved from {mv.from} today</span>}<span className="rb-title">{it.x.title}</span><span className="rb-time">{range(it.m[1], it.m[2])}</span></span>
            <span className="rb-room">{it.m[3]}</span></Link>); })}
      {isToday && now >= s0 && now <= s1 && <div className="rail-now" style={{ top: y(now) }}><span>{fmtMin(now)}</span></div>}
    </div>
  );
}
export function Schedule() {
  const { S, set, loading, accountError, reloadTimetable, auth } = useWF(), [p] = useSearchParams(), nav = useNavigate();
  const owner = auth.user?.id;
  useEffect(() => { if (owner) void reloadTimetable(); }, [owner, reloadTimetable]);
  const { today, now } = useScheduleClock();
  const view = (p.get("view") as "today" | "week") || S.view;
  const requestedDay = Number(p.get("day") || S.weekDay || today);
  const d = Number.isInteger(requestedDay) && requestedDay >= 1 && requestedDay <= 7 ? requestedDay : today;
  useEffect(() => { if (view !== S.view || d !== S.weekDay) set((x) => { x.view = view; x.weekDay = d; }); }, [view, d]); // eslint-disable-line react-hooks/exhaustive-deps
  const s = S.saved ?? [];
  const showDay = view === "today" ? today : d, isToday = view === "today";
  const items: It[] = []; s.forEach((x, si) => x.m.forEach((m, mi) => { if (m[0] === showDay) items.push({ x, si, mi, m }); }));
  items.sort((a, b) => mins(a.m[1]) - mins(b.m[1]));
  const total = s.reduce((a, x) => a + x.m.length, 0);
  const span = items.length ? `${items.length} class${items.length > 1 ? "es" : ""}, ${items[0].m[1]} to ${items[items.length - 1].m[2]}` : "No classes";
  const S0 = 7 * 60, S1 = 18 * 60;
  return (
    <section className="view has-tabs sched2"><LockupBar />
      <div className="scroll" style={{ top: 60 }}><div className="pad stack gap-16" style={{ paddingBottom: 28 }}>
        {p.get("saved") && <div className="note ok" role="status"><I n="check" /><span><b>Schedule saved.</b> {s.length} subjects · {total} weekly meetings.</span></div>}
        {loading && <p role="status">Loading your timetable…</p>}
        {accountError && <p role="alert">{accountError} <button type="button" className="link" onClick={()=>void reloadTimetable()}>Retry</button></p>}
        {owner && !accountError && <button type="button" className="link" disabled={loading} onClick={() => void reloadTimetable()}>Refresh timetable</button>}

        <div className="sc-head"><h1 className="h1">My schedule</h1><div className="seg seg-sm" role="tablist"><button role="tab" aria-selected={view === "today"} onClick={() => nav("/schedule?view=today", { replace: true })}>Today</button><button role="tab" aria-selected={view === "week"} onClick={() => nav(`/schedule?view=week&day=${d}`, { replace: true })}>Week</button></div></div>
        {view === "week" && <div className="wk" role="tablist" aria-label="Week">{[1,2,3,4,5,6,7].map((k) => {
          const ms: Meeting[] = []; s.forEach((x) => x.m.forEach((m) => { if (m[0] === k) ms.push(m); }));
          return (
            <button key={k} className={`wk-day${k === d ? " on" : ""}${k === today ? " today" : ""}`} role="tab" aria-selected={k === d} aria-label={`${day(k)}, ${ms.length} classes`} onClick={() => nav(`/schedule?view=week&day=${k}`, { replace: true })}>
              <span className="wk-name">{DAY3(k)}</span><span className="wk-track">{ms.map((m, i) => <i key={i} style={{ top: `${((mins(m[1]) - S0) / (S1 - S0) * 100).toFixed(1)}%`, height: `${((mins(m[2]) - mins(m[1])) / (S1 - S0) * 100).toFixed(1)}%` }} />)}</span>
              <span className="wk-n">{ms.length || "–"}</span></button>);
        })}</div>}
        <div className="sc-day"><h2 className="h2">{view === "today" ? `Today · ${day(today)}` : day(d)}</h2><p className="small">{span}</p></div>
        {total === 0 ? <div className="card dashed stack gap-8" style={{ textAlign: "center" }}><p className="h3">Your schedule is empty</p><p className="small">Upload your timetable to add your classes.</p></div>
          : items.length ? <DayRail items={items} isToday={isToday} S={S} now={now} />
          : <div className="card dashed" style={{ textAlign: "center" }}><p className="h3">No classes on {day(showDay)}</p><p className="small" style={{ marginTop: 4 }}>Pick another day above to see its classes.</p></div>}
        <Link className="btn primary wide" to="/scan">{total ? 'Upload additional classes' : 'Upload timetable'}</Link>
        {total > 0 && <Link className="btn outline wide" to="/scan?replace=1">Replace timetable</Link>}
        <Link className="link" to="/manual" style={{ alignSelf: "center" }}>Add a class by hand</Link>

      </div></div><Tabs on="Schedule" /><Toast /></section>
  );
}

/* ---------- 15–16 one subject, every meeting; tap a meeting to see its room ---------- */
export function Klass() {
  const { S, demo } = useWF(), { code = "", mi: miS = "0" } = useParams(), [p] = useSearchParams(), nav = useNavigate(), loc = useLocation();
  const [edit, setEdit] = useState<{ subject: Subject; index: number; kind: "details" | "professor" } | null>(null);
  const [meetingDialog, setMeetingDialog] = useState<"time" | "delete" | null>(null);
  const mi = +miS;
  const editing = edit?.subject.code === code && edit.index === mi ? edit : null;
  const s = editing?.subject ?? S.saved?.find(x => x.code === code);
  if (!s?.m.length || !s.m[mi]) return <Unavailable title="Class details" message="This class meeting is not in your saved schedule." back="/schedule" />;
  const m = s.m[mi], bid = buildingOf(m[3]), b = bid ? W.places[bid] : null, flash = p.get("flash") === "1";
  const meetings = s.m.map((meeting, index) => ({ meeting, index }))
    .sort((a, b) => a.meeting[0] - b.meeting[0] || mins(a.meeting[1]) - mins(b.meeting[1]));
  const from = (loc.state as { from?: string } | null)?.from;
  return (
    <section className="view has-tabs"><Bar title={s.code} back="/schedule" backLabel={from === "answer" ? "Answer" : "Schedule"} />
      <div className="scroll" style={{ top: 60 }}><div className="pad stack gap-16" style={{ paddingBottom: 24 }}>
        <div className="stack gap-8"><h1 className="h1">{s.title}</h1><p className="small">{s.code} · {s.m.length} meetings a week</p></div>
        <div className="seg class-meeting-days" role="group" aria-label="Meeting">
          {meetings.map(({ meeting, index }) => (
            <button key={index} aria-label={`${day(meeting[0])}, ${range(meeting[1], meeting[2])}`} aria-pressed={index === mi}
              onClick={() => nav(`/class/${enc(s.code)}/${index}?flash=1`, { replace: true, state: loc.state })}>{day(meeting[0])}</button>
          ))}
        </div>
        <div className="tiles2" key={`${mi}-${flash}`}><div className={`vtile${flash ? " flash" : ""}`}><p className="label">TIME</p><p className="h2" style={{ marginTop: 6 }}>{range(m[1], m[2])}</p></div>
          <div className={`vtile${flash ? " flash" : ""}`}><p className="label">ROOM</p><p className="room" style={{ marginTop: 4 }}>{m[3] || "TBA"}</p></div></div>
        <div className="class-detail-actions stack gap-8">
          <button className="item" type="button" aria-label="Edit class details" onClick={() => setEdit({ subject: s, index: mi, kind: "details" })}>
            <I n="edit" /><span className="grow"><span className="h3">Edit class details</span><span className="small">Class code, description and classroom</span></span><I n="chev" cls="ico chev" />
          </button>
          <button className="item" type="button" aria-label={m[4] ? `Edit professor, ${m[4]}` : "Add a professor"} onClick={() => setEdit({ subject: s, index: mi, kind: "professor" })}>
            <I n="user" /><span className="grow"><span className="h3">{m[4] || "Add a professor"}</span><span className="small">Professor for this subject</span></span><I n="edit" cls="ico chev" />
          </button>
          <button className="item" type="button" aria-label="Change day or time of this meeting" onClick={() => setMeetingDialog("time")}>
            <I n="clock" /><span className="grow"><span className="h3">Change day or time</span><span className="small">Only this meeting</span></span><I n="chev" cls="ico chev" />
          </button>
          <button className="item" type="button" aria-label={`Delete ${s.code}`} onClick={() => setMeetingDialog("delete")} style={{ color: "#B3261E" }}>
            <I n="alert" /><span className="grow"><span className="h3">Delete class</span><span className="small">{s.m.length > 1 ? "Remove this meeting or the whole subject" : "Remove from your schedule"}</span></span>
          </button>
        </div>
        {movedNote(S, s.code, mi) && <p className="moved"><I n="alert" /><span>Today only: moved from <b>{S.moved!.from}</b> to <b>{S.moved!.to}</b>.</span></p>}
        <p className="body">{b ? b.name : "Building not recorded"} · {day(m[0])}s</p>
        <Link className="btn primary wide" to={bid ? `/map/place/${bid}?room=${enc(m[3])}&from=class` : `/map?q=${enc(m[3])}`}><I n="pin" /> Find classroom</Link>
        <Link className="btn outline wide" to="/ask" state={{ back: loc.pathname + loc.search }}>{demo ? "Ask about this class" : "Ask about campus"}</Link>
      </div></div><Tabs on="Schedule" />
      {editing && <ClassEditor key={`${code}/${mi}/${editing.kind}`} {...editing} close={() => setEdit(null)} />}
      {meetingDialog === "time" && <MeetingTimeDialog key={`time/${code}/${mi}`} subject={s} index={mi} close={() => setMeetingDialog(null)} />}
      {meetingDialog === "delete" && <DeleteClassDialog key={`delete/${code}/${mi}`} subject={s} index={mi} close={() => setMeetingDialog(null)} />}
    </section>
  );
}

/* ---------- 06D notifications ---------- */
export function Notifications() {
  const { S, set, demo } = useWF();
  useEffect(() => {
    const mountedAt = Date.now();
    set((d) => {
      if (demo && !d.notes.length) { const n = reminderNote(d); if (n) { addNote(d, { id: "saved", kind: "info", at: "6:30 AM", title: "Schedule saved", body: "7 subjects", read: true }); addNote(d, n); d.now = W.reminderDemo.at; } }
    });
    return () => {
      if (Date.now() - mountedAt > 50) {
        set((d) => { d.notes = d.notes.map((n) => ({ ...n, read: true })); });
      }
    };
  }, []); // eslint-disable-line react-hooks/exhaustive-deps
  const list = S.notes;
  return (
    <section className="view has-tabs notes2"><Bar title="Notifications" back="/home" backLabel="Home" />
      <div className="scroll" style={{ top: 60 }}><div className="pad stack gap-16" style={{ paddingBottom: 28 }}>
        <h1 className="h1">Notifications</h1>
        {list.length ? <><p className="label">Today</p>{list.map((n) => n.kind === "class" ? (
          <article key={n.id} className={`note-card${n.read ? "" : " unread"}`}>
            <div className="nt-head"><span className="push-ic"><img src="/wf/logo.png" alt="" /></span><span className="grow"><span className="nt-app">Class reminder</span><span className="nt-time">{n.at}</span></span>{!n.read && <span className="nt-dot" aria-label="New" />}</div>
            <h2 className="nt-title">{n.title}</h2><p className="body">{n.body}</p>
            {demo && <div className="nt-map"><MiniRoute /><span className="nt-map-l">CICT → {n.room}</span></div>}
            <div className="two-btn"><Link className="btn primary" to={n.map!}><I n="map" /> Show on map</Link><Link className="btn outline" to={n.cls!}>View class</Link></div></article>
        ) : (
          <article key={n.id} className="note-card small-note"><div className="nt-head"><span className="nt-ic"><I n="check" /></span><span className="grow"><span className="h3">{n.title}</span><span className="small">{n.body}</span></span><span className="nt-time">{n.at}</span></div></article>
        ))}</> : <div className="card dashed" style={{ textAlign: "center" }}><p className="h3">You’re all caught up</p><p className="small" style={{ marginTop: 4 }}>Reminders show up here.</p></div>}
        <ReminderSwitch />
      </div></div><Tabs on="Home" /></section>
  );
}
export function ReminderSwitch() {
  const { S, set, demo } = useWF();
  const [error, setError] = useState("");
  const [simulated, setSimulated] = useState(true);
  const active = useRef(false);
  useEffect(() => {
    active.current = true;
    return () => { active.current = false; };
  }, []);
  if (demo) return (
    <div className="card nt-settings"><div className="row">
      <span className="grow stack"><span className="h3">Class reminders</span><span className="small">{simulated ? "15 min before each class" : "Off"}</span></span>
      <button type="button" className={`switch${simulated ? " on" : ""}`} role="switch" aria-checked={simulated} aria-label="Class reminders" onClick={() => setSimulated(!simulated)}><span /></button>
    </div></div>
  );
  const revoked = Boolean(S.notificationsEnabled && typeof Notification !== "undefined" && Notification.permission !== "granted");
  return <div className="card nt-settings"><p className="h3">Class reminders</p><p className="small">15 minutes before class while this browser tab is open. For background phone reminders, use Flutter.</p>
    {revoked && <p className="note warn" role="status">Notifications are currently blocked in your browser settings. Re-allow them or turn reminders off.</p>}
    <button type="button" className="btn outline wide" onClick={async()=>{
      if(S.notificationsEnabled){set(d=>{d.notificationsEnabled=false;});return;}
      if(typeof Notification==='undefined'){setError('This browser does not support notifications.');return;}
      try {
        const permission = await Notification.requestPermission();
        if (!active.current) return;
        if (permission === "granted") set(d => { d.notificationsEnabled = true; });
        else setError("Allow notifications in your browser settings, then try again.");
      } catch {
        if (active.current) setError("Notifications could not be enabled.");
      }
    }}>{S.notificationsEnabled?'Turn off notifications':'Enable notifications'}</button>{error&&<p role="status">{error}</p>}</div>;
}

/* ---------- 06C lock screen: how the reminder arrives when the phone is locked ---------- */
export function Lock() {
  const { S, set } = useWF();
  useEffect(() => { set((d) => { if (!d.notes.some((x) => x.id === "remind")) { const n = reminderNote(d); if (n) addNote(d, n); } d.now = W.reminderDemo.at; }); }, []); // eslint-disable-line react-hooks/exhaustive-deps
  const n = S.notes.find((x) => x.id === "remind"), t = fmtMin(W.reminderDemo.at).replace(/ (AM|PM)/, "");
  return (
    <section className="view lock">
      <div className="lk-bg" aria-hidden="true"><svg viewBox="110 180 200 260" preserveAspectRatio="xMidYMid slice" aria-hidden="true">{CAMPUS.shapes.filter((x: any) => !x.line).map((x: any, i: number) => <path key={i} d={x.d} fill="rgba(255,255,255,.06)" stroke="rgba(255,255,255,.14)" strokeWidth=".5" />)}</svg></div>
      <div className="lk-top"><span className="lk-lock"><I n="lock" /></span><p className="lk-day">{day(W.today.day)}</p><p className="lk-time">{t}</p></div>
      {n && <div className="lk-stack">
        <article className="lk-note">
          <div className="nt-head"><span className="push-ic"><img src="/wf/logo.png" alt="" /></span><span className="grow"><span className="nt-app">WayFinder</span></span><span className="nt-time">now</span></div>
          <h2 className="lk-title">{n.title}</h2><p className="lk-body">{n.body}</p>
          <div className="nt-map lk-map"><MiniRoute /><span className="nt-map-l">CICT → {n.room}</span></div>
          <div className="lk-actions"><Link className="lk-btn primary" to={n.map!}><I n="map" /> Show on map</Link><Link className="lk-btn" to={n.cls!}>View class</Link></div>
        </article>
        <div className="lk-older" aria-hidden="true" /></div>}
      <div className="lk-foot"><span className="lk-home" aria-hidden="true" /></div>
    </section>
  );
}

function ClassEditor({ subject, index, kind, close }: {
  subject: Subject; index: number; kind: "details" | "professor"; close: () => void;
}) {
  const { S, editTimetable } = useWF();
  const nav = useNavigate(), loc = useLocation();
  const [error, setError] = useState(""), [busy, setBusy] = useState(false);
  const dialog = useRef<HTMLDialogElement>(null), title = useId();
  const professorOnly = kind === "professor";

  useEffect(() => {
    const modal = dialog.current!;
    const opener = document.activeElement;
    if (typeof modal.showModal === "function") modal.showModal();
    else modal.setAttribute("open", "");
    modal.querySelector("input")?.focus();
    return () => {
      if (modal.open) modal.close?.();
      if (opener instanceof HTMLElement && opener.isConnected) opener.focus();
    };
  }, []);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const fields = new FormData(event.currentTarget);
    const read = (key: string) => String(fields.get(key) ?? "").trim();
    const inputCode = read("code");
    const code = inputCode === subject.code ? subject.code : inputCode.toUpperCase().replace(/\s+/g, " ");
    const description = read("description");
    if (!professorOnly) {
      if ((code !== subject.code && !/^[A-Z]{2,9}\s*[- ]?\s*\d{1,4}[A-Z]?$/.test(code)) || !description) {
        setError("Enter a class code such as CIT 213 and a description.");
        return;
      }
      if (S.saved?.some(s => s.code === code && s.code !== subject.code)) {
        setError("Another subject already uses this class code.");
        return;
      }
    }
    setError("");
    setBusy(true);
    try {
      await editTimetable(subject, index, professorOnly ? { professor: read("professor") || null } : { code, description, room: read("room") });
      close();
      if (!professorOnly && code !== subject.code) nav(`/class/${enc(code)}/${index}`, { replace: true, state: loc.state });
    } catch {
      setError("Could not save. Check your connection and timetable, then try again.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <dialog ref={dialog} className="class-edit-dialog" aria-labelledby={title}
      onCancel={event => { event.preventDefault(); if (!busy) close(); }}>
      <form className="stack gap-12" onSubmit={submit}>
        <h2 className="h2" id={title}>{professorOnly ? `Professor for ${subject.code}` : "Edit class details"}</h2>
        {professorOnly ? <>
          <p className="small">This updates every meeting for this subject. Clear the name to remove it.</p>
          <label className="pf-f"><span className="label">Professor name</span><span className="field">
            <input name="professor" defaultValue={subject.m[index][4] ?? ""} maxLength={150} disabled={busy} />
          </span></label>
        </> : <>
          <p className="small">Class code and description apply to the subject. The classroom applies to this meeting only.</p>
          <label className="pf-f"><span className="label">Class code</span><span className="field">
            <input name="code" defaultValue={subject.code} maxLength={24} required disabled={busy} />
          </span></label>
          <label className="pf-f"><span className="label">Description</span><span className="field">
            <input name="description" defaultValue={subject.title} maxLength={150} required disabled={busy} />
          </span></label>
          <label className="pf-f"><span className="label">Room / classroom code</span><span className="field">
            <input name="room" defaultValue={subject.m[index][3]} maxLength={60} disabled={busy} />
          </span></label>
        </>}
        {error && <p className="note warn" role="alert">{error}</p>}
        <div className="class-edit-actions row">
          <button type="button" className="btn outline" onClick={close} disabled={busy}>Cancel</button>
          <button type="submit" className="btn primary" disabled={busy}>{busy ? "Saving…" : "Save changes"}</button>
        </div>
      </form>
    </dialog>
  );
}
