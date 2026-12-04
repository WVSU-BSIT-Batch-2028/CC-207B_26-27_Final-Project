import { useEffect, useEffectEvent, useState, type FormEvent } from "react";
import { NavLink, Outlet, useLocation, useNavigate } from "react-router-dom";
import { AdminDataProvider, useAdminData } from "../AdminData";
import type { AdminIconName } from "./AdminIcon";
import AdminIcon from "./AdminIcon";
import AdminLoginPage from "./AdminLoginPage";

const mainLinks: { to: string; label: string; icon: AdminIconName; end?: boolean }[] = [
  { to: "/admin", label: "Overview", icon: "overview", end: true },
  { to: "/admin/directory", label: "Directory", icon: "directory" },
  { to: "/admin/users", label: "Users", icon: "faculty" },
];

const manageLinks: { to: string; label: string; icon: AdminIconName; kind?: string; faculty?: boolean }[] = [
  { to: "/admin/offices", label: "Offices", icon: "office", kind: "office" },
  { to: "/admin/rooms", label: "Rooms", icon: "rooms", kind: "room" },
  { to: "/admin/processes", label: "Processes", icon: "processes" },
  { to: "/admin/buildings", label: "Buildings", icon: "building", kind: "building" },
  { to: "/admin/faculty", label: "Faculty", icon: "faculty", faculty: true },
  { to: "/admin/people", label: "WVSU Officials", icon: "officials" },
  { to: "/admin/colleges", label: "Colleges", icon: "college", kind: "college" },
  { to: "/admin/campus-map", label: "Campus map", icon: "map" },
];

function AdminShell() {
  const { pathname, search: urlSearch } = useLocation();
  const navigate = useNavigate();
  const { places, faculties, processCount, loadProcesses, officialCount, loadOfficials, userEmail, logout, refreshPlaces, refreshFaculty, isLoading, error, clearError } = useAdminData();
  const fetchProcessCount = useEffectEvent(() => { void loadProcesses().catch(() => undefined); });
  const fetchOfficialCount = useEffectEvent(() => { void loadOfficials().catch(() => undefined); });
  useEffect(() => {
    fetchProcessCount();
    fetchOfficialCount();
  }, []);
  const [navOpen, setNavOpen] = useState(true);
  const [search, setSearch] = useState(() => new URLSearchParams(urlSearch).get("q") ?? "");
  useEffect(() => {
    if (pathname === "/admin/directory") {
      setSearch(new URLSearchParams(urlSearch).get("q") ?? "");
    }
  }, [pathname, urlSearch]);
  const pageLinks = [...mainLinks, ...manageLinks, {to:"/admin/audit-log",label:"Audit log",icon:"clock" as const}, { to: "/admin/settings", label: "Settings", icon: "settings" as const }];
  const page = pageLinks.find((item) => item.to === pathname || (item.to !== "/admin" && pathname.startsWith(`${item.to}/`)));
  const pageTitle = page?.label ?? "Overview";

  function submitSearch(event: FormEvent) {
    event.preventDefault();
    const trimmed = search.trim();
    navigate(trimmed ? `/admin/directory?q=${encodeURIComponent(trimmed)}` : "/admin/directory");
  }

  function countFor(kind?: string) {
    if (!kind) return places.length;
    return places.filter((place) => place.kind === kind).length;
  }

  return (
    <div className={`admin-shell${navOpen ? "" : " admin-nav-closed"}`}>
      <aside id="admin-navigation" className="admin-sidebar" hidden={!navOpen}>
        <div className="admin-brand">
          <img className="admin-emblem" src="/wf/emblem-white.png" alt="" width={460} height={460} /><img className="admin-logo-lockup admin-logo-white" src="/wf/logo-lockup-white.png" alt="WVSU WayFinder" width={881} height={399} />
          <span>Admin</span>
        </div>

        <nav className="admin-nav" aria-label="Admin navigation">
          <div className="admin-nav-group">
            {mainLinks.map((item) => (
              <NavLink key={item.to} to={item.to} end={item.end} className={({ isActive }) => `admin-nav-link${isActive ? " active" : ""}`}>
                <AdminIcon name={item.icon} />
                <span>{item.label}</span>
                {item.to === "/admin/directory" && <span className="admin-nav-count">{countFor()}</span>}
              </NavLink>
            ))}
          </div>

          <div className="admin-nav-label">Manage</div>
          <div className="admin-nav-group">
            {manageLinks.map((item) => (
              <NavLink key={item.to} to={item.to} className={({ isActive }) => `admin-nav-link${isActive ? " active" : ""}`}>
                <AdminIcon name={item.icon} />
                <span>{item.label}</span>
                {item.kind && <span className="admin-nav-count">{countFor(item.kind)}</span>}
                {item.faculty && <span className="admin-nav-count">{faculties.length}</span>}
                {item.to === "/admin/people" && <span className="admin-nav-count" title={officialCount === null ? "Count unavailable until records load" : "Total WVSU officials"}>{officialCount ?? "—"}</span>}
                {item.to === "/admin/processes" && <span className="admin-nav-count" title={processCount === null ? "Count unavailable until records load" : "Total process guides"}>{processCount ?? "—"}</span>}
              </NavLink>
            ))}
          </div>

          <div className="admin-nav-label">System</div>
          <NavLink to="/admin/audit-log" className={({isActive}) => `admin-nav-link${isActive ? " active" : ""}`}><AdminIcon name="clock" /><span>Audit log</span></NavLink>
          <NavLink to="/admin/settings" className={({ isActive }) => `admin-nav-link${isActive ? " active" : ""}`}>
            <AdminIcon name="settings" />
            <span>Settings</span>
          </NavLink>
        </nav>

        <div className="admin-account">
          <div className="admin-avatar">AD</div>
          <div className="admin-account-details">
            <strong>Administrator</strong>
            <span title={userEmail}>{userEmail}</span>
            <small><i /> {isLoading ? "Syncing records…" : error ? "Sync needs attention" : "Connected"}</small>
          </div>
          <button type="button" className="admin-signout" onClick={() => void logout()} title="Sign out" aria-label="Sign out">
            Sign out
          </button>
        </div>
      </aside>

      <div className="admin-main">
        <header className="admin-topbar">
          <button type="button" className="admin-button admin-button-outline" aria-label={navOpen ? "Close navigation" : "Open navigation"} title={navOpen ? "Close navigation" : "Open navigation"} aria-controls="admin-navigation" aria-expanded={navOpen} onClick={() => setNavOpen(!navOpen)}><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true"><rect x="3" y="4" width="18" height="16" rx="2"/><path d="M9 4v16"/></svg></button>
          <div className="admin-breadcrumb">
            <span>WayFinder Admin</span>
            <span className="admin-breadcrumb-separator">/</span>
            <strong>{pageTitle}</strong>
          </div>
          <form className="admin-global-search" onSubmit={submitSearch}>
            <AdminIcon name="search" size={19} />
            <input
              type="search"
              value={search}
              onChange={(event) => { const value=event.target.value;setSearch(value);if(pathname==="/admin/directory"){const p=new URLSearchParams(urlSearch);value?p.set("q",value):p.delete("q");navigate({pathname,search:p.toString()},{replace:true});} }}
              placeholder="Search all locations — press Enter"
              aria-label="Search admin directory"
            />
            {search && <button className="admin-close-button" type="button" aria-label="Clear global search" onClick={()=>{setSearch("");if(pathname==="/admin/directory"){const p=new URLSearchParams(urlSearch);p.delete("q");navigate({pathname,search:p.toString()},{replace:true});}}}>×</button>}
          </form>
          <button type="button" className="admin-button admin-button-outline admin-topbar-signout" onClick={() => void logout()}>
            Sign out
          </button>
        </header>

        {error && (
          <div className="admin-connection-error" role="alert">
            <AdminIcon name="alert" size={17} />
            <span>{error}</span>
            <button type="button" onClick={() => { clearError(); void Promise.all([refreshPlaces(), refreshFaculty()]).catch(() => undefined); }}>Retry</button>
          </div>
        )}

        {isLoading && <div className="admin-loading-strip">Syncing directory records with Supabase…</div>}
        <main className="admin-content">
          <Outlet />
        </main>
      </div>
    </div>
  );
}

function AdminGate() {
  const { authState } = useAdminData();
  if (authState === "checking") {
    return <main className="admin-auth-loading"><span className="admin-spinner" /> Checking administrator session…</main>;
  }
  if (authState === "signed-out" || authState === "not-configured") return <AdminLoginPage />;
  return <AdminShell />;
}

export default function AdminLayout() {
  return (
    <AdminDataProvider>
      <AdminGate />
    </AdminDataProvider>
  );
}
