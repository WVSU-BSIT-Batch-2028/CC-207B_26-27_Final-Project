import { useEffect, useMemo, useRef, useState, type FormEvent } from "react";
import type { AdminFaculty, AdminFacultyInput, AdminFacultyStatus } from "../AdminData";
import { useAdminData, kindLabels, statusLabels } from "../AdminData";
import AdminIcon from "./AdminIcon";
import { useDialogAccessibility } from "./useDialogAccessibility";

interface Props {
  onClose: () => void;
  faculty?: AdminFaculty | null;
}

interface FormState {
  fullName: string;
  positionTitle: string;
  collegeId: string;
  officeId: string;
  officialEmail: string;
  officeHours: string;
  source: string;
  status: AdminFacultyStatus;
}

function emptyForm(): FormState {
  return {
    fullName: "",
    positionTitle: "",
    collegeId: "",
    officeId: "",
    officialEmail: "",
    officeHours: "",
    source: "",
    status: "unverified",
  };
}

function fromFaculty(faculty: AdminFaculty): FormState {
  return {
    fullName: faculty.fullName,
    positionTitle: faculty.positionTitle ?? "",
    collegeId: faculty.collegeId ?? "",
    officeId: faculty.officeId ?? "",
    officialEmail: faculty.officialEmail ?? "",
    officeHours: faculty.officeHours ?? "",
    source: faculty.source ?? "",
    status: faculty.status,
  };
}

function editedText(value: string, original?: string): string | undefined {
  return value === (original ?? "") ? original : value.trim() || undefined;
}

export default function FacultyFormDrawer({ onClose, faculty }: Props) {
  const { places, saveFaculty } = useAdminData();
  const [form, setForm] = useState<FormState>(() => faculty ? fromFaculty(faculty) : emptyForm());
  const [error, setError] = useState("");
  const [saving, setSaving] = useState(false);
  const isEditing = Boolean(faculty);
  const drawerRef = useRef<HTMLElement>(null);
  function handleClose() {
    if (!saving) onClose();
  }
  useDialogAccessibility(drawerRef, { onClose: handleClose, disabled: saving });

  useEffect(() => {
    setForm(faculty ? fromFaculty(faculty) : emptyForm());
    setError("");
  }, [faculty]);

  const colleges = useMemo(
    () => places.filter((place) => place.kind === "college" || place.kind === "unit" || place.id === faculty?.collegeId)
      .sort((a, b) => a.name.localeCompare(b.name)),
    [places, faculty?.collegeId],
  );
  const offices = useMemo(
    () => places.filter((place) => place.kind === "office" || place.kind === "room" || place.id === faculty?.officeId)
      .sort((a, b) => a.name.localeCompare(b.name)),
    [places, faculty?.officeId],
  );
  const selectedCollege = places.find((place) => place.id === form.collegeId);
  const selectedOffice = places.find((place) => place.id === form.officeId);
  const officeBuilding = selectedOffice?.parentId ? places.find((place) => place.id === selectedOffice.parentId) : undefined;
  const unverifiedLinkWarning = form.status === "verified" && (
    (selectedCollege && selectedCollege.status !== "verified")
    || (selectedOffice && selectedOffice.status !== "verified")
  );

  function update<K extends keyof FormState>(key: K, value: FormState[K]) {
    setForm((current) => ({ ...current, [key]: value }));
  }

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (saving) return;

    const fullName = form.fullName === faculty?.fullName ? form.fullName : form.fullName.trim();
    if (!fullName.trim()) {
      setError("Enter the faculty member's full name.");
      return;
    }
    if (form.officialEmail !== (faculty?.officialEmail ?? "") && form.officialEmail.trim()
        && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(form.officialEmail.trim())) {
      setError("Enter a valid official email address.");
      return;
    }
    if (form.status === "verified" && !form.source.trim()) {
      setError("Add an information source before publishing this faculty profile.");
      return;
    }

    const input: AdminFacultyInput = {
      id: faculty?.id,
      fullName,
      positionTitle: editedText(form.positionTitle, faculty?.positionTitle),
      collegeId: form.collegeId || undefined,
      officeId: form.officeId || undefined,
      officialEmail: editedText(form.officialEmail, faculty?.officialEmail),
      officeHours: editedText(form.officeHours, faculty?.officeHours),
      source: editedText(form.source, faculty?.source),
      status: form.status,
    };

    setSaving(true);
    setError("");
    try {
      await saveFaculty(input, isEditing);
      onClose();
    } catch (saveError) {
      setError(saveError instanceof Error ? saveError.message : "Unable to save this faculty profile to Supabase.");
    } finally {
      setSaving(false);
    }
  }

  const previewName = form.fullName.trim() || "Faculty name";
  const previewPosition = form.positionTitle.trim() || "Position not specified";
  const previewCollege = selectedCollege?.name || "College not assigned";
  const previewOffice = selectedOffice?.name || "Office location unconfirmed";

  return (
    <div className="admin-drawer-backdrop" role="presentation" onMouseDown={(event) => {
      if (event.target === event.currentTarget) handleClose();
    }}>
      <section ref={drawerRef} className="admin-drawer" role="dialog" aria-modal="true" aria-labelledby="admin-faculty-drawer-title">
        <header className="admin-drawer-header">
          <div>
            <h2 id="admin-faculty-drawer-title">{isEditing ? "Edit faculty profile" : "Add faculty member"}</h2>
            <p>{isEditing ? "Update faculty directory information" : "Create a new faculty directory record"}</p>
          </div>
          <button type="button" className="admin-icon-button" onClick={handleClose} disabled={saving} aria-label="Close form">
            <AdminIcon name="close" size={22} />
          </button>
        </header>

        <div className="admin-drawer-body">
          <form id="admin-faculty-form" className="admin-place-form" onSubmit={submit}>
            <label className="admin-field">
              <span className="admin-field-label">Full name <em>Required</em></span>
              <input autoFocus required value={form.fullName} onChange={(event) => update("fullName", event.target.value)} placeholder="e.g. Juan Dela Cruz" />
            </label>

            <label className="admin-field">
              <span className="admin-field-label">Position / designation <em>Optional</em></span>
              <input value={form.positionTitle} onChange={(event) => update("positionTitle", event.target.value)} placeholder="e.g. Instructor I, Associate Professor" />
            </label>

            <div className="admin-form-grid">
              <label className="admin-field">
                <span className="admin-field-label">College / unit <em>Optional</em></span>
                <select value={form.collegeId} onChange={(event) => update("collegeId", event.target.value)}>
                  <option value="">Choose a college or unit</option>
                  {colleges.map((place) => <option key={place.id} value={place.id}>{place.name}{place.shortName ? ` (${place.shortName})` : ""}{place.status !== "verified" ? ` · ${statusLabels[place.status]}` : ""}</option>)}
                </select>
              </label>
              <label className="admin-field">
                <span className="admin-field-label">Office location <em>Optional</em></span>
                <select value={form.officeId} onChange={(event) => update("officeId", event.target.value)}>
                  <option value="">Choose an office</option>
                  {offices.map((place) => {
                    const parent = place.parentId ? places.find((item) => item.id === place.parentId) : undefined;
                    return <option key={place.id} value={place.id}>{place.name}{place.kind === "room" ? ` · ${kindLabels.room}` : ""}{parent ? ` · ${parent.name}` : ""}{place.status !== "verified" ? ` · ${statusLabels[place.status]}` : ""}</option>;
                  })}
                </select>
              </label>
            </div>

            <label className="admin-field">
              <span className="admin-field-label">Official email <em>Optional</em></span>
              <input type="email" value={form.officialEmail} onChange={(event) => update("officialEmail", event.target.value)} placeholder="name@wvsu.edu.ph" />
            </label>

            <label className="admin-field">
              <span className="admin-field-label">Office / consultation hours <em>Optional</em></span>
              <textarea rows={3} value={form.officeHours} onChange={(event) => update("officeHours", event.target.value)} placeholder="e.g. Monday–Wednesday, 9:00 AM–12:00 PM" />
            </label>

            <label className="admin-field">
              <span className="admin-field-label">Information source <em>{form.status === "verified" ? "Required to publish" : "Optional until verification"}</em></span>
              <input value={form.source} onChange={(event) => update("source", event.target.value)} placeholder="e.g. Official WVSU faculty directory / college confirmation" />
            </label>

            <div className="admin-field">
              <span className="admin-field-label">Publication status</span>
              <div className="admin-status-tabs admin-faculty-status-tabs" role="group" aria-label="Publication status">
                <button type="button" aria-pressed={form.status === "demo"} className={form.status === "demo" ? "selected" : ""} onClick={() => update("status", "demo")}>Sample</button>
                <button type="button" aria-pressed={form.status === "unverified"} className={form.status === "unverified" ? "selected" : ""} onClick={() => update("status", "unverified")}>Needs review</button>
                <button type="button" aria-pressed={form.status === "verified"} className={form.status === "verified" ? "selected status-verified" : ""} onClick={() => update("status", "verified")}>Published</button>
              </div>
              <p className="admin-help-text">
                {form.status === "verified"
                  ? "This profile will appear in student faculty search. Supabase records the verifying administrator and timestamp."
                  : "This profile remains hidden from students until an administrator verifies it."}
              </p>
              {unverifiedLinkWarning && (
                <p className="admin-help-text" role="note">Selected college or office is not published yet, so students will not see that location until it is published.</p>
              )}
            </div>

            {error && <p className="admin-form-error" role="alert">{error}</p>}
          </form>

          <aside className="admin-student-preview admin-faculty-preview">
            <div className="admin-preview-heading">
              <strong>Student profile preview</strong>
              <span>Preview only</span>
            </div>
            <div className="admin-faculty-preview-card">
              <div className="admin-faculty-avatar"><AdminIcon name="faculty" size={30} /></div>
              <span className="admin-phone-kind">FACULTY</span>
              <h3>{previewName}</h3>
              <p className="admin-faculty-preview-position">{previewPosition}</p>
              <div className="admin-faculty-preview-detail">
                <span>COLLEGE / UNIT</span>
                <strong>{previewCollege}</strong>
              </div>
              <div className="admin-faculty-preview-detail">
                <span>OFFICE</span>
                <strong>{previewOffice}</strong>
                {officeBuilding && <small>{officeBuilding.name}{selectedOffice?.floor != null ? ` · Floor ${selectedOffice.floor}` : ""}</small>}
              </div>
              {form.officialEmail.trim() && <div className="admin-faculty-preview-email">{form.officialEmail.trim()}</div>}
              {form.officeHours.trim() && <div className="admin-faculty-preview-hours">{form.officeHours.trim()}</div>}
            </div>
            <div className={`admin-preview-notice${form.status === "verified" ? " published" : ""}`}>
              <AdminIcon name={form.status === "verified" ? "check" : "alert"} size={16} />
              <span>{form.status === "verified" ? "Marked for publication after saving." : "Hidden from students until verified."}</span>
            </div>
          </aside>
        </div>

        <footer className="admin-drawer-footer">
          <span>Faculty records are saved directly to Supabase.</span>
          <button type="button" className="admin-button admin-button-outline" onClick={handleClose} disabled={saving}>Cancel</button>
          <button type="submit" form="admin-faculty-form" className="admin-button admin-button-primary" disabled={saving}>
            <AdminIcon name="check" size={17} /> {saving ? "Saving…" : "Save faculty"}
          </button>
        </footer>
      </section>
    </div>
  );
}
