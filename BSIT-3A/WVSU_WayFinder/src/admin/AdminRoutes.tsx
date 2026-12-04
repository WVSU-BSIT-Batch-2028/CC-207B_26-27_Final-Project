import AuditLogPage from "./pages/AuditLogPage";
import PeoplePage from "./pages/PeoplePage";
import { Navigate, Route, Routes } from "react-router-dom";
import AdminLayout from "./components/AdminLayout";
import CampusMapPage from "./pages/CampusMapPage";
import CategoryPage from "./pages/CategoryPage";
import DirectoryPage from "./pages/DirectoryPage";
import FacultyPage from "./pages/FacultyPage";
import OverviewPage from "./pages/OverviewPage";
import ProcessesPage from "./pages/ProcessesPage";
import SettingsPage from "./pages/SettingsPage";
import UsersPage from "./pages/UsersPage";
import "./admin.css";
import "./theme.css";

export default function AdminRoutes() {
  return <Routes>
    <Route path="/admin" element={<AdminLayout />}>
      <Route index element={<OverviewPage />} />
      <Route path="overview" element={<OverviewPage />} />
      <Route path="directory" element={<DirectoryPage />} />
      <Route path="buildings" element={<CategoryPage kind="building" description="Manage campus buildings and their directory details." />} />
      <Route path="rooms" element={<CategoryPage kind="room" description="Manage room codes, floors, and building assignments." />} />
      <Route path="offices" element={<CategoryPage kind="office" description="Manage offices and their campus locations." />} />
      <Route path="colleges" element={<CategoryPage kind="college" description="Manage colleges and their home buildings." />} />
      <Route path="faculty" element={<FacultyPage />} />
      <Route path="processes" element={<ProcessesPage />} />
      <Route path="users" element={<UsersPage />} />
      <Route path="people" element={<PeoplePage />} />
      <Route path="campus-map" element={<CampusMapPage />} />
      <Route path="audit-log" element={<AuditLogPage />} />
      <Route path="settings" element={<SettingsPage />} />
      <Route path="*" element={<Navigate to="/admin" replace />} />
    </Route>
  </Routes>;
}
