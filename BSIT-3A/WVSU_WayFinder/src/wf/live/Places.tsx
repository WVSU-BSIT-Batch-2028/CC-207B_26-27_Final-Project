import { useEffect } from "react";
import { Link, useParams } from "react-router-dom";
import { liveList, liveGetPlace } from "../../lib/data/live";
import { useAsync } from "../../lib/usePlaces";
import { useWF, enc, W } from "../core";
import { Bar, Tabs } from "../ui/chrome";
import LoadError from "../../components/LoadError";

// Revalidate when a student returns after an administrator has updated records.
export function useRefreshOnFocus(reload: () => void) {
  useEffect(() => {
    window.addEventListener("focus", reload);
    return () => window.removeEventListener("focus", reload);
  }, [reload]);
}
export function LivePlaces({ kind, query }: { kind: string; query: string }) {
  const result = useAsync("published-directory", async () => ({ data: await liveList(), mode: "live" }));
  useRefreshOnFocus(result.reload);
  if (result.state === "loading") return <p role="status">Loading published campus records…</p>;
  if (result.state === "error") return <LoadError what="campus records" onRetry={result.reload} />;
  const needle = query.trim().toLowerCase();
  const rows = result.result.data.filter(({place, parent}) => place.kind === kind && (!needle || [place.name, place.shortName, place.roomCode, place.description, parent?.name].some(v => v?.toLowerCase().includes(needle))));
  return <div className="stack gap-12">
    <div className="row"><p className="small">{rows.length} published records</p><button className="btn sm outline" onClick={result.reload}>Refresh</button></div>
    {!rows.length && <div className="card"><h2 className="h3">No matching records</h2><p>Try another search. Only published campus records appear here.</p></div>}
    {rows.map(({place, parent}) => <Link className="item card" key={place.id} to={`/directory/place/${enc(place.id)}`}>
      <span className="grow"><span className="h3">{place.name}</span><span className="small">{[place.shortName, place.roomCode, parent?.name, place.floor != null ? `Floor ${place.floor}` : null].filter(Boolean).join(" · ")}</span></span>
    </Link>)}
  </div>;
}
export function LivePlaceDetail() {
  const { id = "" } = useParams();
  const { S } = useWF();
  const result = useAsync(id, async () => ({ data: await liveGetPlace(id), mode: "live" }));
  useRefreshOnFocus(result.reload);
  const view = result.state === "done" ? result.result.data : null;
  const mapId = view && Object.keys(W.places).find(key => W.places[key].dbId === (view.place.kind === "building" || view.place.kind === "landmark" ? id : view.parent?.id));
  return <section className={`view${S.signed ? " has-tabs" : ""}`}>
    <Bar title="Campus location" back="/directory" backLabel="Directory" />
    <div className="scroll" style={{top:60}}><div className="pad stack gap-12">
      {result.state === "loading" && <p role="status">Loading location…</p>}
      {result.state === "error" && <LoadError what="this location" onRetry={result.reload} />}
      {result.state === "done" && !view && <p>This location is no longer published.</p>}
      {view && <article className="card stack gap-12"><span className="tag">Published {view.place.kind}</span><h1>{view.place.name}</h1>
        {view.place.photoUrl && <img src={view.place.photoUrl} alt={view.place.name} style={{width:"100%",maxHeight:320,objectFit:"cover",borderRadius:20}} />}
        <p>{view.place.description || "No description provided."}</p>
        {view.parent && <p>{view.parent.name}</p>}
        {view.place.floor != null && <p>Floor {view.place.floor}</p>}
        {view.place.roomCode && <p>Room {view.place.roomCode}</p>}
        {mapId ? <Link className="btn" to={`/map/place/${enc(mapId)}`}>View building on map</Link> : <p className="small">Map placement is not available for this location yet.</p>}
      </article>}
    </div></div>{S.signed && <Tabs on="Directory" />}
  </section>;
}
