import { useCallback, useEffect, useMemo, useState } from "react";
import { useAdminData, type AdminOfficial, type AdminOfficialInput } from "../AdminData";
import AdminConfirmDialog from "../components/AdminConfirmDialog";
import AdminIcon from "../components/AdminIcon";
import AdminPagination from "../components/AdminPagination";
import OfficialFormDrawer from "../components/OfficialFormDrawer";

const OFFICIALS_PAGE_SIZE = 25;

export default function PeoplePage() {
  const { loadOfficials, saveOfficial, deleteOfficial } = useAdminData();
  const [officials, setOfficials] = useState<AdminOfficial[]>([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState("");
  const [query, setQuery] = useState("");
  const [unit, setUnit] = useState("");
  const [adding, setAdding] = useState(false);
  const [editing, setEditing] = useState<AdminOfficial | null>(null);
  const [pendingDelete, setPendingDelete] = useState<AdminOfficial | null>(null);
  const [isDeleting, setIsDeleting] = useState(false);
  const [deleteError, setDeleteError] = useState("");
  const [notice, setNotice] = useState("");
  const [page, setPage] = useState(1);

  const refresh = useCallback(async () => {
    setLoading(true);
    setLoadError("");
    try {
      const rows = await loadOfficials();
      setOfficials(rows);
    } catch (failure: unknown) {
      setLoadError(failure instanceof Error ? failure.message : "Unable to load WVSU Officials from Supabase.");
    } finally {
      setLoading(false);
    }
  }, [loadOfficials]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  const units = useMemo(
    () => [...new Set(officials.map((person) => person.unit).filter(Boolean))].sort((a, b) => a.localeCompare(b)),
    [officials],
  );

  const filtered = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return officials
      .filter((person) => {
        if (unit && person.unit !== unit) return false;
        if (!needle) return true;
        return [person.name, person.cred, person.role, person.unit, person.phone, person.tel]
          .some((value) => value?.toLowerCase().includes(needle));
      })
      .sort((a, b) => a.name.localeCompare(b.name));
  }, [officials, query, unit]);

  const totalPages = Math.max(1, Math.ceil(filtered.length / OFFICIALS_PAGE_SIZE));
  const currentPage = Math.min(page, totalPages);

  useEffect(() => {
    setPage((current) => (current > totalPages ? totalPages : current));
  }, [totalPages]);

  const paged = filtered.slice((currentPage - 1) * OFFICIALS_PAGE_SIZE, currentPage * OFFICIALS_PAGE_SIZE);

  async function handleSave(input: AdminOfficialInput) {
    await saveOfficial(input);
    await refresh();
    setNotice(input.id ? `Updated ${input.name}.` : `Added ${input.name} to WVSU Officials.`);
  }

  function openDelete(official: AdminOfficial) {
    setDeleteError("");
    setPendingDelete(official);
  }

  function closeDelete() {
    if (isDeleting) return;
    setDeleteError("");
    setPendingDelete(null);
  }

  async function confirmDelete() {
    if (!pendingDelete || isDeleting) return;
    const target = pendingDelete;
    setIsDeleting(true);
    setDeleteError("");
    try {
      await deleteOfficial(target.id, target.name);
      setOfficials((current) => current.filter((item) => item.id !== target.id));
      if (editing?.id === target.id) setEditing(null);
      setPendingDelete(null);
      setNotice(`Removed ${target.name} from WVSU Officials.`);
    } catch (failure: unknown) {
      setDeleteError(failure instanceof Error ? failure.message : "The official record could not be deleted.");
    } finally {
      setIsDeleting(false);
    }
  }

  return (
    <>
      <div className="admin-page-heading">
        <div>
          <h1>WVSU Officials</h1>
          <p>Manage university leadership and administrative office contacts shown in the student WVSU Officials directory.</p>
        </div>
        <div className="admin-faculty-heading-actions">
          <button
            type="button"
            className="admin-button admin-button-outline"
            onClick={() => void refresh()}
            disabled={loading}
          >
            <AdminIcon name="refresh" size={17} /> Refresh
          </button>
          <button
            type="button"
            className="admin-button admin-button-primary"
            onClick={() => setAdding(true)}
          >
            <AdminIcon name="plus" size={19} /> Add official
          </button>
        </div>
      </div>

      <div className="admin-category-toolbar">
        <label className="admin-directory-search">
          <AdminIcon name="search" />
          <input
            type="search"
            aria-label="Search WVSU officials"
            placeholder="Search name, position, unit or phone"
            value={query}
            onChange={(event) => setQuery(event.target.value)}
          />
        </label>
        <label>
          Unit
          <select value={unit} onChange={(event) => setUnit(event.target.value)}>
            <option value="">All units</option>
            {units.map((value) => <option key={value} value={value}>{value}</option>)}
          </select>
        </label>
        <button
          type="button"
          className="admin-button admin-button-outline"
          onClick={() => { setQuery(""); setUnit(""); }}
        >
          Clear filters
        </button>
        <span className="admin-result-count">
          <strong>{filtered.length}</strong> of {officials.length} officials
        </span>
      </div>

      {notice && (
        <div className="admin-success-notice" role="status">
          <span><AdminIcon name="check" size={17} /> {notice}</span>
          <button type="button" className="admin-close-button" onClick={() => setNotice("")} aria-label="Dismiss notification">
            <AdminIcon name="close" size={16} />
          </button>
        </div>
      )}

      {loadError && (
        <div className="admin-connection-error" role="alert">
          <AdminIcon name="alert" size={17} />
          <span>{loadError}</span>
          <button type="button" onClick={() => void refresh()}>Retry</button>
        </div>
      )}

      <section className="admin-panel admin-table-panel">
        {loading && officials.length === 0 ? (
          <div className="admin-empty">
            <strong>Loading WVSU Officials…</strong>
            <p>Fetching official directory records from Supabase.</p>
          </div>
        ) : filtered.length === 0 ? (
          <div className="admin-empty">
            <span className="admin-empty-icon"><AdminIcon name="officials" size={24} /></span>
            <strong>{officials.length ? "No matching officials" : "No officials yet"}</strong>
            <p>{officials.length ? "Try another name or clear the unit filter." : "Add a university official to populate the WVSU Officials directory."}</p>
          </div>
        ) : (
          <>
            <div className="admin-table-wrap">
              <table className="admin-table">
                <thead>
                  <tr>
                    <th>Name</th>
                    <th>Position</th>
                    <th>Unit</th>
                    <th>Phone</th>
                    <th>Source</th>
                    <th><span className="admin-visually-hidden">Actions</span></th>
                  </tr>
                </thead>
                <tbody>
                  {paged.map((person) => (
                    <tr key={person.id}>
                      <td>
                        <strong>{person.name}</strong>
                        {person.cred && <small className="admin-table-secondary">{person.cred}</small>}
                      </td>
                      <td>{person.role}</td>
                      <td>{person.unit}</td>
                      <td>
                        <span>{person.phone || "Not listed"}</span>
                        {person.tel && person.tel !== person.phone && (
                          <small className="admin-table-secondary">{person.tel}</small>
                        )}
                      </td>
                      <td>
                        {person.source_url ? (
                          <a href={person.source_url} target="_blank" rel="noreferrer">
                            {person.source_checked || "Source"}
                          </a>
                        ) : (
                          person.source_checked || "—"
                        )}
                      </td>
                      <td>
                        <div className="admin-table-actions">
                          <button
                            type="button"
                            className="admin-text-action"
                            onClick={() => setEditing(person)}
                          >
                            <AdminIcon name="edit" size={16} /> Edit
                          </button>
                          <button
                            type="button"
                            className="admin-text-action admin-text-action-danger"
                            onClick={() => openDelete(person)}
                            aria-label={`Delete ${person.name}`}
                          >
                            Delete
                          </button>
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <AdminPagination
              page={currentPage}
              pageSize={OFFICIALS_PAGE_SIZE}
              totalItems={filtered.length}
              onPageChange={setPage}
            />
          </>
        )}
      </section>

      {(adding || editing) && (
        <OfficialFormDrawer
          official={editing}
          onClose={() => { setAdding(false); setEditing(null); }}
          onSave={handleSave}
        />
      )}

      {pendingDelete && (
        <AdminConfirmDialog
          titleId="delete-official-title"
          title="Remove official?"
          confirmLabel="Delete official"
          busyLabel="Removing…"
          busy={isDeleting}
          error={deleteError}
          onCancel={closeDelete}
          onConfirm={() => void confirmDelete()}
        >
          Remove <strong>{pendingDelete.name}</strong> ({pendingDelete.role}) from the WVSU Officials directory? This action cannot be undone.
        </AdminConfirmDialog>
      )}
    </>
  );
}
