import DataTable from "../components/DataTable";
import { useEffect, useMemo, useState } from "react";
import { useAdminData, type AdminOfficial, type AdminOfficialInput } from "../AdminData";
import AdminConfirmDialog from "../components/AdminConfirmDialog";
import AdminIcon from "../components/AdminIcon";
import OfficialFormDrawer from "../components/OfficialFormDrawer";

export default function PeoplePage() {
  const { loadOfficials, saveOfficial, deleteOfficial } = useAdminData();
  const [officials, setOfficials] = useState<AdminOfficial[]>([]);
  const [query, setQuery] = useState("");
  const [unit, setUnit] = useState("");
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState("");
  const [notice, setNotice] = useState("");
  const [adding, setAdding] = useState(false);
  const [editing, setEditing] = useState<AdminOfficial | null>(null);
  const [pendingDelete, setPendingDelete] = useState<AdminOfficial | null>(null);
  const [isDeleting, setIsDeleting] = useState(false);
  const [deleteError, setDeleteError] = useState("");

  useEffect(() => {
    let active = true;
    void loadOfficials().then(rows => { if (active) setOfficials(rows); })
      .catch((error: unknown) => { if (active) setLoadError(error instanceof Error ? error.message : "Unable to load officials."); })
      .finally(() => { if (active) setLoading(false); });
    return () => { active = false; };
    // Load on page mount; useAdminData checks the session for every request.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  async function refresh() {
    setLoading(true); setLoadError("");
    try { setOfficials(await loadOfficials()); }
    catch (error: unknown) { setLoadError(error instanceof Error ? error.message : "Unable to load officials."); }
    finally { setLoading(false); }
  }

  async function handleSave(input: AdminOfficialInput) {
    const id = await saveOfficial(input);
    const record: AdminOfficial = { ...input, id };
    setOfficials(old => [...old.filter(person => person.id !== id), record]);
    setNotice(`${input.id ? "Updated" : "Added"} ${record.name}.`);
  }

  async function confirmDelete() {
    if (!pendingDelete || isDeleting) return;
    const target = pendingDelete;
    setIsDeleting(true); setDeleteError("");
    try {
      await deleteOfficial(target.id, target.name);
      setOfficials(old => old.filter(person => person.id !== target.id));
      setPendingDelete(null);
      setNotice(`Removed ${target.name} from the officials directory.`);
    } catch (error: unknown) { setDeleteError(error instanceof Error ? error.message : "Unable to delete this official."); }
    finally { setIsDeleting(false); }
  }

  const units = [...new Set(officials.map(person => person.unit))].sort();
  const rows = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return officials.filter(person => (!unit || person.unit === unit) && (!needle ||
      [person.name, person.cred, person.role, person.unit, person.phone, person.tel].some(value => value?.toLowerCase().includes(needle))))
      .sort((a,b) => a.name.localeCompare(b.name));
  }, [officials, query, unit]);
  const withPhone = officials.filter(person => person.phone || person.tel).length;
  const busy = loading || adding || Boolean(editing) || Boolean(pendingDelete);

  return (
    <>
      <div className="admin-page-heading">
        <div><h1>Officials</h1><p>Manage university officials and their public contact information.</p></div>
        <div className="admin-faculty-heading-actions">
          <button type="button" className="admin-button admin-button-outline" onClick={() => void refresh()} disabled={busy}><AdminIcon name="refresh" size={17} /> Refresh</button>
          <button type="button" className="admin-button admin-button-primary" onClick={() => setAdding(true)} disabled={busy || Boolean(loadError)}><AdminIcon name="plus" size={19} /> Add official</button>
        </div>
      </div>
      <section className="admin-stat-grid admin-faculty-stats">
        <article className="admin-stat-card"><div className="admin-stat-top">Total officials <AdminIcon name="officials" size={17} /></div><strong>{loading ? "—" : officials.length}</strong><small>Records in Supabase</small></article>
        <article className="admin-stat-card"><div className="admin-stat-top">With phone <AdminIcon name="check" size={17} /></div><strong>{loading ? "—" : withPhone}</strong><small>Contact number available</small></article>
        <article className="admin-stat-card admin-stat-warn"><div className="admin-stat-top">Without phone <AdminIcon name="alert" size={17} /></div><strong>{loading ? "—" : officials.length - withPhone}</strong><small>Contact number not listed</small></article>
      </section>
      <div className="admin-category-toolbar">
        <label className="admin-directory-search"><AdminIcon name="search" /><input aria-label="Search officials" placeholder="Search name, role, unit or phone" value={query} onChange={event => setQuery(event.target.value)} /></label>
        <label>Unit<select value={unit} onChange={event => setUnit(event.target.value)}><option value="">All units</option>{units.map(value => <option key={value}>{value}</option>)}</select></label>
        <button type="button" className="admin-button admin-button-outline" onClick={() => { setQuery(""); setUnit(""); }}>Clear filters</button>
        <span className="admin-result-count">{rows.length} of {officials.length} officials</span>
      </div>
      {loadError && <p className="admin-form-error" role="alert">{loadError}</p>}
      {notice && <div className="admin-success-notice" role="status"><span><AdminIcon name="check" size={17} /> {notice}</span><button type="button" className="admin-close-button" onClick={() => setNotice("")} aria-label="Dismiss notification"><AdminIcon name="close" size={16} /></button></div>}
      <section className="admin-panel admin-table-panel">
        {loading ? <p className="admin-help-text">Loading officials from Supabase…</p> : loadError ? <p className="admin-help-text">Refresh to retry loading the directory.</p> : rows.length === 0 ? (
          <div className="admin-empty"><span className="admin-empty-icon"><AdminIcon name="officials" size={24} /></span><strong>{officials.length ? "No matching officials" : "No official records yet"}</strong><p>{officials.length ? "Try another search or unit filter." : "Add an official to begin building the directory."}</p></div>
        ) : <DataTable rows={rows} filename="officials.csv" exportRow={p => ({...p})} columns={[
          {key:"name",label:"Name",value:p=>p.name,render:p=><><strong>{p.name}</strong>{p.cred && <small className="admin-table-secondary">{p.cred}</small>}</>},
          {key:"role",label:"Role",value:p=>p.role},
          {key:"unit",label:"Unit",value:p=>p.unit},
          {key:"phone",label:"Phone",value:p=>p.phone || p.tel || "Not listed"},
        ]} actions={p=><><button type="button" className="admin-text-action" disabled={busy} onClick={()=>setEditing(p)}>Edit</button><button type="button" className="admin-text-action admin-text-action-danger" disabled={busy} onClick={()=>{setDeleteError("");setPendingDelete(p);}} aria-label={`Delete ${p.name}`}>Delete</button></>} />}
      </section>
      {(adding || editing) && <OfficialFormDrawer official={editing} onSave={handleSave} onClose={() => { setAdding(false); setEditing(null); }} />}
      {pendingDelete && <AdminConfirmDialog titleId="admin-delete-official-title" title="Delete official record?" confirmLabel="Delete official" busyLabel="Deleting…" busy={isDeleting} error={deleteError} onCancel={() => { if (!isDeleting) {setPendingDelete(null);setDeleteError("");} }} onConfirm={() => void confirmDelete()}>
        Are you sure you want to delete <strong>{pendingDelete.name}</strong>? This permanently removes the record from Supabase. This cannot be undone.
      </AdminConfirmDialog>}
    </>
  );
}