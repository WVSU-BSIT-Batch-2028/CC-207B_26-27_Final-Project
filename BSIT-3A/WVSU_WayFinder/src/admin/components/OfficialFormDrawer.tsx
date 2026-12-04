import { useRef, useState, type FormEvent } from "react";
import type { AdminOfficial, AdminOfficialInput } from "../AdminData";
import AdminIcon from "./AdminIcon";
import { useDialogAccessibility } from "./useDialogAccessibility";

type Props = {
  official: AdminOfficial | null;
  onClose: () => void;
  onSave: (official: AdminOfficialInput) => Promise<void>;
};

const fields = [
  { key: "name", label: "Full name", required: true, type: "text" },
  { key: "cred", label: "Credentials", required: false, type: "text" },
  { key: "role", label: "Position / designation", required: true, type: "text" },
  { key: "unit", label: "Office / unit", required: true, type: "text" },
  { key: "phone", label: "Displayed phone number", required: false, type: "text" },
  { key: "tel", label: "Dialable number (e.g. +63333200870)", required: false, type: "tel" },
  { key: "source_url", label: "Information source URL", required: false, type: "url" },
  { key: "source_checked", label: "Date source was checked", required: false, type: "date" },
] as const;
type Field = typeof fields[number]["key"];
type FormState = Record<Field, string>;

export default function OfficialFormDrawer({ official, onClose, onSave }: Props) {
  const [form, setForm] = useState<FormState>(() => ({
    name: official?.name ?? "", cred: official?.cred ?? "", role: official?.role ?? "",
    unit: official?.unit ?? "", phone: official?.phone ?? "", tel: official?.tel ?? "",
    source_url: official?.source_url ?? "", source_checked: official?.source_checked ?? "",
  }));
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const drawerRef = useRef<HTMLElement>(null);
  function close() { if (!saving) onClose(); }
  useDialogAccessibility(drawerRef, { onClose: close, disabled: saving });

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (saving) return;
    const optional = (value: string) => value.trim() || null;
    const input: AdminOfficialInput = {
      id: official?.id, name: form.name.trim(), role: form.role.trim(), unit: form.unit.trim(),
      cred: optional(form.cred), phone: optional(form.phone), tel: optional(form.tel),
      source_url: optional(form.source_url), source_checked: optional(form.source_checked),
    };
    if (!input.name || !input.role || !input.unit) {
      setError("Enter the official's name, position and unit."); return;
    }
    setSaving(true); setError("");
    try { await onSave(input); onClose(); }
    catch (failure: unknown) { setError(failure instanceof Error ? failure.message : "Unable to save this official."); }
    finally { setSaving(false); }
  }

  return (
    <div className="admin-drawer-backdrop" role="presentation" onMouseDown={event => { if (event.target === event.currentTarget) close(); }}>
      <section ref={drawerRef} className="admin-drawer" role="dialog" aria-modal="true" aria-labelledby="admin-official-drawer-title">
        <header className="admin-drawer-header">
          <div><h2 id="admin-official-drawer-title">{official ? "Edit official" : "Add official"}</h2><p>Manage university official information.</p></div>
          <button type="button" className="admin-icon-button" onClick={close} disabled={saving} aria-label="Close form"><AdminIcon name="close" size={22} /></button>
        </header>
        <div className="admin-drawer-body">
          <form id="admin-official-form" className="admin-place-form" onSubmit={submit}>
            {fields.map(field => <label className="admin-field" key={field.key}>
              <span className="admin-field-label">{field.label} <em>{field.required ? "Required" : "Optional"}</em></span>
              <input autoFocus={field.key === "name"} type={field.type} required={field.required} value={form[field.key]} disabled={saving} onChange={event => setForm(old => ({ ...old, [field.key]: event.target.value }))} />
            </label>)}
            {error && <p className="admin-form-error" role="alert">{error}</p>}
          </form>
          <aside className="admin-student-preview admin-faculty-preview">
            <div className="admin-preview-heading"><strong>Student profile preview</strong><span>Preview only</span></div>
            <div className="admin-faculty-preview-card">
              <div className="admin-faculty-avatar"><AdminIcon name="officials" size={30} /></div>
              <span className="admin-phone-kind">OFFICIAL</span>
              <h3>{form.name.trim() || "Official name"}</h3>
              {form.cred && <p>{form.cred}</p>}
              <p className="admin-faculty-preview-position">{form.role.trim() || "Position not specified"}</p>
              <div className="admin-faculty-preview-detail"><span>OFFICE / UNIT</span><strong>{form.unit.trim() || "Unit not specified"}</strong></div>
              <div className="admin-faculty-preview-detail"><span>PHONE</span><strong>{form.phone.trim() || "Not listed"}</strong></div>
            </div>
            <p className="admin-help-text">Official directory records are publicly readable. Save only public university contact details.</p>
          </aside>
        </div>
        <footer className="admin-drawer-footer">
          <span>Official records are saved directly to Supabase.</span>
          <button type="button" className="admin-button admin-button-outline" onClick={close} disabled={saving}>Cancel</button>
          <button type="submit" form="admin-official-form" className="admin-button admin-button-primary" disabled={saving}><AdminIcon name="check" size={17} /> {saving ? "Saving…" : "Save official"}</button>
        </footer>
      </section>
    </div>
  );
}