import { useEffect, useMemo, useRef, useState } from "react";
import { useAdminData } from "../AdminData";
import type { AdminUser } from "../AdminData";
import AdminConfirmDialog from "../components/AdminConfirmDialog";
import AdminIcon from "../components/AdminIcon";
import AdminPagination from "../components/AdminPagination";

const USERS_PAGE_SIZE = 25;

function formatDate(value: string | null, withTime = false) {
  if (!value) return null;
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return null;
  return date.toLocaleDateString("en-US", {
    month: "short",
    day: "numeric",
    year: "numeric",
    ...(withTime ? { hour: "numeric", minute: "2-digit" } : {}),
  });
}

function roleLabel(user: AdminUser) {
  if (user.isAdmin) return user.isActive ? "Administrator" : "Former administrator";
  return "Account";
}

export default function UsersPage() {
  const { loadUsers, deleteUser, setUserAdminRole, currentUserId } = useAdminData();
  const [users, setUsers] = useState<AdminUser[]>([]);
  const [status, setStatus] = useState<"loading" | "ready" | "error">("loading");
  const [error, setError] = useState("");
  const [query, setQuery] = useState("");
  const [roleFilter, setRoleFilter] = useState("all");
  const [emailFilter, setEmailFilter] = useState("all");
  const [page, setPage] = useState(1);
  const [pendingDelete, setPendingDelete] = useState<AdminUser | null>(null);
  const [isDeleting, setIsDeleting] = useState(false);
  const [deleteError, setDeleteError] = useState("");
  const [pendingRole, setPendingRole] = useState<{ user: AdminUser; nextAdmin: boolean } | null>(null);
  const [isUpdatingRole, setIsUpdatingRole] = useState(false);
  const [roleError, setRoleError] = useState("");
  const [notice, setNotice] = useState("");
  const mounted = useRef(true);
  const requestSeq = useRef(0);

  function load() {
    const seq = ++requestSeq.current;
    setStatus("loading");
    setError("");
    return loadUsers()
      .then((rows) => {
        if (!mounted.current || seq !== requestSeq.current) return;
        setUsers(rows);
        setStatus("ready");
      })
      .catch((failure: unknown) => {
        if (!mounted.current || seq !== requestSeq.current) return;
        setError(failure instanceof Error ? failure.message : "The user list could not be loaded.");
        setStatus("error");
      });
  }

  useEffect(() => {
    mounted.current = true;
    const seq = ++requestSeq.current;
    loadUsers()
      .then((rows) => {
        if (!mounted.current || seq !== requestSeq.current) return;
        setUsers(rows);
        setStatus("ready");
      })
      .catch((failure: unknown) => {
        if (!mounted.current || seq !== requestSeq.current) return;
        setError(failure instanceof Error ? failure.message : "The user list could not be loaded.");
        setStatus("error");
      });
    return () => {
      mounted.current = false;
    };
    // Load once when the page opens; the Refresh button reloads explicitly.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const filtered = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return users.filter((user) => {
      const matchesQuery = !needle || (user.email ?? "").toLowerCase().includes(needle) || user.id.toLowerCase().includes(needle);
      const isActiveAdmin = user.isAdmin && user.isActive;
      const matchesRole = roleFilter === "all" || (roleFilter === "admin" ? isActiveAdmin : !isActiveAdmin);
      const matchesEmail = emailFilter === "all" || (emailFilter === "confirmed" ? Boolean(user.emailConfirmedAt) : !user.emailConfirmedAt);
      return matchesQuery && matchesRole && matchesEmail;
    });
  }, [users, query, roleFilter, emailFilter]);

  const totalPages = Math.max(1, Math.ceil(filtered.length / USERS_PAGE_SIZE));
  const currentPage = Math.min(page, totalPages);
  useEffect(() => {
    setPage((current) => (current > totalPages ? totalPages : current));
  }, [totalPages]);
  const pagedUsers = filtered.slice((currentPage - 1) * USERS_PAGE_SIZE, currentPage * USERS_PAGE_SIZE);

  const adminCount = users.filter((user) => user.isAdmin && user.isActive).length;

  function openRoleConfirm(user: AdminUser, nextAdmin: boolean) {
    setRoleError("");
    setPendingRole({ user, nextAdmin });
  }

  function closeRoleConfirm() {
    if (isUpdatingRole) return;
    setRoleError("");
    setPendingRole(null);
  }

  async function confirmRoleChange() {
    if (!pendingRole || isUpdatingRole) return;
    const { user, nextAdmin } = pendingRole;
    setIsUpdatingRole(true);
    setRoleError("");
    try {
      const label = user.email || user.id;
      const confirmed = await setUserAdminRole(user.id, nextAdmin, label);
      setUsers((current) => current.map((item) => (item.id === user.id ? { ...item, isAdmin: true, isActive: confirmed } : item)));
      setPendingRole(null);
      setNotice(confirmed ? `Granted administrator access to ${label}.` : `Revoked administrator access from ${label}.`);
    } catch (failure: unknown) {
      setRoleError(failure instanceof Error ? failure.message : "The user role could not be updated.");
    } finally {
      setIsUpdatingRole(false);
    }
  }

  function openConfirm(user: AdminUser) {
    setDeleteError("");
    setPendingDelete(user);
  }

  function closeConfirm() {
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
      const label = target.email || target.id;
      await deleteUser(target.id, label);
      setUsers((current) => current.filter((item) => item.id !== target.id));
      setPendingDelete(null);
      setNotice(`Deleted account ${label}.`);
    } catch (failure: unknown) {
      setDeleteError(failure instanceof Error ? failure.message : "The account could not be deleted.");
    } finally {
      setIsDeleting(false);
    }
  }

  return (
    <>
      <div className="admin-page-heading">
        <div>
          <h1>Users</h1>
          <p>Manage accounts registered in Supabase Auth and view administrator membership. Passwords are never shown.</p>
        </div>
        <div className="admin-faculty-heading-actions">
          <button type="button" className="admin-button admin-button-outline" onClick={() => void load()} disabled={status === "loading"}>
            <AdminIcon name="refresh" size={17} /> Refresh
          </button>
        </div>
      </div>

      <section className="admin-stat-grid">
        <article className="admin-stat-card">
          <div className="admin-stat-top">Total accounts <AdminIcon name="faculty" size={17} /></div>
          <strong>{users.length}</strong>
          <small>Signed up in Supabase Auth</small>
        </article>
        <article className="admin-stat-card">
          <div className="admin-stat-top">Active administrators <AdminIcon name="check" size={17} /></div>
          <strong>{adminCount}</strong>
          <small>Can manage the directory</small>
        </article>
      </section>

      <section className="admin-directory-controls">
        <label className="admin-directory-search">
          <AdminIcon name="search" size={19} />
          <input type="search" value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Search by email" aria-label="Search users" />
        </label>
      </section>

      <div className="admin-category-toolbar">
        <label>
          Role
          <select value={roleFilter} onChange={(event) => setRoleFilter(event.target.value)}>
            <option value="all">All roles</option>
            <option value="admin">Administrators</option>
            <option value="account">Accounts</option>
          </select>
        </label>
        <label>
          Email status
          <select value={emailFilter} onChange={(event) => setEmailFilter(event.target.value)}>
            <option value="all">All</option>
            <option value="confirmed">Confirmed</option>
            <option value="unconfirmed">Not confirmed</option>
          </select>
        </label>
        <button type="button" className="admin-button admin-button-outline" onClick={() => { setQuery(""); setRoleFilter("all"); setEmailFilter("all"); }}>
          Clear filters
        </button>
        <span className="admin-result-count"><strong>{filtered.length}</strong> of {users.length} accounts</span>
        <span className="admin-help-text">Grant or revoke administrator membership or delete accounts below.</span>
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
        {status === "loading" && <div className="admin-empty"><strong>Loading accounts…</strong></div>}
        {status === "error" && (
          <div className="admin-empty" role="alert">
            <span className="admin-empty-icon"><AdminIcon name="alert" size={24} /></span>
            <strong>Users could not be loaded</strong>
            <p>{error}</p>
          </div>
        )}
        {status === "ready" && filtered.length === 0 && (
          <div className="admin-empty">
            <span className="admin-empty-icon"><AdminIcon name="faculty" size={24} /></span>
            <strong>{users.length ? "No matching accounts" : "No accounts yet"}</strong>
            <p>{users.length ? "Try another email search." : "Accounts appear here after students or administrators sign up."}</p>
          </div>
        )}
        {status === "ready" && filtered.length > 0 && (
          <>
            <div className="admin-table-wrap">
              <table className="admin-table">
                <thead>
                  <tr>
                    <th>Email</th>
                    <th>Role</th>
                    <th>Sign-in method</th>
                    <th>Signed up</th>
                    <th>Last sign-in</th>
                    <th>Email confirmed</th>
                    <th>Actions</th>
                  </tr>
                </thead>
                <tbody>
                  {pagedUsers.map((user) => {
                    const isSelf = Boolean(currentUserId && user.id === currentUserId);
                    const isActiveAdmin = user.isAdmin && user.isActive;
                    const label = user.email || user.id;
                    return (
                      <tr key={user.id}>
                        <td><strong>{label}</strong></td>
                        <td><span className={`admin-status ${isActiveAdmin ? "admin-status-verified" : ""}`}>{roleLabel(user)}</span></td>
                        <td>{user.provider}</td>
                        <td>{formatDate(user.createdAt) ?? "—"}</td>
                        <td>{formatDate(user.lastSignInAt, true) ?? "Never"}</td>
                        <td>{formatDate(user.emailConfirmedAt) ?? "Not confirmed"}</td>
                        <td>
                          {isSelf ? (
                            <span className="admin-help-text">Current session</span>
                          ) : (
                            <div className="admin-table-actions">
                              <button
                                type="button"
                                className="admin-text-action"
                                onClick={() => openRoleConfirm(user, !isActiveAdmin)}
                                aria-label={isActiveAdmin ? `Revoke admin for ${label}` : `Make ${label} admin`}
                              >
                                {isActiveAdmin ? "Revoke admin" : "Make admin"}
                              </button>
                              <button
                                type="button"
                                className="admin-text-action admin-text-action-danger"
                                onClick={() => openConfirm(user)}
                                aria-label={`Delete ${label}`}
                              >
                                Delete
                              </button>
                            </div>
                          )}
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
            <AdminPagination page={currentPage} pageSize={USERS_PAGE_SIZE} totalItems={filtered.length} onPageChange={setPage} />
          </>
        )}
      </section>

      {pendingRole && (
        <AdminConfirmDialog
          titleId="admin-role-user-title"
          title={pendingRole.nextAdmin ? "Grant administrator access?" : "Revoke administrator access?"}
          confirmLabel={pendingRole.nextAdmin ? "Make admin" : "Revoke admin"}
          busyLabel="Updating…"
          busy={isUpdatingRole}
          error={roleError}
          warning={pendingRole.nextAdmin ? {
            title: "Full directory permissions",
            detail: "Administrators can publish, edit, and delete directory records, faculty profiles, processes, and accounts.",
          } : null}
          onCancel={closeRoleConfirm}
          onConfirm={() => void confirmRoleChange()}
        >
          Are you sure you want to {pendingRole.nextAdmin ? "grant administrator access to" : "revoke administrator access from"}{" "}
          <strong>{pendingRole.user.email || pendingRole.user.id}</strong>?
        </AdminConfirmDialog>
      )}

      {pendingDelete && (
        <AdminConfirmDialog
          titleId="admin-delete-user-title"
          title="Delete account?"
          confirmLabel="Delete account"
          busyLabel="Deleting…"
          busy={isDeleting}
          error={deleteError}
          warning={pendingDelete.isAdmin && pendingDelete.isActive ? {
            title: "Active administrator account",
            detail: "Deleting this account will immediately revoke its WayFinder admin access.",
          } : null}
          onCancel={closeConfirm}
          onConfirm={() => void confirmDelete()}
        >
          Are you sure you want to delete <strong>{pendingDelete.email || pendingDelete.id}</strong>? This permanently removes the account from Supabase Auth along with their saved schedule and profile data. This cannot be undone.
        </AdminConfirmDialog>
      )}
    </>
  );
}
