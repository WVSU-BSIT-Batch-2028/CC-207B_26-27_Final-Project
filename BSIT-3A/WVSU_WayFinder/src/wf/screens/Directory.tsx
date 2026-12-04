import { LivePlaces } from "../live/Places";
/* 26–32: Directory page, office page, process page, Ask WayFinder. */
import { useEffect, useState, type FormEvent, type ReactNode } from "react";
import { fetchOfficials, type Official } from "../../lib/officialsApi";
import { Link, useLocation, useNavigate, useParams, useSearchParams } from "react-router-dom";
import { I, Needle, W, enc, processForMode, resolveBuildingPhoto, useLiveBuildingPhotos, useWF, type State } from "../core";
import { Bar, LockupBar, Tabs, Toast } from "../ui/chrome";
import { Silhouette, where } from "./Map";
import { BUNDLED_ROOMS, TYPE_LABEL, matchRoom, type RoomEntry } from "../data/roomDirectory";
import { answerFor, Q1 } from "../demo/ask";
import { FacultyList } from "./Faculty";
import { Unavailable } from "../ui/Unavailable";
import ProcessDetailPage from "../../features/processes/ProcessDetailPage";
import LoadError from "../../components/LoadError";
import { useAsync } from "../../lib/usePlaces";
import { isCampusId } from "../../../supabase/functions/ai-guide/logic";
import { navigationLinks } from "../live/navigationActions";

/* ---------- process helpers ---------- */
/** The buildings a process sends you to, in walking order (consecutive steps in one building share a stop). */
export function procStops(pr: any) {
  const out: { place: string; steps: number[]; offices: string[] }[] = [];
  pr.steps.forEach((st: any, i: number) => { if (!st.place) return; const last = out[out.length - 1];
    if (last && last.place === st.place) last.steps.push(i + 1); else out.push({ place: st.place, steps: [i + 1], offices: [] });
    if (st.office) out[out.length - 1].offices.push(st.office); });
  return out;
}
export const procDone = (S: State, id: string) => S.procDone[id] || [];
export const nextOf = (pr: any, done: number[]) => [...Array(pr.steps.length).keys()].map((i) => i + 1).find((k) => !done.includes(k)) || null;
export const stopState = (stp: { steps: number[] }, done: number[], nextStep: number | null) => stp.steps.every((k) => done.includes(k)) ? "done" : stp.steps.includes(nextStep as number) ? "now" : "todo";
export const shortOf = (oid: string) => W.offices[oid].short || W.offices[oid].name;
export const ProgressBar = ({ done, total, label }: { done: number; total: number; label: string }) => (
  <div className="pbar" role="progressbar" aria-valuemin={0} aria-valuemax={total} aria-valuenow={done} aria-label={label}><span style={{ width: `${(done / total * 100).toFixed(1)}%` }} /></div>
);
function Ext({ href, label, cls = "link" }: { href: string; label: string; cls?: string }) {
  const { demo } = useWF();
  return demo
    ? <span className="small">{label} is available in Live Mode.</span>
    : <a className={cls} href={href} target="_blank" rel="noopener">{label} <I n="ext" /></a>;
}
function ProcCard({ id, pr }: { id: string; pr: any }) {
  const { S } = useWF(), d = procDone(S, id).length, n = pr.steps.length, stops = procStops(pr);
  const sub = pr.order ? `Start online, then ${pr.order.slice(1).map((o: string[]) => o[0]).join(" → ")}.` : `${stops.length} buildings: ${stops.map((x) => W.places[x.place].name).join(" → ")}.`;
  return (
    <Link className="proc-card" to={`/directory/process/${id}`}>
      <span className="proc-ic"><I n="list" /></span><span className="grow"><span className="h3">{pr.title}</span><span className="small">{sub}</span>
        <span className="pc-prog"><ProgressBar done={d} total={n} label={`${d} of ${n} steps done`} /><span className="pc-n">{d ? `${d} of ${n} done` : `${n} steps`}</span></span></span><I n="chev" cls="ico chev" /></Link>
  );
}
const officeMatch = (o: any, q: string) => !q || [o.name, W.places[o.place].name, ...(W.places[o.place].aka || []), ...(o.keywords || [])].join(" ").toLowerCase().includes(q);
const processTab = "/directory?tab=processes";
function LiveProcessList({ query, hasLocalResults = false }: { query: string; hasLocalResults?: boolean }) {
  const { services: { processes } } = useWF();
  const list = useAsync(query, () => processes!.search(query), !!processes);
  if (!processes) return <p className="small">Connect to Live Mode to browse verified processes.</p>;
  if (list.state === "loading") return <p role="status">Loading process guides…</p>;
  if (list.state === "error") return <LoadError what="process guides" onRetry={list.reload} />;
  const guides = list.result.data.filter(guide => !guide.isDemo && isCampusId(guide.id));
  if (!guides.length) return hasLocalResults ? null : <p className="small">No verified process guides found.</p>;
  return <div className="stack gap-12">{guides.map((guide) =>
    <Link key={guide.id} className="proc-card" to={`/directory/process/${enc(guide.id)}?verified=1`}>
      <span className="proc-ic"><I n="list" /></span>
      <span className="grow"><span className="h3">{guide.name}</span><span className="small">{guide.steps.length} steps</span></span>
      <I n="chev" cls="ico chev" />
    </Link>)}</div>;
}

export function DirectoryProcess() {
  const { id = "" } = useParams();
  const [params] = useSearchParams();
  const { demo, S, services: { processes } } = useWF();
  const verified = params.get("verified") === "1";
  if (demo && !verified || !verified && processForMode(id, false)) return <Process />;
  if (!demo && processes && isCampusId(id)) {
    const load: typeof processes.get = async (processId) => {
      const result = await processes.get(processId);
      const guide = result.data;
      if (!guide || guide.isDemo || guide.id !== processId) return { data: null, mode: "live" };
      return result;
    };
    return <section className={`view${S.signed ? " has-tabs" : ""}`}>
      <Bar title="Process" back={processTab} backLabel="Processes" />
      <div className="scroll" style={{ top: 60 }}><div className="pad live-process-detail">
        <ProcessDetailPage key={id} id={id} load={load} back={processTab} officeRoute={async (officeId) => {
          if (!isCampusId(officeId)) return null;
          const view = await processes.place(officeId);
          if (!view || view.place.id !== officeId || view.place.status !== "verified" || view.parent?.status !== "verified") return null;
          const { kind, name } = view.place;
          if (kind !== "office" && kind !== "room") return null;
          return navigationLinks({
            version: 1, destination: { kind: "place", id: officeId }, destinationLabel: name,
            buildingId: view.parent.id, indoorKind: kind, actions: ["details"],
          }, null)[0]?.to ?? null;
        }} />
      </div></div>
      {S.signed && <Tabs on="Directory" />}
    </section>;
  }
  return <Unavailable title="University process" message="This process guide is unavailable." back={processTab} />;
}

/* ---------- 26–26C, 29–30 Directory ---------- */
function BuildingsTab({ query, none }: { query: string; none: () => ReactNode }) {
  const livePhotos = useLiveBuildingPhotos();
  const rows = (Object.entries(W.places) as [string, any][])
    .filter(([, pl]) => !query || [pl.name, ...(pl.aka || [])].join(" ").toLowerCase().includes(query))
    .map(([id, pl]) => ({ id, pl, photo: resolveBuildingPhoto(pl, livePhotos) }));
  rows.sort((a, b) => (+!!b.photo - +!!a.photo) || (+((b.pl.blueprints || []).length > 0) - +((a.pl.blueprints || []).length > 0)) || a.pl.name.localeCompare(b.pl.name));
  if (!rows.length) return <>{none()}</>;
  return <>
    <p className="small">{rows.filter((row) => row.photo).length} with photos · {rows.filter((row) => (row.pl.blueprints || []).length).length} with floor plans · the rest show their map outline</p>
    <div className="bgrid">{rows.map(({ id, pl, photo }) => (
      <Link key={id} className={`bcard${photo ? " has-photo" : ""}`} to={`/map/place/${id}`}>
        {photo ? <span className="bc-img"><img src={photo.src} alt="" loading="lazy" style={photo.focus ? { objectPosition: photo.focus } : undefined} /></span> : <span className="bc-img empty"><Silhouette shape={pl.shape} size={46} /><span>No photo yet</span></span>}
        <span className="bc-body"><span className="h3">{pl.name}</span><span className="bc-tags">{(pl.blueprints || []).length || pl.plans ? <span className="tag">Floor plan</span> : pl.shape ? <span className="tag off">Outline only</span> : <span className="tag off">No floor plan</span>}{!pl.shape && <span className="tag off">Not on map</span>}</span></span></Link>))}</div>
  </>;
}

/* ---------- Officials: database in Live Mode, bundled data in Demo Mode ---------- */
function OfficialsTab({ query, demo }: { query: string; demo: boolean }) {
  const [rows, setRows] = useState<Official[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [retry, setRetry] = useState(0);

  useEffect(() => {
    if (demo) return;
    let active = true;
    let controller: AbortController | undefined;

    function refresh() {
      controller?.abort();
      const request = new AbortController();
      controller = request;
      setLoading(true);
      setError("");
      void fetchOfficials(request.signal)
        .then((records) => {
          if (active && !request.signal.aborted) setRows(records);
        })
        .catch((failure: unknown) => {
          if (active && !request.signal.aborted) {
            setError(failure instanceof Error ? failure.message : "Unable to load officials.");
          }
        })
        .finally(() => {
          if (active && !request.signal.aborted) setLoading(false);
        });
    }

    function onVisibilityChange() {
      if (document.visibilityState === "visible") refresh();
    }

    refresh();
    window.addEventListener("focus", refresh);
    document.addEventListener("visibilitychange", onVisibilityChange);
    return () => {
      active = false;
      controller?.abort();
      window.removeEventListener("focus", refresh);
      document.removeEventListener("visibilitychange", onVisibilityChange);
    };
  }, [demo, retry]);

  if (!demo && loading) return <p role="status" className="small">Loading officials…</p>;
  if (!demo && error) return <>
    <LoadError what="university officials" onRetry={() => setRetry(value => value + 1)} />
    <p className="small" role="alert">{error}</p>
  </>;

  const officials: Official[] = demo
    ? (W.people as Omit<Official, "id">[]).map((person, index) => ({ ...person, id: `demo-${index}` }))
    : rows;
  const ppl = officials.filter((person) => !query ||
    [person.name, person.cred, person.role, person.unit, person.phone, person.tel]
      .filter(Boolean).join(" ").toLowerCase().includes(query));

  const ini = (name: string) => name.replace(/^Ma\. /, "M ").split(/\s+/)
    .filter(word => /^[A-Z]/.test(word) && !/^[A-Z]\.$/.test(word) && !/^I+$/.test(word))
    .map(word => word[0]);

  if (!ppl.length) return <div className="card stack gap-12" role="status">
    <p className="h3">{query ? "No matching officials found." : "No official records yet."}</p>
    <p className="small">{query ? "Try another name, role, unit or phone number." : "University officials will appear here when available."}</p>
  </div>;

  return <div className="list ppl">{ppl.map(person => {
    const initials = ini(person.name);
    return <div key={person.id} className="item ppl-row">
      <span className="ppl-av" aria-hidden="true">{initials[0] || ""}{initials.length > 1 ? initials[initials.length - 1] : ""}</span>
      <span className="grow">
        <span className="h3">{person.name}{person.cred && <span className="ppl-cred">, {person.cred}</span>}</span>
        <span className="ppl-role">{person.role}</span>
        <span className="small">{person.unit}</span>
        <span className="ppl-ph">{person.phone || person.tel || "No phone listed"}</span>
      </span>
      {person.tel && !demo && <a className="icon-btn ppl-call" href={`tel:${person.tel}`} aria-label={`Call ${person.name}'s office`}><I n="phone" /></a>}
    </div>;
  })}</div>;
}

export function Directory() {
  const { S, demo } = useWF(), [p] = useSearchParams(), nav = useNavigate(), loc = useLocation();
  const tab = p.get("tab") || "offices", raw = p.get("q") || "", q = raw.trim().toLowerCase(), signed = S.signed;
  const processes = Object.entries(W.processes).filter(([id]) => processForMode(id, demo)) as [string, any][];
  const chips: [string, string][] = [["offices", "Offices"], ["rooms", "Rooms"], ["processes", "Processes"], ["buildings", "Buildings"], ["faculty", "Faculty"], ["people", "Officials"]];
  const noResults = (kind: string) => {
    const other = kind === "office" ? "buildings" : "offices";
    return (
      <div className="card stack gap-12"><p className="h3">No {kind} called “{raw}” yet</p><p className="small">The directory lists places with a confirmed record. Try a shorter name, or ask WayFinder.</p>
        <div className="row" style={{ gap: 8, flexWrap: "wrap" }}><Link className="btn sm outline" to={`/directory?tab=${other}&q=${enc(q)}`}>Search {other}</Link><button className="btn sm outline" onClick={() => nav("/ask", { state: { back: loc.pathname + loc.search } })}>Ask WayFinder</button></div></div>
    );
  };
  let content: ReactNode = null;
  if (tab === "offices") {
    const hits = Object.entries(W.offices).filter(([, o]) => officeMatch(o, q)) as [string, any][];
    const procHits = q ? processes.filter(([, pr]) => [pr.title, ...pr.keywords].join(" ").toLowerCase().includes(q)) : [];
    const byPlace: Record<string, [string, any][]> = {}; hits.forEach(([id, o]) => (byPlace[o.place] = byPlace[o.place] || []).push([id, o]));
    content = hits.length ? <>
      {Object.entries(byPlace).map(([pid, list]) => { const pl = W.places[pid], floors = [...new Set(list.map(([, o]) => o.floor))].filter(Boolean).sort();
        return (
          <section key={pid} className="dgroup"><header className="dg-head"><Silhouette shape={pl.shape} /><div className="grow"><h2 className="h3">{pl.name}</h2><p className="small">{list.length} office{list.length > 1 ? "s" : ""}{floors.length ? `, floor${floors.length > 1 ? "s" : ""} ${floors.join(" and ")}` : ""}</p></div></header>
            <div className="dg-list">{list.map(([id, o]) => <Link key={id} className="item office-row" to={`/directory/office/${id}`}><span className="grow"><span className="h3">{o.name}</span><span className="small">{where(o)}</span></span><I n="chev" cls="ico chev" /></Link>)}</div></section>);
      })}
      {procHits.length > 0 && <section className="dgroup"><header className="dg-head"><span className="proc-ic"><I n="list" /></span><div className="grow"><h2 className="h3">Related process</h2></div></header>
        <div className="dg-list">{procHits.map(([id, pr]) => <Link key={id} className="item" to={`/directory/process/${id}`}><span className="grow"><span className="h3">{pr.title}</span><span className="small">{W.offices[pr.office].name} · {pr.steps.length} steps</span></span><I n="chev" cls="ico chev" /></Link>)}</div></section>}
    </> : noResults("office");
  }
  if (tab === "rooms") content = <RoomsTab rooms={BUNDLED_ROOMS} q={raw.trim()} none={() => noResults("room")} />;
  if (tab === "processes") { const list = processes.filter(([, pr]) => !q || [pr.title, ...pr.keywords].join(" ").toLowerCase().includes(q));
    content = demo ? <div className="stack gap-12">{list.length ? list.map(([id, pr]) => <ProcCard key={id} id={id} pr={pr} />) : noResults("process")}</div>
      : <div className="stack gap-12">{list.map(([id, pr]) => <ProcCard key={id} id={id} pr={pr} />)}<LiveProcessList key={q} query={q} hasLocalResults={list.length > 0} /></div>; }
  if (tab === "buildings") {
    content = <BuildingsTab query={q} none={() => noResults("building")} />;
  }
  if (tab === "faculty") content = <FacultyList key={raw.trim()} query={raw.trim()} />;
  if (tab === "people") content = <OfficialsTab query={q} demo={demo} />;
  const submit = (e: FormEvent<HTMLFormElement>) => { e.preventDefault(); nav(`/directory?tab=${tab}&q=${enc(String(new FormData(e.currentTarget).get("q") || ""))}`, { replace: true }); };
  return (
    <section className={`view${signed ? " has-tabs" : ""} dir2`}>{signed ? <LockupBar /> : <Bar title="Directory" back="/login" backLabel="Welcome" />}
      <div className="scroll" style={{ top: 60 }}><div className="pad stack gap-16" style={{ paddingBottom: 28 }}>
        <h1 className="h1">Directory</h1>
        <form className="field" role="search" onSubmit={submit}><I n="search" /><input name="q" key={raw} defaultValue={raw}
          placeholder={tab === "people" ? "Search official name, role, unit or phone" : tab === "faculty" ? "Search by name, title or email" : tab === "rooms" ? "Try “NAB 201”, “ICT 302” or “Dean’s Office”" : tab === "processes" && !demo ? "Search guides, documents or requirements" : "Try “Registrar” or “transcript”"}
          aria-label={tab === "people" ? "Search officials" : tab === "faculty" ? "Search faculty" : "Search offices, processes and buildings"} /></form>
        <div className="chips" role="tablist" aria-label="Directory sections">{chips.map(([k, l]) => <button key={k} role="tab" className="chip" aria-selected={k === tab} onClick={() => nav(`/directory?tab=${k}${q ? `&q=${enc(q)}` : ""}`, { replace: true })}>{l}</button>)}</div>
        {!demo && ["buildings", "offices", "rooms"].includes(tab) ? <LivePlaces kind={tab === "buildings" ? "building" : tab === "offices" ? "office" : "room"} query={raw} /> : content}
      </div></div>{signed && <Tabs on="Directory" />}<Toast /></section>
  );
}

/* ---------- Rooms: every room and office on the blueprints, grouped by building ---------- */
const byFloorThenName = (a: RoomEntry, b: RoomEntry) => (a.floor ?? 99) - (b.floor ?? 99) || (a.code || a.name).localeCompare(b.code || b.name, undefined, { numeric: true });
function RoomRow({ r }: { r: RoomEntry }) {
  const href = `/map/place/${r.app}?room=${enc(r.id)}`, title = r.code ? r.label : r.name;
  const sub = [r.code && r.name !== r.label ? r.name : null, r.floor ? `Floor ${r.floor}` : "Floor not printed", TYPE_LABEL[r.type]].filter(Boolean).join(" · ");
  return <Link className="item office-row" to={href}><span className="grow"><span className="h3">{title}</span><span className="small">{sub}</span></span><I n="chev" cls="ico chev" /></Link>;
}
function RoomsTab({ rooms, q, none }: { rooms: RoomEntry[]; q: string; none: () => ReactNode }) {
  const hits = rooms.filter((r) => matchRoom(r, q));
  if (!hits.length) return <>{none()}</>;
  const groups = new Map<string, RoomEntry[]>();
  hits.forEach((r) => groups.set(r.b, [...(groups.get(r.b) || []), r]));
  const list = [...groups.values()].sort((a, b) => a[0].building.localeCompare(b[0].building));
  return <>
    <p className="small">{hits.length} {hits.length === 1 ? "place" : "places"} in {list.length} {list.length === 1 ? "building" : "buildings"}{q ? "" : ", from the campus blueprints"}</p>
    {list.map((rs) => { const r0 = rs[0], pl = r0.app ? W.places[r0.app] : null, floors = [...new Set(rs.map((r) => r.floor).filter(Boolean))].sort();
      const head = <header className="dg-head">{pl && pl.shape ? <Silhouette shape={pl.shape} /> : <span className="proc-ic"><I n="pin" /></span>}<div className="grow"><h2 className="h3">{r0.building}</h2><p className="small">{rs.length} room{rs.length > 1 ? "s" : ""}{floors.length ? `, floor${floors.length > 1 ? "s" : ""} ${floors.join(", ")}` : ""}</p></div></header>;
      const items = <div className="dg-list">{[...rs].sort(byFloorThenName).map((r) => <RoomRow key={r.id} r={r} />)}</div>;
      return q ? <section key={r0.b} className="dgroup">{head}{items}</section>
        : <details key={r0.b} className="dgroup"><summary style={{ listStyle: "none", cursor: "pointer" }}>{head}</summary>{items}</details>;
    })}
  </>;
}

/* ---------- 27 office page: name, location and map first; services; reporting line ---------- */
export function Office() {
  const { id = "" } = useParams(), { S, set, demo } = useWF();
  const livePhotos = useLiveBuildingPhotos();
  const o = W.offices[id]; if (!o) return <Directory />;
  const pl = W.places[o.place];
  const photo = resolveBuildingPhoto(pl, livePhotos);
  const services = (o.services as string[] | undefined)?.filter((id) => processForMode(id, demo)) ?? [];
  return (
    <section className={`view${S.signed ? " has-tabs" : ""} office2`}><Bar title={o.name} back="/directory" backLabel="Directory" />
      <div className="scroll" style={{ top: 60 }}><div className="pad stack gap-20" style={{ paddingBottom: 28 }}>
        {photo && <div className="of-photo"><img src={photo.src} alt={pl.name} /><span>{pl.name}</span></div>}
        <header className="of-head">{!photo && <Silhouette shape={pl.shape} size={56} />}<div className="grow"><h1 className="h1">{o.name}</h1><p className="of-where"><I n="pin" /><span>{where(o)}</span></p></div></header>
        {o.note && <p className="note info"><I n="info" /><span>{o.note}</span></p>}
        <Link className="btn primary wide" to={`/map/place/${o.place}?office=${id}&from=office`}><I n="map" /> Show on map</Link>
        {services.length > 0 && <section className="stack gap-8"><h2 className="h2">Services</h2>{services.map((sid) => <ProcCard key={sid} id={sid} pr={W.processes[sid]} />)}</section>}
        {o.reportsTo && <section className="orgbox">
          <button className="org-head" type="button" aria-expanded={S.orgOpen} aria-controls="orgchain" onClick={() => set((d) => { d.orgOpen = !d.orgOpen; })}><span className="grow"><span className="h3">Office reporting structure</span><span className="small">Who the {o.name} reports to</span></span><I n="caret" cls="ico caret" /></button>
          <div className="org-body" id="orgchain" hidden={!S.orgOpen}><ol className="org-chain">{o.reportsTo.map((n: string, i: number, a: string[]) => <li key={n} className={i === a.length - 1 ? "here" : ""}>{n}</li>)}</ol>
            <Ext href={W.links.orgchart} label="View official chart" /></div></section>}
      </div></div>{S.signed && <Tabs on="Directory" />}</section>
  );
}

/* ---------- 27B, 28B, 28C process page: the order to remember, then the checklist ---------- */
const STEP_IC: Record<string, ReactNode> = {
  ticket: <><path d="M4 7h16v4a2 2 0 000 4v2H4v-2a2 2 0 000-4z" /><path d="M14 7v10" strokeDasharray="2 2" /></>,
  door: <><path d="M6 21V4h10v17" /><path d="M3 21h18M13 12h.01" /></>,
  pay: <><rect x="3" y="6" width="18" height="12" rx="2" /><circle cx="12" cy="12" r="2.5" /></>,
};
export function Process() {
  const { id = "" } = useParams(), [p] = useSearchParams(), { S, set, demo } = useWF();
  const pr = processForMode(id, demo);
  if (!pr) return <Unavailable title="University process" message="This process guide is unavailable." back="/directory?tab=processes" />;
  const o = W.offices[pr.office], done = procDone(S, id), reading = +(p.get("step") || 0), n = pr.steps.length, stops = procStops(pr), nextStep = nextOf(pr, done);
  const toggle = (k: number) => set((d) => { const a = d.procDone[id] = d.procDone[id] || []; const i = a.indexOf(k); if (i >= 0) a.splice(i, 1); else a.push(k); });
  const stepMap = (st: any, k: number) => `/map/place/${st.place}?${st.office ? `office=${st.office}&` : ""}from=process&pid=${id}&step=${k}&settled=1`;
  const goStep = (k: number) => document.getElementById(`step-${k}`)?.scrollIntoView({ behavior: "smooth", block: "center" });
  return (
    <section className={`view${S.signed ? " has-tabs" : ""} proc2`}><Bar title="Process" back={`/directory/office/${pr.office}`} backLabel={o.short || o.name} />
      <div className="scroll proc-scroll" style={{ top: 60 }}><div className="pad stack gap-20" style={{ paddingBottom: 28 }}>
        <header className="stack gap-8"><h1 className="h1">{pr.title}</h1>
          {pr.order ? <p className="of-where"><I n="pin" /><span>{o.name}, {where(o)}</span></p> : <p className="body">{pr.intro}</p>}
          {pr.sample && <p className="sample-note"><I n="info" /><span>Sample steps for the prototype. Confirm the order with {o.short || o.name}.</span></p>}</header>
        <section className="progress-card"><div className="row" style={{ justifyContent: "space-between" }}><p className="h3">{done.length === n ? "All steps done" : `${done.length} of ${n} steps done`}</p>{nextStep && <button className="nc-link" type="button" onClick={() => goStep(nextStep)}>Next: step {nextStep}</button>}</div>
          <ProgressBar done={done.length} total={n} label={`${done.length} of ${n} steps done`} /></section>
        {pr.order ? (
          <section className="order" aria-label="Start online. On campus, visit Registrar, then Cashier, then Registrar.">
            <p className="order-line">Start online. On campus, visit Registrar → Cashier → Registrar.</p>
            <ol className="order-path">{pr.order.map(([l, k]: string[], i: number) => <li key={i} className={i === 0 ? "online" : ""}><span className="op-ic"><svg className="ico" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{STEP_IC[k]}</svg></span><span>{l}</span></li>)}</ol></section>
        ) : (
          <section className="walk"><div className="row" style={{ justifyContent: "space-between", alignItems: "baseline" }}><h2 className="h2">Buildings to walk to</h2><span className="small">{stops.length} stops</span></div>
            <ol className="walk-list">{stops.map((stp, i) => { const pl = W.places[stp.place], stt = stopState(stp, done, nextStep);
              return <li key={i} className={`walk-stop ${stt}`}><span className="ws-n">{stt === "done" ? <I n="check" /> : i + 1}</span><Silhouette shape={pl.shape} size={34} />
                <span className="grow"><span className="h3">{pl.name}</span><span className="small">{stp.offices.length ? [...new Set(stp.offices)].map(shortOf).join(", ") + " · " : ""}step{stp.steps.length > 1 ? "s" : ""} {stp.steps.join(" and ")}</span></span>
                {stt === "now" && <span className="pill gold">Next stop</span>}</li>; })}</ol>
            <Link className="btn primary wide" to={`/map/stops?pid=${id}`}><I n="map" /> Show all stops on map</Link></section>
        )}
        <section><h2 className="h2" style={{ marginBottom: 10 }}>Checklist</h2><ol className="steps">{pr.steps.map((st: any, i: number) => { const k = i + 1, isDone = done.includes(k), pl = st.place && W.places[st.place];
          return (
            <li key={k} className={`step${isDone ? " done" : ""}${reading === k ? " reading" : ""}${k === nextStep ? " next" : ""}`} id={`step-${k}`}>
              <button className="step-n" type="button" aria-pressed={isDone} aria-label={`Mark step ${k} ${isDone ? "not done" : "done"}`} onClick={() => toggle(k)}><span>{k}</span><I n="check" /></button>
              <div className="step-body"><h3 className="h3">{st.title}{st.optional && <> <span className="tag sm">If needed</span></>}</h3>
                {pl && !pr.order && <p className="step-where"><Silhouette shape={pl.shape} size={18} /><span>{st.office ? `${shortOf(st.office)}, ` : ""}{pl.name}</span></p>}
                <p className="body">{st.body}</p>
                {st.fields && <ul className="step-fields">{st.fields.map((f: string) => <li key={f}>{f}</li>)}</ul>}
                {st.action === "ticketon" && <Ext href={W.links.ticketon} label="Open WVSU Ticketon" cls="btn primary step-btn" />}
                {st.action === "map" && <Link className="btn outline step-btn" to={stepMap(st, k)}><I n="map" /> Show Registrar on map</Link>}
                {pl && !st.action && !pr.order && <Link className="link step-link" to={stepMap(st, k)}><I n="map" /> Show on map</Link>}
              </div></li>);
        })}</ol></section>
        {pr.order && <><Ext href={W.links.charter} label="View official requirements" cls="btn ghost wide" />
          <p className="small" style={{ textAlign: "center" }}>Fees and processing times are in the official requirements (WVSU Citizen’s Charter).</p></>}
      </div></div>{S.signed && <Tabs on="Directory" />}</section>
  );
}

/* ---------- 31–32 Ask WayFinder: a sheet over the screen you were on ---------- */
export function AskSheet({ answer = false, under }: { answer?: boolean; under: ReactNode }) {
  const { S, set } = useWF(), nav = useNavigate(), loc = useLocation();
  const back = (loc.state as { back?: string } | null)?.back || "/home";
  const ask = (q: string) => { set((d) => { d.ask.push(q); }); nav("/ask/answer", { state: { back } }); };
  const q = S.ask[S.ask.length - 1] || Q1, a = answer ? answerFor(S, q) : null;
  const submit = (e: FormEvent<HTMLFormElement>) => { e.preventDefault(); const v = String(new FormData(e.currentTarget).get("q") || "").trim(); if (v) ask(v); };
  return (
    <>
      {under}
      <Link className="scrim ask-scrim" to={back} aria-label="Close" />
      <div className="sheet ask-sheet" role="dialog" aria-modal="true" aria-label="Ask WayFinder">
        {!answer ? <>
          <div className="ask-head"><span className="ask-badge"><I n="ask" /></span><h2 className="h2" style={{ flex: 1 }}>Ask WayFinder</h2><Link className="icon-btn" to={back} aria-label="Close"><I n="x" /></Link></div>
          <p className="small" style={{ margin: "2px 0 14px" }}>Answers come from your saved schedule and the campus records.</p>
          <div className="ask-list">{[Q1, "Which rooms do I use on Monday?", "Where is the Registrar?"].map((x) => <button key={x} className="ask-q" onClick={() => ask(x)}><span>{x}</span><I n="arrow" /></button>)}</div>
          <form className="field ask-field" onSubmit={submit}><input name="q" placeholder="Ask where a class or office is" aria-label="Ask WayFinder" /><button className="icon-btn" type="submit" aria-label="Send"><I n="arrow" /></button></form>
        </> : <>
          <div className="ask-head"><Link className="back" to="/ask" state={{ back }}><I n="back" /><span>Questions</span></Link><span style={{ flex: 1 }} /><Link className="icon-btn" to={back} aria-label="Close"><I n="x" /></Link></div>
          <div className="stack gap-12">
            <p className="bubble me">{q}</p>
            <article className="answer stack gap-12">
              {a!.src && <p className="answer src"><Needle size={16} /> {a!.src}</p>}
              {a!.rich && <div className="tiles2" style={{ gridTemplateColumns: "1fr 1fr" }}><div className="vtile" style={{ padding: "12px 14px" }}><p className="label">Wednesday</p><p className="h2" style={{ marginTop: 6, fontSize: 18, whiteSpace: "nowrap" }}>{(a as any).time}</p></div><div className="vtile" style={{ padding: "12px 14px", background: "var(--gold-soft)", borderColor: "var(--gold-line)" }}><p className="label">Room</p><p className="room" style={{ marginTop: 4, fontSize: 28, whiteSpace: "nowrap" }}>{(a as any).room}</p></div></div>}
              <p className="body" style={{ whiteSpace: "pre-line" }}>{a!.text}</p>
              {a!.actions.map(([l, h, k]) => <Link key={l} className={`btn ${k} wide`} to={h} state={h.startsWith("/class") ? { from: "answer" } : undefined}>{k === "primary" && <I n="map" />}{l}</Link>)}
            </article>
            <Link className="link" to="/ask" state={{ back }} style={{ alignSelf: "center" }}>Ask something else</Link></div>
        </>}
      </div>
    </>
  );
}