import { useEffect, useMemo, useState } from "react";
import { useAdminData, kindLabels } from "../AdminData";
import type { AdminPlaceKind } from "../AdminData";
import type { AdminPlace } from "../AdminData";
import PlaceFormDrawer from "../components/PlaceFormDrawer";
import AdminPlaceDeleteDialog from "../components/AdminPlaceDeleteDialog";
import AdminPlaceTable from "../components/AdminPlaceTable";
import AdminIcon from "../components/AdminIcon";

export default function CategoryPage({
  kind,
  description,
}: {
  kind: AdminPlaceKind;
  description: string;
}) {
  const { places } = useAdminData();
  const [parent, setParent] = useState("");
  const [floor, setFloor] = useState("");
  const [sort, setSort] = useState("az");
  useEffect(() => { setQuery(""); setStatus("all"); setParent(""); setFloor(""); setSort("az"); }, [kind]);
  const [status, setStatus] = useState("all");
  const [query, setQuery] = useState("");
  const [editing, setEditing] = useState<AdminPlace | null>(null);
  const [adding, setAdding] = useState(false);
  const [pendingDelete, setPendingDelete] = useState<AdminPlace | null>(null);
  const [notice, setNotice] = useState("");
  const categoryPlaces = places.filter(place => place.kind === kind);
  function buildingFor(place: AdminPlace): string | undefined {
    const seen = new Set<string>();
    let current: AdminPlace | undefined = place;
    while (current && !seen.has(current.id)) {
      if (current.kind === "building") return current.id;
      seen.add(current.id);
      current = places.find(item => item.id === current?.parentId);
    }
    return undefined;
  }
  const buildings = places.filter(place => place.kind === "building").sort((a,b) => a.name.localeCompare(b.name));
  const floors = [...new Set(categoryPlaces.filter(place => !parent || buildingFor(place) === parent).map(place => place.floor).filter(value => value != null))].sort((a,b) => a! - b!);
  const records = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return places.filter((place) => place.kind === kind && (!parent || (parent === "unassigned" ? !buildingFor(place) : buildingFor(place) === parent)) && (!floor || (floor === "missing" ? place.floor == null : String(place.floor) === floor)) && (status === "all" || place.status === status) && (!needle || [
      place.name, place.shortName, place.roomCode, place.description, place.id, places.find(parent => parent.id === place.parentId)?.name,
    ].some((value) => value?.toLowerCase().includes(needle)))).sort((a,b) => sort === "updated" ? (b.updatedAtToken || "").localeCompare(a.updatedAtToken || "") : (sort === "za" ? -1 : 1) * a.name.localeCompare(b.name));
  }, [places, kind, query, status, parent, floor, sort]);

  return (
    <>
      <div className="admin-page-heading">
        <div>
          <h1>{kindLabels[kind]}s</h1>
          <p>{description}</p>
        </div>
        <button type="button" className="admin-button admin-button-primary" onClick={() => setAdding(true)}>
          <AdminIcon name="plus" size={19} /> Add {kind}
        </button>
      </div>

      <div className="admin-category-toolbar">
        <label className="admin-directory-search">
          <AdminIcon name="search" size={19} />
          <input type="search" aria-label={`Search ${kindLabels[kind].toLowerCase()}s`} value={query} onChange={(event) => setQuery(event.target.value)} placeholder={`Search ${kindLabels[kind].toLowerCase()}s`} />
        </label>
        <label>Status <select value={status} onChange={e => setStatus(e.target.value)}><option value="all">All statuses</option><option value="verified">Published</option><option value="unverified">Needs review</option><option value="archived">Archived</option><option value="demo">Sample</option></select></label>
        {kind !== "building" && <label>Building<select value={parent} onChange={e => { setParent(e.target.value); setFloor(""); }}><option value="">All buildings</option><option value="unassigned">No building assigned</option>{buildings.map(b => <option key={b.id} value={b.id}>{b.name}</option>)}</select></label>}
        {(kind === "room" || kind === "office") && <label>Floor<select value={floor} onChange={e => setFloor(e.target.value)}><option value="">All floors</option><option value="missing">Not recorded</option>{floors.map(value => <option key={value} value={value}>Floor {value}</option>)}</select></label>}
        <label>Sort<select value={sort} onChange={e => setSort(e.target.value)}><option value="az">Name A–Z</option><option value="za">Name Z–A</option><option value="updated">Recently updated</option></select></label>
        <button type="button" className="admin-button admin-button-outline" onClick={() => { setQuery(""); setStatus("all"); setParent(""); setFloor(""); setSort("az"); }}>Clear filters</button>
        <span className="admin-result-count" role="status"><strong>{records.length}</strong> of {categoryPlaces.length} records</span>
      </div>

      {notice && (
        <div className="admin-success-notice" role="status">
          <span><AdminIcon name="check" size={17} /> {notice}</span>
          <button type="button" className="admin-close-button" onClick={() => setNotice("")} aria-label="Dismiss notification">
            <AdminIcon name="close" size={16} />
          </button>
        </div>
      )}

      <section className="admin-panel admin-table-panel">
        <AdminPlaceTable places={records} allPlaces={places} onEdit={setEditing} onDelete={setPendingDelete} />
      </section>

      {(adding || editing) && (
        <PlaceFormDrawer initialKind={kind} place={editing} onClose={() => { setAdding(false); setEditing(null); }} />
      )}

      {pendingDelete && (
        <AdminPlaceDeleteDialog
          place={pendingDelete}
          onClose={() => setPendingDelete(null)}
          onDeleted={(deleted) => {
            if (editing?.id === deleted.id) setEditing(null);
            setPendingDelete(null);
            setNotice(`Removed ${deleted.name} from the directory.`);
          }}
        />
      )}
    </>
  );
}
