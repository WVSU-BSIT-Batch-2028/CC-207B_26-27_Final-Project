/* Live Processes tab, matching the Flutter app: a header with the guide count and refresh, category filters,
   guides grouped by category, the featured Activity Design route card, and the empty states. */
import { useState } from "react";
import { Link } from "react-router-dom";
import { I, W, enc, useWF, type State } from "../core";
import { isLiveConfigured } from "../../lib/data/live";
import { useLiveResource } from "../live/Places";
import LoadError from "../../components/LoadError";
import { isCampusId } from "../../../supabase/functions/ai-guide/logic";
import type { ProcessGuide } from "../../lib/types";

/** The buildings a process sends you to, in walking order (consecutive steps in one building share a stop). */
export function procStops(pr: any) {
  const out: { place: string; steps: number[]; offices: string[] }[] = [];
  pr.steps.forEach((st: any, i: number) => { if (!st.place) return; const last = out[out.length - 1];
    if (last && last.place === st.place) last.steps.push(i + 1); else out.push({ place: st.place, steps: [i + 1], offices: [] });
    if (st.office) out[out.length - 1].offices.push(st.office); });
  return out;
}
export const ProgressBar = ({ done, total, label }: { done: number; total: number; label: string }) => (
  <div className="pbar" role="progressbar" aria-valuemin={0} aria-valuemax={total} aria-valuenow={done} aria-label={label}><span style={{ width: `${(done / total * 100).toFixed(1)}%` }} /></div>
);

/** Flutter's processCategory: the same rules decide which group a guide belongs to. */
export function processCategory(guide: ProcessGuide) {
  const name = `${guide.id} ${guide.name}`.toLowerCase();
  if (/scholar|subsidy|financial|grant|tes\b/.test(name)) return "Scholarships & assistance";
  if (/organization|activity|accreditation|permit/.test(name)) return "Student activities";
  if (/dormitory|housing|health|counsel/.test(name)) return "Student services";
  return "Academic requests";
}
const CATEGORIES = ["Student activities", "Academic requests", "Scholarships & assistance", "Student services"] as const;
const CATEGORY_ICON: Record<string, string> = {
  "Student activities": "groups", "Academic requests": "doc", "Scholarships & assistance": "school", "Student services": "support",
};

const matchesGuide = (guide: ProcessGuide, q: string) => [guide.name, guide.summary, guide.beforeYouStart,
  ...guide.requirements.map(r => r.text), ...guide.steps.flatMap(step => [step.title, step.action])]
  .filter(Boolean).join(" ").toLowerCase().includes(q);

/** The Activity Design guide, shown as a featured gradient card (Flutter _FeaturedActivityCard). */
export function FeaturedActivityCard({ pr, S }: { pr: any; S: State }) {
  const done = (S.procDone.activity || []).length, n = pr.steps.length, stops = procStops(pr);
  return (
    <Link className="feat-activity" to="/directory/process/activity" aria-label={`${pr.title}, step-by-step campus route`}>
      <span className="fa-kicker"><I n="route" /> Step-by-step campus route</span>
      <span className="fa-title">{pr.title}</span>
      <span className="fa-intro">{pr.intro}</span>
      <span className="fa-route"><I n="pin" /> {stops.map((x) => W.places[x.place].name).join(" → ")}</span>
      <span className="fa-pills">
        <span className="pill gold">{n} steps</span>
        <span className="pill gold">{stops.length} building stops</span>
        {done > 0 && <span className="pill ok">{done} of {n} done</span>}
      </span>
    </Link>
  );
}

function PublishedGuideCard({ guide, done, icon }: { guide: ProcessGuide; done: number; icon: string }) {
  const n = guide.steps.length;
  return (
    <Link className="pl-card" to={`/directory/process/${enc(guide.id)}?verified=1`}>
      <span className="pl-card-ic"><I n={icon} /></span>
      <span className="grow">
        <span className="h3">{guide.name}</span>
        {guide.summary && <span className="small pl-clamp">{guide.summary}</span>}
        {done > 0 && n > 0 && (
          <span className="pl-prog"><ProgressBar done={done} total={n} label={`${done} of ${n} steps done`} /><span className="pl-done">{done} of {n} done</span></span>
        )}
        <span className="pl-tags">
          <span className="tag">{n} steps</span>
          {!!guide.documents?.length && <span className="tag gold">{guide.documents.length} {guide.documents.length === 1 ? "template" : "templates"}</span>}
        </span>
      </span>
      <I n="chev" cls="ico chev" />
    </Link>
  );
}

export function LiveProcessesTab({ query, onShowAll }: { query: string; onShowAll: () => void }) {
  const { S, services: { processes } } = useWF();
  const [category, setCategory] = useState<string | null>(null);
  const list = useLiveResource(
    isLiveConfigured ? "published-process-guides" : "live-process-guides",
    async () => (await processes!.search("")).data,
    Boolean(processes),
  );
  const needle = query.trim().toLowerCase();
  const activityCard = W.processes.activity as any;
  const activityMatches = Boolean(activityCard) && (!needle || [activityCard.title, activityCard.intro, ...(activityCard.keywords || [])].join(" ").toLowerCase().includes(needle));
  if (!processes) return (
    <div className="pl stack gap-12">
      {activityMatches && <FeaturedActivityCard pr={activityCard} S={S} />}
      <p className="small">Connect to Live Mode to browse verified processes.</p>
    </div>
  );
  if (list.status === "loading") return <p role="status">Loading process guides…</p>;
  if (list.status === "error" || !list.data) return <LoadError what="process guides" onRetry={list.reload} />;

  const all = list.data.filter(guide => !guide.isDemo && isCampusId(guide.id));
  const activity = activityCard;
  const featured = activityMatches;
  const matches = all.filter(guide => !needle || matchesGuide(guide, needle))
    .sort((a, b) => a.name.toLowerCase().localeCompare(b.name.toLowerCase()));
  const visible = matches.filter(guide => category === null || processCategory(guide) === category);
  const showFeatured = featured && (category === null || category === "Student activities");
  const total = all.length + (activity ? 1 : 0);
  const countOf = (c: string | null) => c === null ? total
    : all.filter(guide => processCategory(guide) === c).length + (activity && c === "Student activities" ? 1 : 0);
  const activeCategories = CATEGORIES.filter(c => countOf(c) > 0);
  const groups = CATEGORIES.filter(c => (showFeatured && c === "Student activities") || visible.some(guide => processCategory(guide) === c));

  return (
    <div className="pl stack gap-12">
      <div className="pl-head">
        <h2 className="h2 grow">Process guides</h2>
        <span className="pill">{total} guides</span>
        <button type="button" className="icon-btn" aria-label="Refresh process guides" onClick={list.reload}><I n="refresh" /></button>
      </div>
      <p className="small">Requirements, official WVSU forms, and building stops in one place.</p>
      <div className="chips pl-chips" role="group" aria-label="Filter process guides by category">
        {[null, ...activeCategories].map(c => (
          <button key={c ?? "all"} type="button" className="chip" aria-pressed={category === c} onClick={() => setCategory(c)}>
            <I n={c === null ? "list" : CATEGORY_ICON[c]} cls="ico" />{c ?? "All guides"}<span className="pl-count">{countOf(c)}</span>
          </button>
        ))}
      </div>

      {total === 0 ? (
        <div className="card empty"><p className="muted">No published process guides yet.</p></div>
      ) : !showFeatured && visible.length === 0 ? (
        <div className="card stack gap-8">
          <p className="h3">No matching guides</p>
          <p className="small">Try a shorter search or choose All guides.</p>
          <div><button type="button" className="btn sm outline" onClick={() => { setCategory(null); onShowAll(); }}>Show all guides</button></div>
        </div>
      ) : groups.map(group => {
        const guides = visible.filter(guide => processCategory(guide) === group);
        const count = guides.length + (group === "Student activities" && showFeatured ? 1 : 0);
        return (
          <section key={group} className="pl-group">
            <h3 className="pl-group-title"><span className="pl-group-ic"><I n={CATEGORY_ICON[group]} /></span>{group} ({count})</h3>
            {group === "Student activities" && showFeatured && <FeaturedActivityCard pr={activity} S={S} />}
            {guides.map(guide => (
              <PublishedGuideCard key={guide.id} guide={guide} done={(S.procDone[guide.id] || []).length} icon={CATEGORY_ICON[group]} />
            ))}
          </section>
        );
      })}

      <p className="note info"><I n="info" /><span>Choose a guide to check what to prepare and follow the steps. Confirm current deadlines and fees with the responsible office.</span></p>
    </div>
  );
}
