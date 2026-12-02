import { useEffect, type ReactNode } from "react";
import AdminIcon from "./AdminIcon";

interface AdminConfirmDialogProps {
  titleId: string;
  title: string;
  confirmLabel: string;
  busyLabel: string;
  busy: boolean;
  error?: string;
  warning?: { title: string; detail: string } | null;
  onCancel: () => void;
  onConfirm: () => void;
  children: ReactNode;
}

export default function AdminConfirmDialog({
  titleId,
  title,
  confirmLabel,
  busyLabel,
  busy,
  error,
  warning,
  onCancel,
  onConfirm,
  children,
}: AdminConfirmDialogProps) {
  useEffect(() => {
    function onKeyDown(event: KeyboardEvent) {
      if (event.key === "Escape" && !busy) {
        onCancel();
      }
    }
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [busy, onCancel]);

  return (
    <div className="admin-modal-backdrop" role="presentation" onClick={busy ? undefined : onCancel}>
      <section
        className="admin-modal"
        role="dialog"
        aria-modal="true"
        aria-labelledby={titleId}
        onClick={(event) => event.stopPropagation()}
      >
        <div className="admin-modal-header">
          <h2 id={titleId}>{title}</h2>
          <button
            type="button"
            className="admin-close-button"
            onClick={onCancel}
            disabled={busy}
            aria-label="Close confirmation"
          >
            <AdminIcon name="close" size={18} />
          </button>
        </div>
        <p className="admin-modal-copy">{children}</p>
        {warning && (
          <div className="admin-map-warning" style={{ marginBottom: 0 }}>
            <AdminIcon name="alert" size={18} />
            <div>
              <strong>{warning.title}</strong>
              <span>{warning.detail}</span>
            </div>
          </div>
        )}
        {error && (
          <div className="admin-login-message" role="alert">
            {error}
          </div>
        )}
        <div className="admin-modal-actions">
          <button type="button" className="admin-button admin-button-outline" onClick={onCancel} disabled={busy}>
            Cancel
          </button>
          <button type="button" className="admin-button admin-button-danger" onClick={onConfirm} disabled={busy}>
            {busy ? busyLabel : confirmLabel}
          </button>
        </div>
      </section>
    </div>
  );
}
