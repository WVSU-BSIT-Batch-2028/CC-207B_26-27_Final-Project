import type { AuditEntry, AuditFilter } from "./types";
import { createContext, useContext, useEffect, useRef, useState, type PropsWithChildren } from "react";
import {
  ADMIN_SESSION_STORAGE_KEY,
  AdminAccessError,
  fetchAdminOfficials,
  saveAdminOfficial,
  deleteAdminOfficial,
  authorizeWayfinderAdmin,
  deleteAdminFaculty,
  deleteAdminPlace,
  deleteAdminProcess,
  setAdminRole,
  fetchMapRecords,
  saveMapRecord,
  deleteAdminUser,
  deleteBuildingPhoto,
  deleteProcessDocument,
  fetchAdminFaculty,
  fetchAdminAudit,
  fetchAdminPlaces,
  fetchAdminProcesses,
  fetchAdminUsers,
  isAdminSupabaseConfigured,
  readStoredAdminSession,
  uploadBuildingPhoto,
  uploadProcessDocument,
  restoreWayfinderAdminSession,
  saveAdminFaculty,
  saveAdminProcess,
  saveAdminPlace,
  setAdminUserRole,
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
import type { ProcessDocument } from "../lib/types";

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
  officialCount: number | null;
  saveOfficial: (official: AdminOfficialInput) => Promise<string>;
  deleteOfficial: (id: string, label?: string) => Promise<void>;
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
  deleteProcess: (processId: string, label?: string, documentPaths?: string[]) => Promise<void>;
  uploadProcessDocument: (processId: string, file: File, label?: string) => Promise<ProcessDocument>;
  deleteProcessDocument: (document: ProcessDocument) => Promise<void>;
  processCount: number | null;
  loadProcesses: () => Promise<AdminProcess[]>;
  /** Loads the account list on demand. The Users page owns the result, so the global refresh does not depend on it. */
  loadUsers: () => Promise<AdminUser[]>;
  /** Grants or revokes administrator access for another user account. */
  setUserAdminRole: (userId: string, isAdmin: boolean, label?: string) => Promise<boolean>;
  /** Permanently deletes another user account from Supabase Auth. */
  deleteUser: (userId: string, label?: string) => Promise<void>;
  /** Uploads a building photo for the given place and returns its public URL. */
  uploadPhoto: (placeId: string, file: File) => Promise<string>;
  /** Deletes an unsaved building photo upload if created during this editing session. */
  deletePhoto: (publicUrl: string) => Promise<void>;
  savePlace: (place: AdminPlaceInput, expectedUpdatedAt: string | null) => Promise<void>;
  deletePlace: (placeId: string, label?: string, photoUrl?: string) => Promise<void>;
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
  const [officialCount, setOfficialCount] = useState<number | null>(null);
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

  async function withSession<T>(run: (current: AdminSession) => Promise<T>): Promise<T> {
    const current = await getUsableSession();
    try {
      return await run(current);
    } catch (callError) {
      if (callError instanceof AdminAccessError && sessionRef.current?.user.id === current.user.id) {
        void logout();
      }
      throw callError;
    }
  }

  async function loadPlaces(activeSession: AdminSession) {
    const rows = await fetchAdminPlaces(activeSession);
    if (sessionRef.current?.user.id === activeSession.user.id) setPlaces(rows);
    return rows;
  }

  async function loadFaculty(activeSession: AdminSession) {
    const rows = await fetchAdminFaculty(activeSession);
    if (sessionRef.current?.user.id === activeSession.user.id) setFaculties(rows);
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
          const denied = [placeResult, facultyResult].some((r) => r.status === "rejected" && r.reason instanceof AdminAccessError);
          if (denied) {
            void logout();
            return;
          }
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
    function onStorage(event: StorageEvent) {
      if (event.key !== ADMIN_SESSION_STORAGE_KEY) return;
      const synced = readStoredAdminSession();
      if (!synced) {
        sessionRef.current = null;
        setSession(null);
        setPlaces([]);
        setProcessCount(null);
        setFaculties([]);
        setActivities([]);
        setAuthState("signed-out");
      }
    }
    window.addEventListener("storage", onStorage);
    return () => {
      active = false;
      window.removeEventListener("storage", onStorage);
    };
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
      setIsLoading(true);
      const rows = await withSession((current) => loadPlaces(current));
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
      setIsLoading(true);
      const rows = await withSession((current) => loadFaculty(current));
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
      await withSession(async (current) => {
        await saveAdminPlace(current, place, expectedUpdatedAt);
        setActivities((currentActivities) => [
          activity(`${expectedUpdatedAt === null ? "Added" : "Updated"} ${place.name}`, `${place.kind} · ${place.status} · Saved to Supabase`),
          ...currentActivities,
        ].slice(0, 8));
        await loadPlaces(current).catch((reloadError: unknown) => {
          setError(`Place saved. Refresh failed. ${errorMessage(reloadError)}`);
        });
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
      await withSession(async (current) => {
        await saveAdminFaculty(current, faculty, isEditing);
        setActivities((currentActivities) => [
          activity(`${isEditing ? "Updated" : "Added"} ${faculty.fullName}`, `Faculty · ${faculty.status} · Saved to Supabase`),
          ...currentActivities,
        ].slice(0, 8));
        await loadFaculty(current).catch((reloadError: unknown) => {
          setError(`Faculty record saved. Refresh failed. ${errorMessage(reloadError)}`);
        });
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
      await withSession(async (current) => {
        await deleteAdminFaculty(current, facultyId);
        setActivities((currentActivities) => [
          activity("Deleted faculty", `${label || facultyId} · Removed from Supabase`),
          ...currentActivities,
        ].slice(0, 8));
        await loadFaculty(current).catch((reloadError: unknown) => {
          setError(`Faculty record deleted. Refresh failed. ${errorMessage(reloadError)}`);
        });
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
      await withSession(async (current) => {
        await deleteAdminUser(current, userId);
        setActivities((currentActivities) => [
          activity("Deleted account", `${label || userId} · Removed from Supabase`),
          ...currentActivities,
        ].slice(0, 8));
      });
    } catch (deleteError) {
      const message = errorMessage(deleteError);
      setError(message);
      throw deleteError;
    }
  }

  async function deletePlace(placeId: string, label?: string, photoUrl?: string) {
    setError("");
    try {
      await withSession(async (current) => {
        await deleteAdminPlace(current, placeId);
        if (photoUrl) await deleteBuildingPhoto(current, photoUrl);
        setActivities((currentActivities) => [
          activity("Deleted location", `${label || placeId} · Removed from Supabase`),
          ...currentActivities,
        ].slice(0, 8));
        await loadPlaces(current).catch((reloadError: unknown) => {
          setError(`Location deleted. Refresh failed. ${errorMessage(reloadError)}`);
        });
      });
    } catch (deleteError) {
      const message = errorMessage(deleteError);
      setError(message);
      throw deleteError;
    }
  }

  async function deleteProcess(processId: string, label?: string, documentPaths: string[] = []) {
    setError("");
    try {
      await withSession(async (current) => {
        await deleteAdminProcess(current, processId, documentPaths);
        setProcessCount((count) => (count != null && count > 0 ? count - 1 : count));
        setActivities((currentActivities) => [
          activity("Deleted draft guide", `${label || processId} · Removed from Supabase`),
          ...currentActivities,
        ].slice(0, 8));
      });
    } catch (deleteError) {
      const message = errorMessage(deleteError);
      setError(message);
      throw deleteError;
    }
  }

  async function setUserAdminRole(userId: string, isAdmin: boolean, label?: string) {
    setError("");
    try {
      return await withSession(async (current) => {
        const result = await setAdminUserRole(current, userId, isAdmin);
        setActivities((currentActivities) => [
          activity(result ? "Granted admin access" : "Revoked admin access", `${label || userId} · Updated in Supabase`),
          ...currentActivities,
        ].slice(0, 8));
        return result;
      });
    } catch (roleError) {
      const message = errorMessage(roleError);
      setError(message);
      throw roleError;
    }
  }

  async function loadOfficials(): Promise<AdminOfficial[]> {
    return withSession(async (current) => {
      const rows = await fetchAdminOfficials(current);
      if (sessionRef.current?.user.id === current.user.id) {
        setOfficialCount(rows.length);
      }
      return rows;
    });
  }

  async function saveOfficial(official: AdminOfficialInput): Promise<string> {
    return withSession(async (current) => {
      const id = await saveAdminOfficial(current, official);
      if (sessionRef.current?.user.id === current.user.id) {
        if (!official.id) setOfficialCount((count) => (count != null ? count + 1 : count));
        setActivities((old) => [activity(`${official.id ? "Updated" : "Added"} ${official.name}`, "WVSU Officials · Saved to Supabase"), ...old].slice(0, 8));
      }
      return id;
    });
  }

  async function deleteOfficial(id: string, label?: string): Promise<void> {
    return withSession(async (current) => {
      await deleteAdminOfficial(current, id);
      if (sessionRef.current?.user.id === current.user.id) {
        setOfficialCount((count) => (count != null && count > 0 ? count - 1 : count));
        setActivities((old) => [activity("Deleted official", `${label || id} · Removed from Supabase`), ...old].slice(0, 8));
      }
    });
  }

  const value: AdminDataValue = {
    loadOfficials,
    officialCount,
    saveOfficial,
    deleteOfficial,
    setUserRole: async (id, active) => withSession((current) => setAdminRole(current, id, active)),
    loadMapRecords: async (table) => withSession((current) => fetchMapRecords(current, table)),
    saveMapRecord: async (table, key, before, values, remove) => withSession((current) => saveMapRecord(current, table, key, before, values, remove)),
    loadAudit: async (filter) => withSession((current) => fetchAdminAudit(current, filter)),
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
    saveProcess: async (guide, mode) => withSession((current) => saveAdminProcess(current, guide, mode)),
    deleteProcess,
    processCount,
    loadProcesses: async () => withSession(async (current) => {
      const rows = await fetchAdminProcesses(current);
      if (sessionRef.current?.user.id === current.user.id) setProcessCount(rows.length);
      return rows;
    }),
    loadUsers: async () => withSession((current) => fetchAdminUsers(current)),
    setUserAdminRole,
    deleteUser,
    uploadPhoto: async (placeId: string, file: File) => withSession((current) => uploadBuildingPhoto(current, placeId, file)),
    deletePhoto: async (publicUrl: string) => withSession((current) => deleteBuildingPhoto(current, publicUrl)),
    uploadProcessDocument: async (processId: string, file: File, label?: string) => withSession((current) => uploadProcessDocument(current, processId, file, label)),
    deleteProcessDocument: async (document: ProcessDocument) => withSession((current) => deleteProcessDocument(current, document)),
    savePlace,
    deletePlace,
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