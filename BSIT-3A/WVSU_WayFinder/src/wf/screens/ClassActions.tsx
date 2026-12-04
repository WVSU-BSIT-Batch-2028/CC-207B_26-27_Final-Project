/* Class actions on the class screen: change a meeting's day and time, or delete it (one meeting or the whole subject). */
import { useEffect, useId, useRef, useState, type FormEvent, type RefObject, type SyntheticEvent } from "react";
import { useNavigate } from "react-router-dom";
import { day, fmtMin, mins, useWF, type Subject } from "../core";

const pad = (n: number) => String(n).padStart(2, "0");
/** "8:30 AM" -> "08:30" (the value a time input uses). */
const toInput = (t: string) => { const m = mins(t); return `${pad(Math.floor(m / 60))}:${pad(m % 60)}`; };
/** "08:30" -> "8:30 AM" (the app's stored format). */
const fromInput = (v: string) => { const [h, m] = v.split(":").map(Number); return fmtMin(h * 60 + m); };

/** Opens a native modal dialog on mount and restores focus to the opener on close. */
function useModalDialog(ref: RefObject<HTMLDialogElement | null>, close: () => void) {
  useEffect(() => {
    const modal = ref.current!;
    const opener = document.activeElement;
    if (typeof modal.showModal === "function") modal.showModal();
    else modal.setAttribute("open", "");
    modal.querySelector<HTMLElement>("input, select, button")?.focus();
    return () => {
      if (modal.open) modal.close?.();
      if (opener instanceof HTMLElement && opener.isConnected) opener.focus();
    };
  }, []);
  return (event: SyntheticEvent<HTMLDialogElement>) => { event.preventDefault(); close(); };
}

export function MeetingTimeDialog({ subject, index, close }: { subject: Subject; index: number; close: () => void }) {
  const { editMeetingTime } = useWF();
  const nav = useNavigate();
  const meeting = subject.m[index];
  const [weekday, setWeekday] = useState(meeting[0]);
  const [start, setStart] = useState(toInput(meeting[1]));
  const [end, setEnd] = useState(toInput(meeting[2]));
  const [error, setError] = useState(""), [busy, setBusy] = useState(false);
  const dialog = useRef<HTMLDialogElement>(null), title = useId();
  const onCancel = useModalDialog(dialog, close);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    if (!start || !end) return setError("Enter the start and end times.");
    if (mins(fromInput(end)) <= mins(fromInput(start))) return setError("End time must be after the start time.");
    setError("");
    setBusy(true);
    try {
      await editMeetingTime(subject, index, { weekday, start: fromInput(start), end: fromInput(end) });
      close();
      nav("/schedule", { replace: true });
    } catch {
      setError("Could not save. Check your connection and timetable, then try again.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <dialog ref={dialog} className="class-edit-dialog" aria-labelledby={title} onCancel={onCancel}>
      <form className="stack gap-12" onSubmit={submit}>
        <h2 className="h2" id={title}>Day and time for {subject.code}</h2>
        <p className="small">Changes only this meeting. Other meetings of {subject.code} stay the same.</p>
        <label className="pf-f"><span className="label">Day</span><span className="field">
          <select value={weekday} onChange={e => setWeekday(Number(e.target.value))} disabled={busy}>
            {[1, 2, 3, 4, 5, 6, 7].map(d => <option key={d} value={d}>{day(d)}</option>)}
          </select>
        </span></label>
        <div className="row" style={{ gap: 10 }}>
          <label className="pf-f" style={{ flex: 1 }}><span className="label">Starts</span><span className="field">
            <input type="time" value={start} onChange={e => setStart(e.target.value)} required disabled={busy} />
          </span></label>
          <label className="pf-f" style={{ flex: 1 }}><span className="label">Ends</span><span className="field">
            <input type="time" value={end} onChange={e => setEnd(e.target.value)} required disabled={busy} />
          </span></label>
        </div>
        {error && <p className="note warn" role="alert">{error}</p>}
        <div className="class-edit-actions row">
          <button type="button" className="btn outline" onClick={close} disabled={busy}>Cancel</button>
          <button type="submit" className="btn primary" disabled={busy}>{busy ? "Saving…" : "Save changes"}</button>
        </div>
      </form>
    </dialog>
  );
}

export function DeleteClassDialog({ subject, index, close }: { subject: Subject; index: number; close: () => void }) {
  const { deleteMeetings } = useWF();
  const nav = useNavigate();
  const meeting = subject.m[index];
  const multi = subject.m.length > 1;
  const [error, setError] = useState(""), [busy, setBusy] = useState(false);
  const dialog = useRef<HTMLDialogElement>(null), title = useId();
  const onCancel = useModalDialog(dialog, close);

  async function run(indexes: number[]) {
    if (busy) return;
    setError("");
    setBusy(true);
    try {
      await deleteMeetings(subject, indexes);
      close();
      nav("/schedule", { replace: true });
    } catch {
      setError("Couldn’t delete the class. Reload your timetable and try again.");
    } finally {
      setBusy(false);
    }
  }

  const slot = `${day(meeting[0])} · ${meeting[1]}–${meeting[2]}`;
  return (
    <dialog ref={dialog} className="class-edit-dialog" aria-labelledby={title} onCancel={onCancel}>
      <div className="stack gap-12">
        <h2 className="h2" id={title}>Delete {subject.code}?</h2>
        {multi ? (
          <p className="small">{subject.code} meets {subject.m.length} times a week. Delete only {slot}, or all {subject.m.length} meetings?</p>
        ) : (
          <p className="small">Remove {slot} from your schedule? This can’t be undone.</p>
        )}
        {error && <p className="note warn" role="alert">{error}</p>}
        <div className="class-edit-actions row" style={{ flexWrap: "wrap" }}>
          <button type="button" className="btn outline" onClick={close} disabled={busy}>Cancel</button>
          {multi && <button type="button" className="btn danger" onClick={() => run([index])} disabled={busy}>Delete this meeting</button>}
          <button type="button" className="btn danger" onClick={() => run(subject.m.map((_, i) => i))} disabled={busy}>
            {busy ? "Deleting…" : multi ? `Delete all ${subject.m.length}` : "Delete class"}
          </button>
        </div>
      </div>
    </dialog>
  );
}
