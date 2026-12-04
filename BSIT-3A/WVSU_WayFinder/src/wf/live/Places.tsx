import { useCallback, useEffect, useRef, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { isLiveConfigured, liveBuildings, liveList, liveGetPlace, liveOffices, liveProcesses, liveSearchFaculty } from "../../lib/data/live";
import type { PlaceView } from "../../lib/types";
import { sanitizeHttpsUrl } from "../../lib/url";
import { I, asset, useWF, enc, W, bundledPlaceKeyByDbId, resolveBuildingPhoto } from "../core";
import { floorLabel, resolveRoom } from "../data/mapCatalog";
import { Silhouette } from "../screens/Map";
import { Bar, Tabs } from "../ui/chrome";
import LoadError from "../../components/LoadError";

const CACHE_TTL_MS = 60_000;
const liveCache = new Map<string, { data: unknown; fetchedAt: number }>();
const liveInflight = new Map<string, Promise<unknown>>();

function fetchCached<T>(key: string, fetcher: () => Promise<T>, force = false): Promise<T> {
  if (!force) {
    const existing = liveInflight.get(key) as Promise<T> | undefined;
    if (existing) return existing;
  }
  const req = fetcher().then(
    (data) => {
      if (isLiveConfigured) liveCache.set(key, { data, fetchedAt: Date.now() });
      liveInflight.delete(key);
      return data;
    },
    (err) => {
      liveInflight.delete(key);
      throw err;
    },
  );
  liveInflight.set(key, req);
  return req;
}

export function prefetchLiveOffices() {
  if (!isLiveConfigured) return;
  const warm = <T,>(key: string, fetcher: () => Promise<T>) => {
    const entry = liveCache.get(key);
    if (!entry || Date.now() - entry.fetchedAt > CACHE_TTL_MS) {
      void fetchCached(key, fetcher).catch(() => undefined);
    }
  };
  warm("published-offices", liveOffices);
  warm("published-buildings", liveBuildings);
  warm("published-process-guides", () => liveProcesses(""));
  warm("faculty:", () => liveSearchFaculty("").then((data) => ({ data, mode: "live" as const })));
}

export function useLiveResource<T>(key: string, fetcher: () => Promise<T>, enabled = true) {
  const cached = enabled && isLiveConfigured ? (liveCache.get(key) as { data: T; fetchedAt: number } | undefined) : undefined;
  const [state, setState] = useState<{ status: "loading" | "done" | "error"; data?: T }>(() =>
    cached ? { status: "done", data: cached.data } : { status: "loading" },
  );
  const fetcherRef = useRef(fetcher);
  fetcherRef.current = fetcher;
  const hasDataRef = useRef(Boolean(cached));
  hasDataRef.current = state.status === "done";

  const load = useCallback((force: boolean) => {
    if (!enabled) return () => {};
    let active = true;
    if (!hasDataRef.current) setState({ status: "loading" });
    fetchCached(key, () => fetcherRef.current(), force).then(
      (data) => {
        if (active) setState({ status: "done", data });
      },
      () => {
        if (active && !hasDataRef.current) setState({ status: "error" });
      },
    );
    return () => {
      active = false;
    };
  }, [key, enabled]);

  useEffect(() => {
    if (!enabled) return;
    const entry = isLiveConfigured ? liveCache.get(key) : undefined;
    if (entry && Date.now() - entry.fetchedAt <= CACHE_TTL_MS) {
      setState({ status: "done", data: entry.data as T });
      return;
    }
    return load(false);
  }, [key, load, enabled]);

  const reload = useCallback(() => {
    void load(true);
  }, [load]);

  return { ...state, reload };
}

// Revalidate when a student returns after an administrator has updated records.
export function useRefreshOnFocus(reload: () => void) {
  useEffect(() => {
    window.addEventListener("focus", reload);
    return () => window.removeEventListener("focus", reload);
  }, [reload]);
}
export function LivePlaces({ kind, query }: { kind: string; query: string }) {
  if (kind === "office") return <LiveOffices query={query} />;
  return <LiveBuildingsAndRooms kind={kind} query={query} />;
}

/** Published offices grouped by building, like the Rooms tab and the Flutter Directory. Services come from the guides that send students to each office. */
const SERVICE_PREVIEW = 3;
export function LiveOffices({ query }: { query: string }) {
  const offices = useLiveResource("published-offices", liveOffices);
  const guides = useLiveResource("published-process-guides", () => liveProcesses(""));
  useRefreshOnFocus(offices.reload);
  if (offices.status === "loading") return <p role="status">Loading published campus records…</p>;
  if (offices.status === "error" || !offices.data) return <LoadError what="campus records" onRetry={offices.reload} />;

  // Office ID -> the published guides whose steps are carried out there.
  const servicesByOffice = new Map<string, string[]>();
  if (guides.status === "done" && guides.data) {
    for (const guide of guides.data) {
      if (guide.isDemo) continue;
      for (const step of guide.steps) {
        if (!step.officePlaceId) continue;
        const list = servicesByOffice.get(step.officePlaceId) ?? [];
        if (!list.includes(guide.name)) list.push(guide.name);
        servicesByOffice.set(step.officePlaceId, list);
      }
    }
  }

  const needle = query.trim().toLowerCase();
  const rows = offices.data.filter(({ place, parent }) => place.kind === "office" && (!needle || [
    place.name, place.shortName, place.description, parent?.name, ...(servicesByOffice.get(place.id) ?? []),
  ].some((v) => v?.toLowerCase().includes(needle))));

  const groups = new Map<string, { name: string; buildingId?: string; items: PlaceView[] }>();
  for (const row of rows) {
    const key = row.parent?.id ?? "unassigned";
    const group = groups.get(key) ?? { name: row.parent?.name ?? "Office location not recorded", buildingId: row.parent?.id, items: [] };
    group.items.push(row);
    groups.set(key, group);
  }
  const ordered = [...groups.values()].sort((a, b) => a.name.localeCompare(b.name));
  const byFloorThenName = (a: PlaceView, b: PlaceView) => (a.place.floor ?? 99) - (b.place.floor ?? 99) || a.place.name.localeCompare(b.place.name);

  return <div className="stack gap-12">
    <div className="row"><p className="small">{rows.length} published {rows.length === 1 ? "office" : "offices"} in {ordered.length} {ordered.length === 1 ? "building" : "buildings"}</p><button className="btn sm outline" onClick={offices.reload}>Refresh</button></div>
    {!rows.length && <div className="card"><h2 className="h3">No matching offices</h2><p>Try another search. Only published campus records appear here.</p></div>}
    {ordered.map((group) => {
      const mappedKey = group.buildingId ? bundledPlaceKeyByDbId(group.buildingId) : undefined;
      const mapped = mappedKey ? W.places[mappedKey] : undefined;
      const floors = [...new Set(group.items.map(({ place }) => place.floor).filter((f): f is number => f != null))].sort((a, b) => a - b);
      const head = <header className="dg-head">{mapped?.shape ? <Silhouette shape={mapped.shape} /> : <span className="proc-ic"><I n="pin" /></span>}<div className="grow"><h2 className="h3">{group.name}</h2><p className="small">{group.items.length} office{group.items.length > 1 ? "s" : ""}{floors.length ? `, floor${floors.length > 1 ? "s" : ""} ${floors.join(" and ")}` : ""}</p></div>{!needle && <I n="caret" cls="ico caret" />}</header>;
      const items = <div className="dg-list">{[...group.items].sort(byFloorThenName).map(({ place }) => {
        const services = servicesByOffice.get(place.id) ?? [];
        const shown = services.slice(0, SERVICE_PREVIEW), more = services.length - shown.length;
        return <Link key={place.id} className="item office-row" to={`/directory/place/${enc(place.id)}`}>
          <span className="grow">
            <span className="h3">{place.name}</span>
            <span className="small">{place.floor != null ? `Floor ${place.floor}` : "Floor not recorded"}{place.shortName ? ` · ${place.shortName}` : ""}</span>
            {shown.length > 0 && <span className="small">Services: {shown.join(" · ")}{more > 0 ? ` · +${more} more` : ""}</span>}
          </span>
          <I n="chev" cls="ico chev" />
        </Link>;
      })}</div>;
      return needle ? <section key={group.buildingId ?? "unassigned"} className="dgroup">{head}{items}</section>
        : <details key={group.buildingId ?? "unassigned"} className="dgroup"><summary style={{ listStyle: "none", cursor: "pointer" }}>{head}</summary>{items}</details>;
    })}
  </div>;
}

function LiveBuildingsAndRooms({ kind, query }: { kind: string; query: string }) {
  const useSlimBuildings = kind === "building" && isLiveConfigured;
  const result = useLiveResource(useSlimBuildings ? "published-buildings" : "published-directory", useSlimBuildings ? liveBuildings : liveList);
  useRefreshOnFocus(result.reload);
  if (result.status === "loading") return <p role="status">Loading published campus records…</p>;
  if (result.status === "error" || !result.data) return <LoadError what="campus records" onRetry={result.reload} />;
  const needle = query.trim().toLowerCase();
  const rows = result.data.filter(({place, parent}) => place.kind === kind && (!needle || [place.name, place.shortName, place.roomCode, place.description, parent?.name].some(v => v?.toLowerCase().includes(needle))));
  return <div className="stack gap-12">
    <div className="row"><p className="small">{rows.length} published records</p><button className="btn sm outline" onClick={result.reload}>Refresh</button></div>
    {!rows.length && <div className="card"><h2 className="h3">No matching records</h2><p>Try another search. Only published campus records appear here.</p></div>}
    {kind === "building" && rows.length > 0 ? (
      <div className="bgrid">
        {rows.map(({ place }) => {
          const mappedKey = bundledPlaceKeyByDbId(place.id);
          const mapped = mappedKey ? W.places[mappedKey] : undefined;
          const fallback = mapped ? resolveBuildingPhoto(mapped, {}) : null;
          const liveSrc = sanitizeHttpsUrl(place.photoUrl);
          const src = liveSrc ?? fallback?.src;
          return (
            <Link className={`bcard${src ? " has-photo" : ""}`} key={place.id} to={`/directory/place/${enc(place.id)}`}>
              {src ? (
                <span className="bc-img">
                  <img
                    src={src}
                    alt=""
                    loading="lazy"
                    style={!liveSrc && fallback?.focus ? { objectPosition: fallback.focus } : undefined}
                    onError={(e) => {
                      if (liveSrc && fallback?.src && e.currentTarget.src !== new URL(fallback.src, window.location.origin).href) {
                        e.currentTarget.src = fallback.src;
                      }
                    }}
                  />
                </span>
              ) : (
                <span className="bc-img empty">
                  {mapped?.shape && <Silhouette shape={mapped.shape} size={46} />}
                  <span>No photo yet</span>
                </span>
              )}
              <span className="bc-body">
                <span className="h3">{place.name}</span>
                <span className="bc-tags">
                  {place.shortName && <span className="tag">{place.shortName}</span>}
                  {(mapped?.blueprints || []).length || mapped?.plans ? <span className="tag">Floor plan</span> : mapped?.shape ? <span className="tag off">Outline only</span> : null}
                </span>
              </span>
            </Link>
          );
        })}
      </div>
    ) : (
      rows.map(({place, parent}) => <Link className="item card" key={place.id} to={`/directory/place/${enc(place.id)}`}>
        <span className="grow"><span className="h3">{place.name}</span><span className="small">{[place.shortName, place.roomCode, parent?.name, place.floor != null ? `Floor ${place.floor}` : null].filter(Boolean).join(" · ")}</span></span>
      </Link>)
    )}
  </div>;
}
/**
 * A live office: its name and building, the gold box on its floor plan, and the choice to go there. The box comes from
 * the same catalogued room the map highlights, so it appears only when that office is placed on a plan.
 */
function LiveOfficeCard({ view }: { view: PlaceView }) {
  const { place, parent } = view;
  const buildingKey = bundledPlaceKeyByDbId(parent?.id);
  const building = buildingKey ? W.places[buildingKey] : undefined;
  const room = building ? resolveRoom(building, place.id) : null;
  const plan = room?.rect && building?.plans?.[room.planFloor] ? building.plans[room.planFloor] : null;
  const floor = place.floor ?? room?.floor ?? null;
  const where = [parent?.name, floorLabel(floor)].filter(Boolean).join(" · ");
  return <>
    <article className="card stack gap-12">
      <span className="tag">Office</span>
      <h1>{place.name}</h1>
      <p className="small">{where}</p>
      {place.description && <p>{place.description}</p>}
      {place.roomCode && <p className="small">Room {place.roomCode}</p>}
    </article>
    {building && room?.rect && plan ? <>
      <article className="card stack gap-12" aria-label="Where it is">
        <p className="h3">Where it is</p>
        <div className="plan">
          <img src={asset(plan.src)} alt={`${building.name}, ${floorLabel(room.planFloor)} plan`} width={plan.w} height={plan.h} />
          <span
            className="hl"
            role="img"
            aria-label={`${place.name} location`}
            style={{ left: `${room.rect[0] * 100}%`, top: `${room.rect[1] * 100}%`, width: `${room.rect[2] * 100}%`, height: `${room.rect[3] * 100}%` }}
          />
        </div>
      </article>
      <article className="card stack gap-12" aria-label="Go there">
        <p className="h2">Do you want to go to this place?</p>
        <p className="small">Get directions from where you are to {place.name} in {building.name}.</p>
        <div className="row" style={{ flexWrap: "wrap", gap: 8 }}>
          <Link className="btn primary" to={`/map/start?for=${enc(buildingKey!)}&room=${enc(place.id)}`}><I n="route" /> Yes, take me there</Link>
          <Link className="btn ghost" to={`/map/place/${enc(buildingKey!)}?room=${enc(place.id)}&settled=1`}><I n="map" /> Show on map</Link>
          <Link className="btn ghost" to="/directory?tab=offices">Not now</Link>
        </div>
      </article>
    </> : <article className="card stack gap-12">
      <p className="h3">Map placement is not available yet</p>
      <p className="small">This office is not marked on a floor plan, so there is no route to it yet.</p>
      {buildingKey && <Link className="btn ghost" to={`/map/place/${enc(buildingKey)}`}>View building on map</Link>}
    </article>}
  </>;
}

export function LivePlaceDetail() {
  const { id = "" } = useParams();
  const { S } = useWF();
  const result = useLiveResource(`place:${id}`, () => liveGetPlace(id));
  useRefreshOnFocus(result.reload);
  const view = result.status === "done" ? (result.data ?? null) : null;
  const mapId = view && bundledPlaceKeyByDbId(view.place.kind === "building" || view.place.kind === "landmark" ? id : view.parent?.id);
  const fallbackPhoto = mapId ? resolveBuildingPhoto(W.places[mapId], {}) : null;
  const livePhoto = view ? (sanitizeHttpsUrl(view.place.photoUrl) ?? sanitizeHttpsUrl(view.parent?.photoUrl)) : undefined;
  const photoSrc = livePhoto ?? fallbackPhoto?.src;
  return <section className={`view${S.signed ? " has-tabs" : ""}`}>
    <Bar title="Campus location" back="/directory" backLabel="Directory" />
    <div className="scroll" style={{top:60}}><div className="pad stack gap-12">
      {result.status === "loading" && <p role="status">Loading location…</p>}
      {result.status === "error" && <LoadError what="this location" onRetry={result.reload} />}
      {result.status === "done" && !view && <p>This location is no longer published.</p>}
      {view && view.place.kind === "office" && <LiveOfficeCard view={view} />}
      {view && view.place.kind !== "office" && <article className="card stack gap-12"><span className="tag">Published {view.place.kind}</span><h1>{view.place.name}</h1>
        {photoSrc && <img src={photoSrc} alt={view.place.name} style={{width:"100%",maxHeight:320,objectFit:"cover",borderRadius:20}} onError={(e) => { if (livePhoto && fallbackPhoto?.src && e.currentTarget.src !== new URL(fallbackPhoto.src, window.location.origin).href) e.currentTarget.src = fallbackPhoto.src; }} />}
        <p>{view.place.description || "No description provided."}</p>
        {view.parent && <p>{view.parent.name}</p>}
        {view.place.floor != null && <p>Floor {view.place.floor}</p>}
        {view.place.roomCode && <p>Room {view.place.roomCode}</p>}
        {mapId ? <Link className="btn" to={`/map/place/${enc(mapId)}`}>View building on map</Link> : <p className="small">Map placement is not available for this location yet.</p>}
      </article>}
    </div></div>{S.signed && <Tabs on="Directory" />}
  </section>;
}
