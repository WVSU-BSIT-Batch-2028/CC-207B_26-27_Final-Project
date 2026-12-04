import MapPicker from "./MapPicker";
import { ADMIN_PLACE_KINDS } from "../types";
import { useEffect, useMemo, useRef, useState, type FormEvent } from "react";
import type { AdminPlace, AdminPlaceInput, AdminPlaceKind, AdminPublicationStatus } from "../AdminData";
import { useAdminData, kindLabels, statusLabels } from "../AdminData";
import { normalizeRoomCode } from "../../lib/search";
import AdminIcon from "./AdminIcon";

interface Props {
  onClose: () => void;
  initialKind?: AdminPlaceKind;
  place?: AdminPlace | null;
}

interface FormState {
  kind: AdminPlaceKind;
  name: string;
  shortName: string;
  roomCode: string;
  parentId: string;
  floor: string;
  description: string;
  photoUrl: string;
  lng: string;
  lat: string;
  source: string;
  status: AdminPublicationStatus;
}

function emptyForm(kind: AdminPlaceKind = "building"): FormState {
  return {
    kind, name: "", shortName: "", roomCode: "", parentId: "", floor: "",
    description: "", photoUrl: "", lng: "", lat: "", source: "", status: "unverified",
  };
}

function fromPlace(place: AdminPlace): FormState {
  return {
    kind: place.kind,
    name: place.name,
    shortName: place.shortName ?? "",
    roomCode: place.roomCode ?? "",
    parentId: place.parentId ?? "",
    floor: place.floor == null ? "" : String(place.floor),
    description: place.description ?? "",
    photoUrl: place.photoUrl ?? "",
    lng: place.lng == null ? "" : String(place.lng),
    lat: place.lat == null ? "" : String(place.lat),
    source: place.source ?? "",
    status: place.status === "demo" ? "unverified" : place.status,
  };
}

function changedText(value: string, previous: string): string | null | undefined {
  return value === previous ? undefined : value.trim() || null;
}

function changedNumber(value: string, previous: string): number | null | undefined {
  const change = changedText(value, previous);
  return typeof change === "string" ? Number(change) : change;
}

const kinds = ADMIN_PLACE_KINDS;
const statuses: AdminPublicationStatus[] = ["unverified", "verified", "archived"];

export default function PlaceFormDrawer({ onClose, initialKind = "building", place }: Props) {
  const { places, savePlace, uploadPhoto: uploadPhotoFile } = useAdminData();
  const [form, setForm] = useState<FormState>(() => place ? fromPlace(place) : emptyForm(initialKind));
  const [error, setError] = useState("");
  const [saving, setSaving] = useState(false);
  const [uploading, setUploading] = useState(false);
  const newPlaceId = useRef<string | null>(null);

  // Photos go into the place's own folder. A new place reuses the ID it will be saved with.
  async function uploadPhoto(file: File) {
    const placeId = place?.id ?? (newPlaceId.current ??= `wf-${form.kind}-${crypto.randomUUID()}`);
    setUploading(true);
    setError("");
    try {
      update("photoUrl", await uploadPhotoFile(placeId, file));
    } catch (failure) {
      setError(failure instanceof Error ? failure.message : "The photo could not be uploaded.");
    } finally {
      setUploading(false);
    }
  }

  useEffect(() => {
    setForm(place ? fromPlace(place) : emptyForm(initialKind));
    setError("");
  }, [place, initialKind]);

  const buildings = useMemo(() => places.filter((item) => item.kind === "building"), [places]);
  const parent = places.find((item) => item.id === form.parentId);
  const indoor = form.kind === "room" || form.kind === "office";
  const isEditing = Boolean(place);

  function update<K extends keyof FormState>(key: K, value: FormState[K]) {
    setForm((current) => ({ ...current, [key]: value }));
  }

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (saving) return;
    const previous = place ? fromPlace(place) : emptyForm(initialKind);
    const name = form.name === previous.name ? form.name : form.name.trim();
    if (!name.trim()) {
      setError("Please enter a location name.");
      return;
    }
    if (indoor && !form.parentId) {
      setError(`Choose the building where this ${form.kind} is located.`);
      return;
    }
    if (form.status === "verified" && !form.source.trim()) {
      setError("Add an information source before publishing this place.");
      return;
    }
    if (place && !place.updatedAtToken) {
      setError("This place is missing its update timestamp. Refresh the directory and reopen the editor.");
      return;
    }

    const roomCodeChange = changedText(form.roomCode, previous.roomCode);
    const roomCode = typeof roomCodeChange === "string" ? normalizeRoomCode(roomCodeChange) : roomCodeChange;
    if (roomCode === "") {
      setError("Enter a room code containing letters or numbers, or clear the field.");
      return;
    }
    if (roomCode) {
      const duplicate = places.some((item) => item.roomCode === roomCode && item.id !== place?.id);
      if (duplicate) {
        setError(`The room code ${roomCode} is already used by another record.`);
        return;
      }
    }

    const nextPlace: AdminPlaceInput = {
      id: place?.id ?? (newPlaceId.current ??= `wf-${form.kind}-${crypto.randomUUID()}`),
      kind: form.kind,
      name,
      shortName: changedText(form.shortName, previous.shortName),
      roomCode,
      parentId: changedText(form.parentId, previous.parentId),
      floor: changedNumber(form.floor, previous.floor),
      description: changedText(form.description, previous.description),
      photoUrl: changedText(form.photoUrl, previous.photoUrl),
      lng: changedNumber(form.lng, previous.lng),
      lat: changedNumber(form.lat, previous.lat),
      source: changedText(form.source, previous.source),
      status: form.status,
    };
    setSaving(true);
    setError("");
    try {
      await savePlace(nextPlace, place?.updatedAtToken ?? null);
      onClose();
    } catch (saveError) {
      setError(saveError instanceof Error ? saveError.message : "Unable to save this location to Supabase.");
    } finally {
      setSaving(false);
    }
  }

  const previewTitle = form.name.trim() || "Untitled location";
  const previewKind = kindLabels[form.kind].toUpperCase();
  const previewWhere = parent?.name ?? (form.kind === "building" ? "Campus location" : "Building not selected");

  return (
    <div className="admin-drawer-backdrop" role="presentation" onMouseDown={(event) => {
      if (event.target === event.currentTarget) onClose();
    }}>
      <section className="admin-drawer" role="dialog" aria-modal="true" aria-labelledby="admin-drawer-title">
        <header className="admin-drawer-header">
          <div>
            <h2 id="admin-drawer-title">{isEditing ? `Edit ${kindLabels[form.kind].toLowerCase()}` : `Add ${kindLabels[form.kind].toLowerCase()}`}</h2>
            <p>{isEditing ? "Update this directory record" : "New directory record"}</p>
          </div>
          <button type="button" className="admin-icon-button" onClick={onClose} aria-label="Close form">
            <AdminIcon name="close" size={22} />
          </button>
        </header>

        <div className="admin-drawer-body">
          <form id="admin-place-form" className="admin-place-form" onSubmit={submit}>
            <div className="admin-field">
              <span className="admin-field-label">Type</span>
              <div className="admin-kind-tabs">
                {kinds.map((kind) => (
                  <button key={kind} type="button" className={form.kind === kind ? "selected" : ""} onClick={() => {
                    if (kind === form.kind) return;
                    update("kind", kind);
                    if (form.kind === "room") update("roomCode", "");
                    if (kind === "building") update("parentId", "");
                  }}>
                    {kindLabels[kind]}
                  </button>
                ))}
              </div>
            </div>

            <label className="admin-field">
              <span className="admin-field-label">Name <em>Required</em></span>
              <input autoFocus value={form.name} onChange={(event) => update("name", event.target.value)} placeholder={form.kind === "room" ? "e.g. CICT 305" : form.kind === "building" ? "e.g. College Building" : `Enter ${form.kind} name`} />
            </label>

            <div className="admin-form-grid">
              <label className="admin-field">
                <span className="admin-field-label">Short name <em>Optional</em></span>
                <input value={form.shortName} onChange={(event) => update("shortName", event.target.value)} placeholder="e.g. CICT" />
              </label>
              {form.kind === "room" && (
                <label className="admin-field">
                  <span className="admin-field-label">Room code <em>Optional</em></span>
                  <input value={form.roomCode} onChange={(event) => update("roomCode", event.target.value)} placeholder="e.g. CICT305" />
                </label>
              )}
            </div>

            {(indoor || form.kind === "college" || form.kind === "unit") && (
              <div className="admin-form-grid">
                <label className="admin-field">
                  <span className="admin-field-label">{form.kind === "college" ? "Home building" : "Building"} {indoor && <em>Required</em>}</span>
                  <select value={form.parentId} onChange={(event) => update("parentId", event.target.value)}>
                    <option value="">Choose a building</option>
                    {parent && parent.kind !== "building" && <option value={parent.id}>{parent.name} (current parent)</option>}
                    {buildings.map((building) => <option key={building.id} value={building.id}>{building.name}</option>)}
                  </select>
                </label>
                {indoor && (
                  <label className="admin-field">
                    <span className="admin-field-label">Floor <em>Optional</em></span>
                    <input type="number" min="0" step="1" value={form.floor} onChange={(event) => update("floor", event.target.value)} placeholder="e.g. 3" />
                  </label>
                )}
              </div>
            )}

            <label className="admin-field">
              <span className="admin-field-label">Description <em>Optional</em></span>
              <textarea rows={3} value={form.description} onChange={(event) => update("description", event.target.value)} placeholder="One line that helps students recognize this location" />
            </label>

            {form.kind === "building" && (
              <label className="admin-field">
                <span className="admin-field-label">Upload card photo <em>{uploading ? "Uploading…" : "PNG, JPG or WEBP, up to 4 MB"}</em></span>
                <input type="file" accept="image/png,image/jpeg,image/webp" disabled={uploading || saving} onChange={(event) => {
                  const file = event.target.files?.[0];
                  event.target.value = "";
                  if (file) void uploadPhoto(file);
                }} />
              </label>
            )}

            <div className="admin-field">
              <label className="admin-field-label" htmlFor="admin-place-photo-url">Card photo URL <em>Optional</em></label>
              <div className="admin-photo-url-row">
                <input
                  id="admin-place-photo-url"
                  type="url"
                  value={form.photoUrl}
                  onChange={(event) => update("photoUrl", event.target.value)}
                  placeholder="https://..."
                />
                {form.photoUrl && (
                  <button
                    type="button"
                    className="admin-button admin-button-outline"
                    onClick={() => update("photoUrl", "")}
                    disabled={saving || uploading}
                  >
                    Remove
                  </button>
                )}
              </div>
            </div>

            <div className="admin-field">
              <span className="admin-field-label">Map coordinates <em>Optional</em></span>
              <MapPicker point={form.lng&&form.lat?[Number(form.lng),Number(form.lat)]:undefined} onPick={([lng,lat])=>setForm(previous=>({...previous,lng:lng.toFixed(7),lat:lat.toFixed(7)}))} />
              <div className="admin-form-grid">
                <label className="admin-field">
                  <span className="admin-sub-label">Longitude</span>
                  <input type="number" step="any" value={form.lng} onChange={(event) => update("lng", event.target.value)} placeholder="Longitude" />
                </label>
                <label className="admin-field">
                  <span className="admin-sub-label">Latitude</span>
                  <input type="number" step="any" value={form.lat} onChange={(event) => update("lat", event.target.value)} placeholder="Latitude" />
                </label>
              </div>
            </div>

            <label className="admin-field">
              <span className="admin-field-label">Source / reference <em>{form.status === "verified" ? "Required to publish" : "Optional"}</em></span>
              <input value={form.source} onChange={(event) => update("source", event.target.value)} placeholder="e.g. verified campus document" />
            </label>

            <div className="admin-field">
              <span className="admin-field-label">Publication status</span>
              <div className="admin-status-tabs">
                {statuses.map((status) => (
                  <button key={status} type="button" className={form.status === status ? `selected status-${status}` : ""} onClick={() => update("status", status)}>
                    {statusLabels[status]}
                  </button>
                ))}
              </div>
              <p className="admin-help-text">
                {form.status === "verified" ? "Review the facts and source before saving as published. New or changed facts will be recorded as verified by you." : form.status === "unverified" ? "Needs review records stay hidden from students." : "Archived records are retained for administrators but hidden from students."}
              </p>
            </div>

            {error && <p className="admin-form-error" role="alert">{error}</p>}
          </form>

          <aside className="admin-student-preview">
            <div className="admin-preview-heading">
              <strong>Student view</strong>
              <span>Preview only</span>
            </div>
            <div className="admin-phone">
              <div className="admin-phone-screen">
                {form.photoUrl ? (
                  <img key={form.photoUrl} className="admin-phone-photo" src={form.photoUrl} alt="" onError={(event) => { event.currentTarget.style.display = "none"; }} />
                ) : (
                  <div className="admin-phone-photo admin-phone-photo-empty">No photo yet</div>
                )}
                <span className="admin-phone-kind">{previewKind}</span>
                <h3>{previewTitle}</h3>
                <p>{form.description.trim() || previewWhere}</p>
                {form.kind === "room" && form.roomCode.trim() && <strong className="admin-phone-code">{normalizeRoomCode(form.roomCode)}</strong>}
                {form.floor.trim() && <span className="admin-phone-floor">Floor {form.floor}</span>}
                <div className="admin-phone-button">Directions</div>
              </div>
            </div>
            <div className={`admin-preview-notice ${form.status === "verified" ? "published" : ""}`}>
              {form.status === "verified" ? <AdminIcon name="check" size={16} /> : <AdminIcon name="alert" size={16} />}
              {form.status === "verified" ? "This record will be published to the student directory." : form.status === "archived" ? "This record will be archived and hidden from students." : "This record will remain hidden from students until published."}
            </div>
          </aside>
        </div>

        <footer className="admin-drawer-footer">
          <span>Changes are saved directly to Supabase.</span>
          <button type="button" className="admin-button admin-button-outline" onClick={onClose}>Cancel</button>
          <button type="button" className="admin-button admin-button-primary" disabled={saving || uploading} onClick={() => {
            const formElement = document.querySelector<HTMLFormElement>("#admin-place-form");
            formElement?.requestSubmit();
          }}><AdminIcon name="check" size={17} /> {saving ? "Saving…" : "Save"}</button>
        </footer>
      </section>
    </div>
  );
}
