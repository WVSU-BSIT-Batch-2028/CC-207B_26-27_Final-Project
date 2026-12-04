import { useMemo, useState } from "react";
import { useSearchParams } from "react-router-dom";
import { useAdminData, kindLabels } from "../AdminData";
import type { AdminPlace, AdminPlaceKind, AdminPublicationStatus } from "../AdminData";
import PlaceFormDrawer from "../components/PlaceFormDrawer";
import AdminPlaceDeleteDialog from "../components/AdminPlaceDeleteDialog";
import AdminPlaceTable from "../components/AdminPlaceTable";
import AdminIcon from "../components/AdminIcon";

type StatusFilter = "all" | "verified" | "unverified" | "archived" | "demo";
type KindFilter = "all" | AdminPlaceKind;

export default function DirectoryPage() {
  const { places, savePlace } = useAdminData();
  const [params, setParams] = useSearchParams();
  const query = params.get("q") ?? "";
  function setQuery(value:string) { const next=new URLSearchParams(params);value?next.set("q",value):next.delete("q");setParams(next,{replace:true}); }
  const requestedStatus = params.get("status");
  const status: StatusFilter = ["verified", "unverified", "archived", "demo"].includes(requestedStatus ?? "") ? requestedStatus as StatusFilter : "all";

  function syncParams(nextQuery: string, nextStatus: StatusFilter) {
    const updated = new URLSearchParams(params);
    if (nextStatus === "all") updated.delete("status"); else updated.set("status", nextStatus);
    if (nextQuery.trim()) updated.set("q", nextQuery); else updated.delete("q");
    setParams(updated, { replace: true });
  }

  function setStatus(next: StatusFilter) {
    syncParams(query, next);
  }

  const [kind, setKind] = useState<KindFilter>("all");
  const [editing, setEditing] = useState<AdminPlace | null>(null);
  const [adding, setAdding] = useState(false);
  const [pendingDelete, setPendingDelete] = useState<AdminPlace | null>(null);
  const [selectedIds, setSelectedIds] = useState<Set<string>>(() => new Set());
  const [bulkBusy, setBulkBusy] = useState(false);
  const [bulkError, setBulkError] = useState("");
  const [notice, setNotice] = useState("");



  const filtered = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return places.filter((place) => {
      const matchesQuery = !needle || [
        place.name, place.shortName, place.roomCode, place.description, place.id, places.find(parent => parent.id === place.parentId)?.name,
      ].some((value) => value?.toLowerCase().includes(needle));
      return matchesQuery
        && (status === "all" || place.status === status)
        && (kind === "all" || place.kind === kind);
    }).sort((a, b) => a.name.localeCompare(b.name));
  }, [places, query, status, kind]);

  const counts = {
    all: places.length,
    verified: places.filter((place) => place.status === "verified").length,
    unverified: places.filter((place) => place.status === "unverified").length,
    archived: places.filter((place) => place.status === "archived").length,
    demo: places.filter((place) => place.status === "demo").length,
  };

  function toggleSelect(id: string) {
    setSelectedIds((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id); else next.add(id);
      return next;
    });
  }

  function toggleSelectAll(ids: string[]) {
    setSelectedIds((prev) => {
      const next = new Set(prev);
      const allSelected = ids.every((id) => next.has(id));
      for (const id of ids) {
        if (allSelected) next.delete(id); else next.add(id);
      }
      return next;
    });
  }

  async function bulkUpdateStatus(nextStatus: AdminPublicationStatus) {
    const targets = places.filter((place) => selectedIds.has(place.id) && place.status !== nextStatus);
    if (!targets.length || bulkBusy) return;
    setBulkBusy(true);
    setBulkError("");
    let updated = 0;
    try {
      for (const place of targets) {
        await savePlace({ id: place.id, kind: place.kind, name: place.name, status: nextStatus }, place.updatedAtToken ?? null);
        updated++;
      }
      setSelectedIds(new Set());
      setNotice(`Updated ${updated} location${updated === 1 ? "" : "s"} to ${nextStatus === "verified" ? "Published" : nextStatus === "archived" ? "Archived" : "Needs review"}.`);
    } catch (failure: unknown) {
      setBulkError(failure instanceof Error ? failure.message : "Some selected locations could not be updated.");
    } finally {
      setBulkBusy(false);
    }
  }

  return (
    <>
      <div className="admin-page-heading">
        <div>
          <h1>Directory</h1>
          <p>Every place students can search for.</p>
        </div>
        <button type="button" className="admin-button admin-button-primary" onClick={() => setAdding(true)}>
          <AdminIcon name="plus" size={19} /> Add location
        </button>
      </div>

      <section className="admin-directory-controls">
        <label className="admin-directory-search">
          <AdminIcon name="search" size={19} />
          <input
            type="search"
            value={query}
            onChange={(event) => {
              const next = event.target.value;
              setQuery(next);
              syncParams(next, status);
            }}
            placeholder="Search directory"
            aria-label="Search directory"
          />
          {query && <button type="button" className="admin-close-button" aria-label="Clear directory search" onClick={() => { setQuery(""); syncParams("", status); }}>×</button>}
        </label>
        <div className="admin-filter-pills" role="group" aria-label="Filter by publication status">
          <button type="button" aria-pressed={status === "all"} className={status === "all" ? "active" : ""} onClick={() => setStatus("all")}>All <span>{counts.all}</span></button>
          <button type="button" aria-pressed={status === "verified"} className={status === "verified" ? "active" : ""} onClick={() => setStatus("verified")}>Published <span>{counts.verified}</span></button>
          <button type="button" aria-pressed={status === "unverified"} className={status === "unverified" ? "active" : ""} onClick={() => setStatus("unverified")}>Needs review <span>{counts.unverified}</span></button>
          <button type="button" aria-pressed={status === "archived"} className={status === "archived" ? "active" : ""} onClick={() => setStatus("archived")}>Archived <span>{counts.archived}</span></button>
          {counts.demo > 0 && <button type="button" aria-pressed={status === "demo"} className={status === "demo" ? "active" : ""} onClick={() => setStatus("demo")}>Sample <span>{counts.demo}</span></button>}
        </div>
      </section>

      <div className="admin-directory-subbar">
        <label>
          <span>Type</span>
          <select value={kind} onChange={(event) => setKind(event.target.value as KindFilter)}>
            <option value="all">All types</option>
            {(Object.keys(kindLabels) as AdminPlaceKind[]).map((value) => <option key={value} value={value}>{kindLabels[value]}</option>)}
          </select>
        </label>
        {selectedIds.size > 0 && (
          <div className="admin-bulk-bar" role="region" aria-label="Bulk location actions">
            <span><strong>{selectedIds.size}</strong> selected</span>
            <button type="button" className="admin-button admin-button-outline" disabled={bulkBusy} onClick={() => void bulkUpdateStatus("verified")}>Publish</button>
            <button type="button" className="admin-button admin-button-outline" disabled={bulkBusy} onClick={() => void bulkUpdateStatus("archived")}>Archive</button>
            <button type="button" className="admin-button admin-button-outline" disabled={bulkBusy} onClick={() => setSelectedIds(new Set())}>Clear selection</button>
          </div>
        )}
        <span className="admin-result-count"><strong>{filtered.length}</strong> of {places.length} records</span>
      </div>

      {notice && (
        <div className="admin-success-notice" role="status">
          <span><AdminIcon name="check" size={17} /> {notice}</span>
          <button type="button" className="admin-close-button" onClick={() => setNotice("")} aria-label="Dismiss notification">
            <AdminIcon name="close" size={16} />
          </button>
        </div>
      )}

      {bulkError && (
        <div className="admin-form-error" role="alert">
          <AdminIcon name="alert" size={17} /> {bulkError}
        </div>
      )}

      <section className="admin-panel admin-table-panel">
        <AdminPlaceTable
          places={filtered}
          allPlaces={places}
          onEdit={setEditing}
          onDelete={setPendingDelete}
          selectedIds={selectedIds}
          onToggleSelect={toggleSelect}
          onToggleSelectAll={toggleSelectAll}
        />
      </section>

      {(adding || editing) && (
        <PlaceFormDrawer place={editing} onClose={() => { setAdding(false); setEditing(null); }} />
      )}

      {pendingDelete && (
        <AdminPlaceDeleteDialog
          place={pendingDelete}
          onClose={() => setPendingDelete(null)}
          onDeleted={(deleted) => {
            if (editing?.id === deleted.id) setEditing(null);
            setSelectedIds((prev) => {
              const next = new Set(prev);
              next.delete(deleted.id);
              return next;
            });
            setPendingDelete(null);
            setNotice(`Removed ${deleted.name} from the directory.`);
          }}
        />
      )}
    </>
  );
}
