import DataTable from "../components/DataTable";
import { useEffect, useMemo, useState } from "react";
import { useAdminData } from "../AdminData";
import type { AdminUser } from "../AdminData";
import AdminConfirmDialog from "../components/AdminConfirmDialog";
import AdminIcon from "../components/AdminIcon";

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
  const { loadUsers, deleteUser, setUserRole, currentUserId } = useAdminData();
  const [role,setRole]=useState("all"),[confirmation,setConfirmation]=useState("all");
  const [roleTarget,setRoleTarget]=useState<AdminUser|null>(null),[roleBusy,setRoleBusy]=useState(false),[roleError,setRoleError]=useState("");
  async function changeRole(){if(!roleTarget)return;setRoleBusy(true);setRoleError("");try{await setUserRole(roleTarget.id,!(roleTarget.isAdmin&&roleTarget.isActive));setRoleTarget(null);await load();setNotice("Administrator access updated.");}catch(e){setRoleError(e instanceof Error?e.message:"Access could not be updated.");}finally{setRoleBusy(false);}}
  const [users, setUsers] = useState<AdminUser[]>([]);
  const [status, setStatus] = useState<"loading" | "ready" | "error">("loading");
  const [error, setError] = useState("");
  const [query, setQuery] = useState("");
  const [pendingDelete, setPendingDelete] = useState<AdminUser | null>(null);
  const [isDeleting, setIsDeleting] = useState(false);
  const [deleteError, setDeleteError] = useState("");
  const [notice, setNotice] = useState("");

  function load() {
    setStatus("loading");
    setError("");
    return loadUsers()
      .then((rows) => {
        setUsers(rows);
        setStatus("ready");
      })
      .catch((failure: unknown) => {
        setError(failure instanceof Error ? failure.message : "The user list could not be loaded.");
        setStatus("error");
      });
  }

  useEffect(() => {
    let active = true;
    loadUsers()
      .then((rows) => {
        if (!active) return;
        setUsers(rows);
        setStatus("ready");
      })
      .catch((failure: unknown) => {
        if (!active) return;
        setError(failure instanceof Error ? failure.message : "The user list could not be loaded.");
        setStatus("error");
      });
    return () => {
      active = false;
    };
    // Load once when the page opens; the Refresh button reloads explicitly.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const filtered = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return users.filter((user) => (!needle || user.email.toLowerCase().includes(needle) || user.id.includes(needle)) && (role === "all" || (role === "admin" ? user.isAdmin && user.isActive : role === "former" ? user.isAdmin && !user.isActive : !user.isAdmin)) && (confirmation === "all" || Boolean(user.emailConfirmedAt) === (confirmation === "confirmed")));
  }, [users, query, role, confirmation]);

  const adminCount = users.filter((user) => user.isAdmin && user.isActive).length;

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
          <input value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Search by email" aria-label="Search users" />
        </label>
        <label>Role <select value={role} onChange={e=>setRole(e.target.value)}><option value="all">All roles</option><option value="admin">Administrator</option><option value="former">Former administrator</option><option value="account">Account</option></select></label>
        <label>Email confirmation <select value={confirmation} onChange={e=>setConfirmation(e.target.value)}><option value="all">All accounts</option><option value="confirmed">Confirmed</option><option value="unconfirmed">Unconfirmed</option></select></label>
      </section>

      <div className="admin-category-toolbar">
        <span className="admin-result-count"><strong>{filtered.length}</strong> of {users.length} accounts</span>
        <span className="admin-help-text">Role changes take effect on the next admin request.</span>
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
          <DataTable rows={filtered} filename="users.csv" exportRow={u=>({...u})} columns={[
            {key:"email",label:"Email",value:u=>u.email || u.id}, {key:"role",label:"Role",value:roleLabel},
            {key:"provider",label:"Sign-in method",value:u=>u.provider},
            {key:"created",label:"Signed up",value:u=>u.createdAt || "",render:u=>formatDate(u.createdAt)},
            {key:"last",label:"Last sign-in",value:u=>u.lastSignInAt || "",render:u=>formatDate(u.lastSignInAt,true) || "Never"},
            {key:"confirmed",label:"Email confirmed",value:u=>u.emailConfirmedAt || "",render:u=>formatDate(u.emailConfirmedAt) || "Not confirmed"},
          ]} actions={u=>u.id===currentUserId?<span>Current session</span>:<><button className="admin-text-action" onClick={()=>{setRoleTarget(u);setRoleError("");}}>{u.isAdmin&&u.isActive?"Revoke admin":"Make admin"}</button><button className="admin-text-action admin-text-action-danger" onClick={()=>openConfirm(u)} aria-label={`Delete ${u.email||u.id}`}>Delete</button></>} />
        )}
      </section>

      {roleTarget && <AdminConfirmDialog titleId="role-title" title={roleTarget.isAdmin&&roleTarget.isActive?"Revoke administrator access?":"Grant administrator access?"} confirmLabel="Confirm role change" busyLabel="Updating…" busy={roleBusy} error={roleError} onCancel={()=>{if(!roleBusy)setRoleTarget(null);}} onConfirm={()=>void changeRole()}><strong>{roleTarget.email || roleTarget.id}</strong> {roleTarget.isAdmin&&roleTarget.isActive?"will lose access to the admin portal. Their account remains available.":"will be able to manage campus records and other accounts."}</AdminConfirmDialog>}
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
