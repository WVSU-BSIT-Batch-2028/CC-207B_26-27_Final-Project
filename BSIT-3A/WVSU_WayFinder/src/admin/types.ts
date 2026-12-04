import type { ProcessGuide } from "../lib/types";

export const ADMIN_PLACE_KINDS = ["office", "room", "building", "college", "unit"] as const;
export type AdminPlaceKind = typeof ADMIN_PLACE_KINDS[number];

export type AdminDataStatus = "demo" | "unverified" | "verified" | "archived";
export type AdminPublicationStatus = Exclude<AdminDataStatus, "demo">;

export interface AdminPlace {
  id: string;
  kind: AdminPlaceKind;
  name: string;
  shortName?: string;
  roomCode?: string;
  floor?: number;
  parentId?: string;
  description?: string;
  photoUrl?: string;
  lng?: number;
  lat?: number;
  status: AdminDataStatus;
  source?: string;
  updatedAt: string;
  updatedAtToken: string;
}

export interface AdminPlaceInput {
  id: string;
  kind: AdminPlaceKind;
  name: string;
  status: AdminPublicationStatus;
  shortName?: string | null;
  roomCode?: string | null;
  floor?: number | null;
  parentId?: string | null;
  description?: string | null;
  photoUrl?: string | null;
  lng?: number | null;
  lat?: number | null;
  source?: string | null;
}

export type AdminFacultyStatus = "demo" | "unverified" | "verified";

/** A faculty row joined to its college/unit and office place records. */
export interface AdminFaculty {
  id: string;
  fullName: string;
  positionTitle?: string;
  collegeId?: string;
  collegeName?: string;
  collegeShortName?: string;
  officeId?: string;
  officeName?: string;
  officeFloor?: number;
  officeBuildingName?: string;
  officialEmail?: string;
  officeHours?: string;
  status: AdminFacultyStatus;
  source?: string;
  verifiedBy?: string;
  verifiedAt?: string;
}

export interface AdminFacultyInput {
  id?: string;
  fullName: string;
  positionTitle?: string;
  collegeId?: string;
  officeId?: string;
  officialEmail?: string;
  officeHours?: string;
  status: AdminFacultyStatus;
  source?: string;
}

export interface AdminProcess extends Omit<ProcessGuide, "isDemo"> {
  revision?: number; archived?: boolean; updatedBy?: string; updatedAt?: string; verifiedBy?: string; verifiedAt?: string; publishedOnce?: boolean;
  status: Exclude<AdminDataStatus, "archived">;
  isPublished: boolean;
}

export interface AdminActivity {
  id: string;
  title: string;
  detail: string;
  time: string;
}

export interface AdminAuthUser {
  id: string;
  email?: string;
}

export interface AdminSession {
  expires_at: number;
  token_type?: string;
  user: AdminAuthUser;
}

export type AdminAuthState = "checking" | "signed-out" | "authenticated" | "not-configured";

/** A read-only account summary. Passwords and account metadata are never sent to the admin dashboard. */
export interface AdminUser {
  id: string;
  email: string;
  createdAt: string | null;
  lastSignInAt: string | null;
  emailConfirmedAt: string | null;
  provider: string;
  isAdmin: boolean;
  isActive: boolean;
}

export interface AuditEntry {
 id: string; occurred_at: string; actor_id: string | null; actor_label: string;
 entity: string; record_id: string; record_label: string; action: string;
 before_data: Record<string, unknown> | null; after_data: Record<string, unknown> | null; transaction_id: string;
}
export interface AuditFilter { before?: string; query?: string; entity?: string; action?: string }

export interface AdminOfficial {
  id: string;
  name: string;
  cred: string | null;
  role: string;
  unit: string;
  phone: string | null;
  tel: string | null;
  source_url: string | null;
  source_checked: string | null;
}

export type AdminOfficialInput =
  Omit<AdminOfficial, "id"> & { id?: string };