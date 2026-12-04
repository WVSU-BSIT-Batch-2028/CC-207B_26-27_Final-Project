import DataTable from "../components/DataTable";
import MapRecordsEditor from "../components/MapRecordsEditor";
import { useState } from "react";
import { Link } from "react-router-dom";
import { useAdminData } from "../AdminData";
import type { AdminPlace } from "../types";
import AdminIcon from "../components/AdminIcon";
import PlaceFormDrawer from "../components/PlaceFormDrawer";

export default function CampusMapPage() {
  const { places } = useAdminData();
  const [view, setView] = useState("buildings");
  const [query, setQuery] = useState("");
  const [coverage, setCoverage] = useState("all");
  const [editing, setEditing] = useState<AdminPlace | null>(null);
  const buildings = places.filter((place) => place.kind === "building");
  const mappedBuildings = buildings.filter((place) => place.lng != null && place.lat != null);
  const unmappedBuildings = buildings.filter((place) => place.lng == null || place.lat == null);

  const visible = buildings.filter(b => (!query.trim() || [b.name, b.shortName, b.id, b.description].some(v => v?.toLowerCase().includes(query.trim().toLowerCase()))) && (coverage === "all" || (coverage === "mapped" ? b.lng != null && b.lat != null : b.lng == null || b.lat == null)));

  return (
    <div className="admin-campus-page">
      <div className="admin-page-heading">
        <div>
          <h1>Campus map</h1>
          <p>Manage building locations, indoor maps, and campus walking routes.</p>
        </div>
        <Link className="admin-button admin-button-outline" to="/map"><AdminIcon name="external" size={17} /> Open student map</Link>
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
        <div className="admin-map-section-heading"><div><h2>Building locations</h2><p>Find a building to update its map pin and photo.</p></div></div>
        <div className="admin-category-toolbar">
          <label className="admin-directory-search"><AdminIcon name="search" /><input aria-label="Search campus buildings" placeholder="Search buildings by name or ID" value={query} onChange={e => setQuery(e.target.value)} /></label>
          <label>Coordinates <select value={coverage} onChange={e => setCoverage(e.target.value)}><option value="all">All buildings</option><option value="mapped">Mapped</option><option value="missing">Needs coordinates</option></select></label>
          {(query || coverage !== "all") && <button className="admin-text-action" onClick={()=>{setQuery("");setCoverage("all");}}>Clear filters</button>}
          <span className="admin-result-count" aria-live="polite">{visible.length} of {buildings.length} buildings</span>
        </div>
        <section className="admin-panel">

          <DataTable rows={visible} filename="buildings.csv" columns={[
            {key:"name",label:"Building",value:b=>b.name,render:b=><div className="admin-map-building-name">{b.photoUrl?<img src={b.photoUrl} alt="" loading="lazy"/>:<span className="admin-record-icon"><AdminIcon name="building"/></span>}<div><strong>{b.name}</strong><small>{b.shortName || b.id}</small></div></div>},
            {key:"coordinates",label:"Coordinates / photo",value:b=>`${b.lng!=null&&b.lat!=null?`${b.lat}, ${b.lng}`:"Coordinates not added"} · ${b.photoUrl?"Card photo set":"No card photo"}`},
            {key:"status",label:"Status",value:b=>b.lng!=null&&b.lat!=null?"Mapped":"Needs coordinates",render:b=><span className={`admin-status admin-status-${b.lng!=null&&b.lat!=null?"verified":"unverified"}`}>{b.lng!=null&&b.lat!=null?"Mapped":"Needs coordinates"}</span>}
          ]} actions={b=><button className="admin-text-action" aria-label={`Edit photo and coordinates for ${b.name}`} onClick={()=>setEditing(b)}><AdminIcon name="edit" size={15}/> Edit building</button>} />
        </section>
      </div>
      {editing && <PlaceFormDrawer place={editing} onClose={() => setEditing(null)} />}
    </div>
  );
}
