import { useState } from "react";
import { useAdminData } from "../AdminData";
import type { AdminPlace } from "../types";
import AdminConfirmDialog from "./AdminConfirmDialog";

/** Shared confirmation modal for permanently deleting an unreferenced location record. */
export default function AdminPlaceDeleteDialog({
  place,
  onClose,
  onDeleted,
}: {
  place: AdminPlace;
  onClose: () => void;
  onDeleted: (deleted: AdminPlace) => void;
}) {
  const { deletePlace } = useAdminData();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  async function confirm() {
    if (busy) return;
    setBusy(true);
    setError("");
    try {
      await deletePlace(place.id, place.name, place.photoUrl);
      onDeleted(place);
    } catch (failure: unknown) {
      setError(failure instanceof Error ? failure.message : "The location could not be deleted.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <AdminConfirmDialog
      titleId="admin-delete-place-title"
      title="Delete location?"
      confirmLabel="Delete location"
      busyLabel="Deleting…"
      busy={busy}
      error={error}
      onCancel={() => { if (!busy) onClose(); }}
      onConfirm={() => void confirm()}
    >
      Are you sure you want to delete <strong>{place.name}</strong>? This permanently removes the record from Supabase. Locations referenced by rooms, faculty, process guides, or map features must be unlinked first or archived instead.
    </AdminConfirmDialog>
  );
}
