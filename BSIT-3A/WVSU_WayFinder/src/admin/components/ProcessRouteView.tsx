import type { AdminPlace, AdminProcess } from "../types";
import AdminIcon from "./AdminIcon";
import { buildProcessRoute } from "./processRoute";

/** Progress bar of steps that have a responsible office, e.g. "3 of 5 steps mapped". */
export function ProcessMappingMeter({ steps, places, compact = false }: { steps: AdminProcess["steps"]; places: AdminPlace[]; compact?: boolean }) {
  const route = buildProcessRoute(steps, places);
  const percent = route.total ? Math.round((route.mapped / route.total) * 100) : 0;
  const complete = route.total > 0 && route.mapped === route.total;
  const label = route.total ? `${route.mapped} of ${route.total} steps mapped to an office` : "No steps yet";
  return (
    <div className={`admin-route-meter${compact ? " admin-route-meter-compact" : ""}${complete ? " is-complete" : ""}`}>
      <div className="admin-route-meter-track" role="progressbar" aria-label="Steps mapped to offices" aria-valuemin={0} aria-valuemax={route.total} aria-valuenow={route.mapped} aria-valuetext={label}>
        <span style={{ width: `${percent}%` }} />
      </div>
      <span className="admin-route-meter-label">
        {complete ? <AdminIcon name="check" size={14} /> : route.total > 0 && route.mapped < route.total ? <AdminIcon name="alert" size={14} /> : null}
        {label}
      </span>
    </div>
  );
}

/** Walking order of buildings a process sends students through, shown as chips. */
export function ProcessRouteStops({ steps, places }: { steps: AdminProcess["steps"]; places: AdminPlace[] }) {
  const route = buildProcessRoute(steps, places);
  if (!route.stops.length) return <p className="admin-help-text">No buildings yet. Assign an office to each step to build the route.</p>;
  return (
    <ol className="admin-route-stops" aria-label="Buildings in walking order">
      {route.stops.map((stop, index) => (
        <li key={`${stop.building.id}-${index}`}>
          <span className="admin-route-stop-chip"><AdminIcon name="building" size={14} /> {stop.building.name}</span>
          <small>Steps {stop.positions.join(", ")}</small>
        </li>
      ))}
    </ol>
  );
}

/** Step-by-step timeline: each step with its office, building and floor, mirroring the student-facing route. */
export function ProcessRouteTimeline({ steps, places }: { steps: AdminProcess["steps"]; places: AdminPlace[] }) {
  const route = buildProcessRoute(steps, places);
  if (!route.steps.length) return <p className="admin-help-text">No steps recorded.</p>;
  return (
    <ol className="admin-route-timeline">
      {route.steps.map((step, index) => {
        const previous = route.steps[index - 1];
        const walk = previous?.status === "mapped" && step.status === "mapped" && previous.building?.id !== step.building?.id;
        return (
          <li key={step.position} className={`admin-route-step is-${step.status}`}>
            {walk && <span className="admin-route-walk" aria-hidden="true">Walk to {step.building?.name ?? "the next office"}</span>}
            <span className="admin-route-node" aria-hidden="true">{step.position}</span>
            <div className="admin-route-body">
              <strong>{step.title || "Untitled step"}</strong>
              {step.status === "mapped" && step.office ? (
                <>
                  <span className="admin-route-office"><AdminIcon name="office" size={15} /> {step.office.name}{step.office.roomCode ? ` · ${step.office.roomCode}` : ""}</span>
                  <small>
                    {[step.building?.name, step.office.floor !== undefined ? `Floor ${step.office.floor}` : null].filter(Boolean).join(" · ") || "Location not set"}
                  </small>
                </>
              ) : step.status === "unmapped" ? (
                <span className="admin-route-warning"><AdminIcon name="alert" size={14} /> Office no longer exists. Choose another.</span>
              ) : (
                <span className="admin-route-warning"><AdminIcon name="alert" size={14} /> No office yet. Students won’t get a destination.</span>
              )}
            </div>
          </li>
        );
      })}
    </ol>
  );
}
