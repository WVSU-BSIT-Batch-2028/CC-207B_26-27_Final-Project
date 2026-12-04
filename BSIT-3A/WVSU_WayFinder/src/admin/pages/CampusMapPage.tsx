import { useEffect, useState } from "react";
import MapRecordsEditor from "../components/MapRecordsEditor";
import { Link } from "react-router-dom";
import { useAdminData } from "../AdminData";
import type { AdminPlace } from "../types";
import { sanitizeHttpsUrl } from "../../lib/url";
import { bundledPhotoForDbId } from "../../wf/core";
import AdminIcon from "../components/AdminIcon";
import AdminPagination from "../components/AdminPagination";
import AdminPlaceDeleteDialog from "../components/AdminPlaceDeleteDialog";
import PlaceFormDrawer from "../components/PlaceFormDrawer";

const MAP_PAGE_SIZE = 25;

export default function CampusMapPage() {
  const { places } = useAdminData();
  const [view, setView] = useState("buildings");
  const [query, setQuery] = useState("");
  const [coverage, setCoverage] = useState("all");
  const [editing, setEditing] = useState<AdminPlace | null>(null);
  const [adding, setAdding] = useState(false);
  const [pendingDelete, setPendingDelete] = useState<AdminPlace | null>(null);
  const [notice, setNotice] = useState("");
  const [page, setPage] = useState(1);

  const buildings = places.filter((place) => place.kind === "building");
  const mappedBuildings = buildings.filter((place) => place.lng != null && place.lat != null);
  const unmappedBuildings = buildings.filter((place) => place.lng == null || place.lat == null);

  const visible = buildings.filter(b => (!query.trim() || [b.name, b.shortName, b.id, b.description].some(v => v?.toLowerCase().includes(query.trim().toLowerCase()))) && (coverage === "all" || (coverage === "mapped" ? b.lng != null && b.lat != null : b.lng == null || b.lat == null)));
  const totalPages = Math.max(1, Math.ceil(visible.length / MAP_PAGE_SIZE));
  const currentPage = Math.min(page, totalPages);

  useEffect(() => {
    setPage((current) => (current > totalPages ? totalPages : current));
  }, [totalPages]);

  const pagedBuildings = visible.slice((currentPage - 1) * MAP_PAGE_SIZE, currentPage * MAP_PAGE_SIZE);

  return (
    <div className="admin-campus-page">
      <div className="admin-page-heading">
        <div>
          <h1>Campus map</h1>
          <p>Manage building locations, indoor maps, and campus walking routes.</p>
        </div>
        <div className="admin-faculty-heading-actions">
          <Link className="admin-button admin-button-outline" to="/map"><AdminIcon name="external" size={17} /> Open student map</Link>
          <button type="button" className="admin-button admin-button-primary" onClick={() => setAdding(true)}>
            <AdminIcon name="plus" size={19} /> Add building
          </button>
        </div>
      </div>

      <section className="admin-map-coverage" aria-label="Building coverage">
        <div className="admin-map-coverage-title"><span className="admin-record-icon"><AdminIcon name="map" /></span><div><strong>{mappedBuildings.length} of {buildings.length} buildings mapped</strong><span>Buildings with a saved location</span></div></div>
        <div className="admin-map-progress"><progress aria-label="Building coordinate coverage" value={mappedBuildings.length} max={buildings.length || 1} /><span>{buildings.length ? Math.round(mappedBuildings.length / buildings.length * 100) : 0}%</span></div>
        <button className="admin-button admin-button-outline" disabled={!unmappedBuildings.length} onClick={()=>{setView("buildings");setCoverage("missing");setQuery("");}}><AdminIcon name={unmappedBuildings.length ? "alert" : "check"} size={16}/>{unmappedBuildings.length ? `${unmappedBuildings.length} need coordinates` : "All locations added"}</button>
      </section>
      <div className="admin-map-view-switch" role="group" aria-label="Campus map workspace">
        <button aria-pressed={view === "buildings"} onClick={()=>setView("buildings")}><AdminIcon name="building" size={18}/> Buildings <span>{buildings.length}</span></button>
        <button aria-pressed={view === "layers"} onClick={()=>setView("layers")}><AdminIcon name="map" size={18}/> Map layers</button>
      </div>
      <div hidden={view !== "layers"}><MapRecordsEditor active={view === "layers"} /></div>
      <div hidden={view !== "buildings"}>
        <div className="admin-category-toolbar">
          <label className="admin-directory-search"><AdminIcon name="search" /><input type="search" aria-label="Search campus buildings" placeholder="Search buildings by name or ID" value={query} onChange={e => setQuery(e.target.value)} /></label>
          <label>Coordinates <select value={coverage} onChange={e => setCoverage(e.target.value)}><option value="all">All buildings</option><option value="mapped">Mapped</option><option value="missing">Needs coordinates</option></select></label>
          {(query || coverage !== "all") && <button type="button" className="admin-text-action" onClick={() => { setQuery(""); setCoverage("all"); }}>Clear filters</button>}
          <span className="admin-result-count" aria-live="polite">{visible.length} of {buildings.length} buildings</span>
        </div>

        {notice && (
          <div className="admin-success-notice" role="status">
            <span><AdminIcon name="check" size={17} /> {notice}</span>
            <button type="button" className="admin-close-button" onClick={() => setNotice("")} aria-label="Dismiss notification">
              <AdminIcon name="close" size={16} />
            </button>
          </div>
        )}

        <section className="admin-panel">
          <div className="admin-panel-header"><div><h2>Buildings, photos, and coordinates</h2><p>{mappedBuildings.length} of {buildings.length} buildings have coordinates</p></div></div>
          <div className="admin-building-list">
            {pagedBuildings.length ? pagedBuildings.map((building) => {
              const mapped = building.lng != null && building.lat != null;
              const safePhoto = sanitizeHttpsUrl(building.photoUrl);
              const thumbPhoto = safePhoto ?? bundledPhotoForDbId(building.id)?.src;
              return (
                <div className="admin-building-row" key={building.id}>
                  <span className="admin-record-icon">
                    {thumbPhoto
                      ? <img className="admin-record-thumb" src={thumbPhoto} alt="" />
                      : <AdminIcon name="building" />}
                  </span>
                  <div>
                    <strong>{building.name}</strong>
                    <small>
                      {mapped ? `${building.lat}, ${building.lng}` : "Coordinates not added"}
                      {" · "}
                      {safePhoto ? "Card photo set" : "No card photo"}
                    </small>
                  </div>
                  <span className={`admin-status ${mapped ? "admin-status-verified" : "admin-status-unverified"}`}>{mapped ? "Mapped" : "Needs coordinates"}</span>
                  <div className="admin-table-actions">
                    <button
                      type="button"
                      className="admin-button admin-button-outline"
                      onClick={() => setEditing(building)}
                      aria-label={`Edit photo and coordinates for ${building.name}`}
                    >
                      Edit photo & coordinates
                    </button>
                    <button
                      type="button"
                      className="admin-text-action admin-text-action-danger"
                      onClick={() => setPendingDelete(building)}
                      aria-label={`Delete ${building.name}`}
                    >
                      Delete
                    </button>
                  </div>
                </div>
              );
            }) : <div className="admin-empty"><strong>No matching buildings</strong><p>Try another search or coordinate filter.</p></div>}
          </div>
          <AdminPagination page={currentPage} pageSize={MAP_PAGE_SIZE} totalItems={visible.length} onPageChange={setPage} />
        </section>
      </div>

      {(adding || editing) && (
        <PlaceFormDrawer initialKind="building" place={editing} onClose={() => { setAdding(false); setEditing(null); }} />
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
    </div>
  );
}
