import { useState } from "react";
import { useAdminData } from "../AdminData";
import AdminIcon from "../components/AdminIcon";

function csvCell(value: unknown) {
  const text = value == null ? "" : String(value);
  const safe = typeof value === "string" && (/^[\s\t\r]*[=+@-]/.test(text) || /^[\t\r]/.test(text)) ? `'${text}` : text;
  return `"${safe.replace(/"/g, '""')}"`;
}

function downloadCsv(filename: string, columns: string[], items: object[]) {
  const rows = items.map((item) =>
    columns.map((column) => csvCell((item as Record<string, unknown>)[column])).join(",")
  );
  const csv = [columns.join(","), ...rows].join("\r\n");
  const blob = new Blob([csv], { type: "text/csv;charset=utf-8;" });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = filename;
  anchor.click();
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
}

export default function SettingsPage() {
  const { places, faculties, loadUsers, userEmail, refreshPlaces, logout, isLoading } = useAdminData();
  const [exportingUsers, setExportingUsers] = useState(false);
  const [exportError, setExportError] = useState("");

  function exportPlacesCsv() {
    downloadCsv(
      "wvsu-wayfinder-directory.csv",
      ["id", "kind", "name", "shortName", "roomCode", "floor", "parentId", "description", "photoUrl", "lng", "lat", "status", "source", "updatedAtToken"],
      places,
    );
  }

  function exportFacultyCsv() {
    downloadCsv(
      "wvsu-wayfinder-faculty.csv",
      ["id", "fullName", "positionTitle", "collegeId", "collegeName", "officeId", "officeName", "officialEmail", "officeHours", "status", "source", "verifiedAt"],
      faculties,
    );
  }

  async function exportUsersCsv() {
    if (exportingUsers) return;
    setExportingUsers(true);
    setExportError("");
    try {
      const users = await loadUsers();
      downloadCsv(
        "wvsu-wayfinder-users.csv",
        ["id", "email", "provider", "isAdmin", "isActive", "createdAt", "lastSignInAt", "emailConfirmedAt"],
        users,
      );
    } catch (failure: unknown) {
      setExportError(failure instanceof Error ? failure.message : "Unable to export users.");
    } finally {
      setExportingUsers(false);
    }
  }

  return (
    <>
      <div className="admin-page-heading">
        <div>
          <h1>Settings</h1>
          <p>Campus information and the connected directory database.</p>
        </div>
        <button type="button" className="admin-button admin-button-outline" disabled={isLoading} onClick={() => void refreshPlaces().catch(() => undefined)}>
          <AdminIcon name="refresh" size={17} /> {isLoading ? "Refreshing…" : "Refresh records"}
        </button>
      </div>

      <section className="admin-panel admin-settings-panel">
        <div className="admin-panel-header"><h2>Campus</h2></div>
        <div className="admin-setting-row"><span>University</span><strong>West Visayas State University</strong></div>
        <div className="admin-setting-row"><span>Campus</span><strong>La Paz Main Campus, Iloilo City</strong></div>
        <div className="admin-setting-row"><span>Student application</span><strong>WVSU WayFinder</strong></div>
      </section>

      <section className="admin-panel admin-settings-panel">
        <div className="admin-panel-header"><h2>Supabase connection</h2></div>
        <div className="admin-setting-row"><span>Connection</span><strong className="admin-connected-label"><i /> Connected</strong></div>
        <div className="admin-setting-row"><span>Signed in as</span><strong>{userEmail}</strong></div>
        <div className="admin-setting-row">
          <span>Session</span>
          <button type="button" className="admin-button admin-button-outline" onClick={() => void logout()}>Sign out</button>
        </div>
        <div className="admin-setting-row"><span>Directory records</span><strong>{places.length}</strong></div>
        <div className="admin-setting-row">
          <span>Download all directory records</span>
          <button type="button" className="admin-button admin-button-outline" onClick={exportPlacesCsv} disabled={!places.length}><AdminIcon name="download" size={17} /> Export CSV</button>
        </div>
        <div className="admin-setting-row">
          <span>Download faculty directory</span>
          <button type="button" className="admin-button admin-button-outline" onClick={exportFacultyCsv} disabled={!faculties.length}><AdminIcon name="download" size={17} /> Export Faculty CSV</button>
        </div>
        <div className="admin-setting-row">
          <span>Download user accounts</span>
          <button type="button" className="admin-button admin-button-outline" onClick={() => void exportUsersCsv()} disabled={exportingUsers}><AdminIcon name="download" size={17} /> {exportingUsers ? "Exporting…" : "Export Users CSV"}</button>
        </div>
        {exportError && (
          <div className="admin-form-error" role="alert">
            <AdminIcon name="alert" size={17} /> {exportError}
          </div>
        )}
      </section>

      <div className="admin-map-warning admin-settings-warning">
        <AdminIcon name="alert" size={18} />
        <div><strong>Database changes are live</strong><span>Publishing or archiving a place updates the live Supabase directory. The map and its floor plans use the bundled campus catalog.</span></div>
      </div>
    </>
  );
}
