import { useRef, type ReactNode } from "react";
import AdminIcon from "./AdminIcon";
import { useDialogAccessibility } from "./useDialogAccessibility";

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
  const dialogRef = useRef<HTMLElement>(null);
  useDialogAccessibility(dialogRef, { onClose: onCancel, disabled: busy, autoFocusFirst: true });

  return (
    <div className="admin-modal-backdrop" role="presentation" onClick={busy ? undefined : onCancel}>
      <section
        ref={dialogRef}
        tabIndex={-1}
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
        <div className="admin-modal-copy">{children}</div>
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
