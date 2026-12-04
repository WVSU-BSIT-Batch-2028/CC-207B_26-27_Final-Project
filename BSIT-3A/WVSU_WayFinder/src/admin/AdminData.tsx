import type { AuditEntry, AuditFilter } from "./types";
import { createContext, useContext, useEffect, useRef, useState, type PropsWithChildren } from "react";
import {
  AdminAccessError,
  fetchAdminOfficials,
  saveAdminOfficial,
  deleteAdminOfficial,
  authorizeWayfinderAdmin,
  deleteAdminFaculty,
  deleteAdminPlace, setAdminRole, fetchMapRecords, saveMapRecord,
  deleteAdminUser,
  fetchAdminFaculty,
  fetchAdminAudit,
  fetchAdminPlaces,
  fetchAdminProcesses,
  fetchAdminUsers,
  isAdminSupabaseConfigured,
  uploadBuildingPhoto,
  restoreWayfinderAdminSession,
  saveAdminFaculty,
  saveAdminProcess,
  saveAdminPlace,
  signInWayfinderAdmin,
  signOutWayfinderAdmin,
  storeAdminSession,
} from "./adminApi";
import type {
  AdminActivity,
  AdminOfficial,
  AdminOfficialInput,
  AdminAuthState,
  AdminDataStatus,
  AdminFaculty,
  AdminFacultyInput,
  AdminFacultyStatus,
  AdminPlace,
  AdminPlaceInput,
  AdminPlaceKind,
  AdminProcess,
  AdminSession,
  AdminUser,
} from "./types";

export type {
  AdminOfficial,
  AdminOfficialInput,
  AdminActivity,
  AdminDataStatus,
  AdminFaculty,
  AdminFacultyInput,
  AdminFacultyStatus,
  AdminPlace,
  AdminPlaceInput,
  AdminPlaceKind,
  AdminPublicationStatus,
  AdminUser,
} from "./types";

interface AdminDataValue {
  loadOfficials: () => Promise<AdminOfficial[]>;
  saveOfficial: (official: AdminOfficialInput) => Promise<string>;
  deleteOfficial: (id: string, label?: string) => Promise<void>;
  deletePlace: (place: AdminPlace) => Promise<void>;
  setUserRole: (id:string,active:boolean) => Promise<void>;
  loadMapRecords:(table:string)=>Promise<Record<string,any>[]>;
  saveMapRecord:(table:string,key:string,before:Record<string,any>|null,values:Record<string,any>,remove?:boolean)=>Promise<void>;
  loadAudit: (filter: AuditFilter) => Promise<AuditEntry[]>;
  places: AdminPlace[];
  faculties: AdminFaculty[];
  activities: AdminActivity[];
  authState: AdminAuthState;
  isConfigured: boolean;
  isLoading: boolean;
  currentUserId: string;
  userEmail: string;
  error: string;
  login: (email: string, password: string) => Promise<void>;
  logout: () => Promise<void>;
  refreshPlaces: () => Promise<void>;
  refreshFaculty: () => Promise<void>;
  saveProcess: (guide: AdminProcess, mode: "draft" | "publish" | "archive") => Promise<void>;
  processCount: number | null;
  loadProcesses: () => Promise<AdminProcess[]>;
  /** Loads the account list on demand. The Users page owns the result, so the global refresh does not depend on it. */
  loadUsers: () => Promise<AdminUser[]>;
  /** Permanently deletes another user account from Supabase Auth. */
  deleteUser: (userId: string, label?: string) => Promise<void>;
  /** Uploads a building photo for the given place and returns its public URL. */
  uploadPhoto: (placeId: string, file: File) => Promise<string>;
  savePlace: (place: AdminPlaceInput, expectedUpdatedAt: string | null) => Promise<void>;
  saveFaculty: (faculty: AdminFacultyInput, isEditing: boolean) => Promise<void>;
  deleteFaculty: (facultyId: string, label?: string) => Promise<void>;
  clearError: () => void;
}

const AdminDataContext = createContext<AdminDataValue | null>(null);

function errorMessage(error: unknown): string {
  return error instanceof Error ? error.message : "Something went wrong while contacting Supabase.";
}

function activity(title: string, detail: string): AdminActivity {
  return {
    id: `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`,
    title,
    detail,
    time: new Date().toLocaleTimeString([], { hour: "numeric", minute: "2-digit" }),
  };
}

export function AdminDataProvider({ children }: PropsWithChildren) {
  const [processCount, setProcessCount] = useState<number | null>(null);
  const [places, setPlaces] = useState<AdminPlace[]>([]);
  const [faculties, setFaculties] = useState<AdminFaculty[]>([]);
  const [activities, setActivities] = useState<AdminActivity[]>([]);
  const [authState, setAuthState] = useState<AdminAuthState>("checking");
  const [session, setSession] = useState<AdminSession | null>(null);
  const [isLoading, setIsLoading] = useState(false);
  const [error, setError] = useState("");
  const sessionRef = useRef<AdminSession | null>(null);

  function updateSession(next: AdminSession | null) {
    sessionRef.current = next;
    setSession(next);
    storeAdminSession(next);
  }

  async function getUsableSession(): Promise<AdminSession> {
    const current = sessionRef.current;
    if (!current) throw new Error("Your administrator session has expired. Please sign in again.");
    try {
      const fresh = await authorizeWayfinderAdmin(current);
      if (sessionRef.current?.user.id !== fresh.user.id) throw new Error("Your administrator session has ended.");
      if (fresh !== current && sessionRef.current === current) updateSession(fresh);
      return fresh;
    } catch (sessionError) {
      if (sessionError instanceof AdminAccessError && sessionRef.current === current) void logout();
      throw sessionError;
    }
  }

  async function loadPlaces(activeSession: AdminSession) {
    const rows = await fetchAdminPlaces(activeSession);
    if (sessionRef.current) setPlaces(rows);
    return rows;
  }

  async function loadFaculty(activeSession: AdminSession) {
    const rows = await fetchAdminFaculty(activeSession);
    if (sessionRef.current) setFaculties(rows);
    return rows;
  }

  async function loadAll(activeSession: AdminSession) {
    setIsLoading(true);
    setError("");
    try {
      const [placeResult, facultyResult] = await Promise.allSettled([
        fetchAdminPlaces(activeSession),
        fetchAdminFaculty(activeSession),
      ]);
      if (!sessionRef.current) return;

      const errors: string[] = [];
      if (placeResult.status === "fulfilled") setPlaces(placeResult.value);
      else errors.push(`Directory: ${errorMessage(placeResult.reason)}`);

      if (facultyResult.status === "fulfilled") setFaculties(facultyResult.value);
      else errors.push(`Faculty: ${errorMessage(facultyResult.reason)}`);

      setError(errors.join(" "));
      const placeCount = placeResult.status === "fulfilled" ? placeResult.value.length : 0;
      const facultyCount = facultyResult.status === "fulfilled" ? facultyResult.value.length : 0;
      setActivities([activity("Connected to Supabase", `${placeCount} directory locations and ${facultyCount} faculty records loaded`)]);
    } finally {
      setIsLoading(false);
    }
  }

  useEffect(() => {
    let active = true;

    async function initialize() {
      if (!isAdminSupabaseConfigured) {
        setAuthState("not-configured");
        return;
      }
      try {
        const restored = await restoreWayfinderAdminSession();
        if (!active) return;
        if (!restored) {
          setAuthState("signed-out");
          return;
        }
        updateSession(restored);
        setAuthState("authenticated");
        setIsLoading(true);
        try {
          const [placeResult, facultyResult] = await Promise.allSettled([
            fetchAdminPlaces(restored),
            fetchAdminFaculty(restored),
          ]);
          if (!active) return;
          const errors: string[] = [];
          if (placeResult.status === "fulfilled") setPlaces(placeResult.value);
          else errors.push(`Directory: ${errorMessage(placeResult.reason)}`);
          if (facultyResult.status === "fulfilled") setFaculties(facultyResult.value);
          else errors.push(`Faculty: ${errorMessage(facultyResult.reason)}`);
          setError(errors.join(" "));
          setActivities([activity(
            "Connected to Supabase",
            `${placeResult.status === "fulfilled" ? placeResult.value.length : 0} directory locations and ${facultyResult.status === "fulfilled" ? facultyResult.value.length : 0} faculty records loaded`,
          )]);
        } finally {
          if (active) setIsLoading(false);
        }
      } catch (restoreError) {
        if (active) {
          setError(errorMessage(restoreError));
          setAuthState("signed-out");
        }
      }
    }

    void initialize();
    return () => { active = false; };
    // This is a one-time session restore on provider mount.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  async function login(email: string, password: string) {
    setError("");
    try {
      const next = await signInWayfinderAdmin(email.trim(), password);
      updateSession(next);
      setAuthState("authenticated");
      await loadAll(next);
    } catch (loginError) {
      updateSession(null);
      setAuthState("signed-out");
      throw loginError;
    }
  }

  async function logout() {
    const current = sessionRef.current;
    updateSession(null);
    setPlaces([]);
    setProcessCount(null);
    setFaculties([]);
    setActivities([]);
    setError("");
    setAuthState("signed-out");
    try { await signOutWayfinderAdmin(current); } catch (error) { setError(errorMessage(error)); }
  }

  async function refreshPlaces() {
    setError("");
    try {
      const current = await getUsableSession();
      setIsLoading(true);
      const rows = await loadPlaces(current);
      setActivities((currentActivities) => [activity("Directory refreshed", `${rows.length} locations loaded from Supabase`), ...currentActivities].slice(0, 8));
    } catch (refreshError) {
      const message = errorMessage(refreshError);
      setError(message);
      throw refreshError;
    } finally {
      setIsLoading(false);
    }
  }

  async function refreshFaculty() {
    setError("");
    try {
      const current = await getUsableSession();
      setIsLoading(true);
      const rows = await loadFaculty(current);
      setActivities((currentActivities) => [activity("Faculty refreshed", `${rows.length} faculty records loaded from Supabase`), ...currentActivities].slice(0, 8));
    } catch (refreshError) {
      const message = errorMessage(refreshError);
      setError(message);
      throw refreshError;
    } finally {
      setIsLoading(false);
    }
  }

  async function savePlace(place: AdminPlaceInput, expectedUpdatedAt: string | null) {
    setError("");
    try {
      const current = await getUsableSession();
      await saveAdminPlace(current, place, expectedUpdatedAt);
      setActivities((currentActivities) => [
        activity(`${expectedUpdatedAt === null ? "Added" : "Updated"} ${place.name}`, `${place.kind} · ${place.status} · Saved to Supabase`),
        ...currentActivities,
      ].slice(0, 8));
      await loadPlaces(current).catch((reloadError: unknown) => {
        setError(`Place saved. Refresh failed. ${errorMessage(reloadError)}`);
      });
    } catch (saveError) {
      const message = errorMessage(saveError);
      setError(message);
      throw saveError;
    }
  }

  async function saveFaculty(faculty: AdminFacultyInput, isEditing: boolean) {
    setError("");
    try {
      const current = await getUsableSession();
      await saveAdminFaculty(current, faculty, isEditing);
      setActivities((currentActivities) => [
        activity(`${isEditing ? "Updated" : "Added"} ${faculty.fullName}`, `Faculty · ${faculty.status} · Saved to Supabase`),
        ...currentActivities,
      ].slice(0, 8));
      await loadFaculty(current).catch((reloadError: unknown) => {
        setError(`Faculty record saved. Refresh failed. ${errorMessage(reloadError)}`);
      });
    } catch (saveError) {
      const message = errorMessage(saveError);
      setError(message);
      throw saveError;
    }
  }

  async function deleteFaculty(facultyId: string, label?: string) {
    setError("");
    try {
      const current = await getUsableSession();
      await deleteAdminFaculty(current, facultyId);
      setActivities((currentActivities) => [
        activity("Deleted faculty", `${label || facultyId} · Removed from Supabase`),
        ...currentActivities,
      ].slice(0, 8));
      await loadFaculty(current).catch((reloadError: unknown) => {
        setError(`Faculty record deleted. Refresh failed. ${errorMessage(reloadError)}`);
      });
    } catch (deleteError) {
      const message = errorMessage(deleteError);
      setError(message);
      throw deleteError;
    }
  }

  async function deleteUser(userId: string, label?: string) {
    setError("");
    try {
      const current = await getUsableSession();
      await deleteAdminUser(current, userId);
      setActivities((currentActivities) => [
        activity("Deleted account", `${label || userId} · Removed from Supabase`),
        ...currentActivities,
      ].slice(0, 8));
    } catch (deleteError) {
      const message = errorMessage(deleteError);
      setError(message);
      throw deleteError;
    }
  }

  async function saveOfficial(official: AdminOfficialInput): Promise<string> {
    const current = await getUsableSession();
    const id = await saveAdminOfficial(current, official);
    if (sessionRef.current?.user.id === current.user.id) {
      setActivities(old => [activity(`${official.id ? "Updated" : "Added"} ${official.name}`, "Officials · Saved to Supabase"), ...old].slice(0, 8));
    }
    return id;
  }

  async function deleteOfficial(id: string, label?: string): Promise<void> {
    const current = await getUsableSession();
    await deleteAdminOfficial(current, id);
    if (sessionRef.current?.user.id === current.user.id) {
      setActivities(old => [activity("Deleted official", `${label || id} · Removed from Supabase`), ...old].slice(0, 8));
    }
  }

  const value: AdminDataValue = {
    loadOfficials: async () => fetchAdminOfficials(await getUsableSession()),
    saveOfficial,
    deleteOfficial,
    deletePlace:async place=>{await deleteAdminPlace(await getUsableSession(),place);setPlaces(old=>old.filter(p=>p.id!==place.id));},
    setUserRole:async(id,active)=>{await setAdminRole(await getUsableSession(),id,active);},
    loadMapRecords:async table=>fetchMapRecords(await getUsableSession(),table),
    saveMapRecord:async(table,key,before,values,remove)=>saveMapRecord(await getUsableSession(),table,key,before,values,remove),
    loadAudit: async filter => fetchAdminAudit(await getUsableSession(), filter),
    places,
    faculties,
    activities,
    authState,
    isConfigured: isAdminSupabaseConfigured,
    isLoading,
    currentUserId: session?.user.id ?? "",
    userEmail: session?.user.email ?? "Administrator",
    error,
    login,
    logout,
    refreshPlaces,
    refreshFaculty,
    saveProcess: async (guide, mode) => { await saveAdminProcess(await getUsableSession(), guide, mode); },
    processCount,
    loadProcesses: async () => {
      const rows = await fetchAdminProcesses(await getUsableSession());
      if (sessionRef.current) setProcessCount(rows.length);
      return rows;
    },
    loadUsers: async () => fetchAdminUsers(await getUsableSession()),
    deleteUser,
    uploadPhoto: async (placeId: string, file: File) => uploadBuildingPhoto(await getUsableSession(), placeId, file),
    savePlace,
    saveFaculty,
    deleteFaculty,
    clearError: () => setError(""),
  };

  return <AdminDataContext.Provider value={value}>{children}</AdminDataContext.Provider>;
}

export function useAdminData() {
  const value = useContext(AdminDataContext);
  if (!value) throw new Error("useAdminData must be used inside AdminDataProvider.");
  return value;
}

export const kindLabels: Record<AdminPlaceKind, string> = {
  office: "Office",
  room: "Room",
  building: "Building",
  college: "College",
  unit: "Unit",
};

export const statusLabels: Record<AdminDataStatus, string> = {
  demo: "Sample",
  unverified: "Needs review",
  verified: "Published",
  archived: "Archived",
};

export const facultyStatusLabels: Record<AdminFacultyStatus, string> = {
  demo: "Sample",
  unverified: "Needs review",
  verified: "Published",
};