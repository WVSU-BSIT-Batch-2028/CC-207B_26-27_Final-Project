import { render, screen, within } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { buildProcessRoute } from "./components/processRoute";
import { ProcessMappingMeter, ProcessRouteTimeline } from "./components/ProcessRouteView";
import type { AdminPlace, AdminProcess } from "./types";

const place = (over: Partial<AdminPlace> & Pick<AdminPlace, "id" | "kind" | "name">): AdminPlace => ({
  status: "verified", updatedAt: "2026-12-01T00:00:00Z", updatedAtToken: "t", ...over,
});

const places: AdminPlace[] = [
  place({ id: "cict-building", kind: "building", name: "CICT Building" }),
  place({ id: "cict-dean", kind: "office", name: "CICT Dean’s Office", parentId: "cict-building", floor: 2, roomCode: "CICT 201" }),
  place({ id: "hometel", kind: "building", name: "Hometel" }),
  place({ id: "osa", kind: "office", name: "Office of Student Affairs", parentId: "hometel", floor: 2 }),
  place({ id: "orphan", kind: "office", name: "Loose office" }),
];

const steps = (officePlaceIds: (string | undefined)[]): AdminProcess["steps"] =>
  officePlaceIds.map((officePlaceId, i) => ({ position: i + 1, title: `Step ${i + 1}`, action: "Do it", officePlaceId }));

describe("buildProcessRoute", () => {
  it("counts mapped steps and groups consecutive steps in the same building into one stop", () => {
    const route = buildProcessRoute(steps(["cict-dean", "cict-dean", "osa", undefined]), places);
    expect(route.total).toBe(4);
    expect(route.mapped).toBe(3);
    expect(route.steps[3].status).toBe("missing");
    expect(route.stops.map((stop) => [stop.building.name, stop.positions])).toEqual([
      ["CICT Building", [1, 2]],
      ["Hometel", [3]],
    ]);
  });

  it("flags a step whose office no longer exists and an office with no building", () => {
    const route = buildProcessRoute(steps(["deleted-office", "orphan"]), places);
    expect(route.steps.map((step) => step.status)).toEqual(["unmapped", "mapped"]);
    expect(route.steps[1].building).toBeUndefined();
    expect(route.stops).toEqual([]);
    expect(route.mapped).toBe(1);
  });
});

describe("process route views", () => {
  it("reports mapping progress as an accessible progressbar", () => {
    render(<ProcessMappingMeter steps={steps(["cict-dean", undefined, undefined, undefined])} places={places} />);
    const bar = screen.getByRole("progressbar", { name: "Steps mapped to offices" });
    expect(bar).toHaveAttribute("aria-valuenow", "1");
    expect(bar).toHaveAttribute("aria-valuemax", "4");
    expect(screen.getByText("1 of 4 steps mapped to an office")).toBeInTheDocument();
  });

  it("shows each step's office, building and floor, and warns about unmapped steps", () => {
    render(<ProcessRouteTimeline steps={steps(["cict-dean", undefined])} places={places} />);
    const first = screen.getByText("CICT Dean’s Office · CICT 201").closest("li") as HTMLElement;
    expect(within(first).getByText("CICT Building · Floor 2")).toBeInTheDocument();
    expect(screen.getByText("No office yet. Students won’t get a destination.")).toBeInTheDocument();
  });
});
