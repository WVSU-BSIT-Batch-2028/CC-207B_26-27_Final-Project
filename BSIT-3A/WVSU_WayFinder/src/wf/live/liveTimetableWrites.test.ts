import { beforeEach, describe, expect, it, vi } from "vitest";
import type { Subject } from "../core";

const calls: { table?: string; rpc?: [string, unknown]; ops: [string, unknown[]][] } = { ops: [] };
let rowsReturned: { id: string }[] = [{ id: "m1" }];

const session = {
  user: { id: "owner-1", email: "student@wvsu.edu.ph", email_confirmed_at: "2026-01-01", app_metadata: { provider: "google" } },
};
const builder = {
  update(v: unknown) { calls.ops.push(["update", [v]]); return builder; },
  delete() { calls.ops.push(["delete", []]); return builder; },
  eq(k: string, v: unknown) { calls.ops.push(["eq", [k, v]]); return builder; },
  in(k: string, v: unknown) { calls.ops.push(["in", [k, v]]); return builder; },
  select() { return Promise.resolve({ data: rowsReturned, error: null }); },
};
const fakeClient = {
  auth: { getSession: async () => ({ data: { session }, error: null }) },
  from(table: string) { calls.table = table; return builder; },
  rpc: async (name: string, args: unknown) => { calls.rpc = [name, args]; return { error: null }; },
};

vi.mock("./studentAuth", () => ({ authClient: () => fakeClient, studentEmail: (u: { email?: string }) => u.email ?? null }));

const subject: Subject = {
  code: "CIT 213", title: "Programming",
  m: [[1, "9 AM", "10 AM", "ICT 306", null, "m1"], [3, "1 PM", "2:30 PM", "ICT 306", null, "m2"]],
};

beforeEach(() => {
  calls.ops = [];
  calls.table = undefined;
  calls.rpc = undefined;
  rowsReturned = [{ id: "m1" }];
});

describe("live timetable writes", () => {
  it("updateMeetingTime sends the new day and 24-hour times for that meeting only", async () => {
    const { updateMeetingTime } = await import("./account");
    await updateMeetingTime("owner-1", subject, 0, 5, "10:30 AM", "11:45 AM");
    expect(calls.table).toBe("class_sessions");
    const update = calls.ops.find(([op]) => op === "update")![1][0] as Record<string, unknown>;
    expect(update).toMatchObject({ weekday: 5, start_time: "10:30", end_time: "11:45" });
    expect(calls.ops).toContainEqual(["eq", ["id", "m1"]]);
    expect(calls.ops).toContainEqual(["eq", ["user_id", "owner-1"]]);
  });

  it("updateMeetingTime fails when no row was changed", async () => {
    rowsReturned = [];
    const { updateMeetingTime } = await import("./account");
    await expect(updateMeetingTime("owner-1", subject, 0, 5, "10:30 AM", "11:45 AM")).rejects.toThrow("Reload your timetable");
  });

  it("deleteMeetings removes exactly the chosen meeting ids", async () => {
    const { deleteMeetings } = await import("./account");
    await deleteMeetings("owner-1", subject, [1]);
    expect(calls.ops).toContainEqual(["delete", []]);
    expect(calls.ops).toContainEqual(["in", ["id", ["m2"]]]);
  });

  it("updateClass calls edit_timetable_class with the subject and room for the target meeting", async () => {
    const { updateClass } = await import("./account");
    await updateClass("owner-1", subject, 1, "CIT 214", "Data Structures", "ICT 310");
    expect(calls.rpc?.[0]).toBe("edit_timetable_class");
    expect(calls.rpc?.[1]).toMatchObject({
      expected_user: "owner-1", meeting_ids: ["m1", "m2"], target_meeting: "m2",
      new_subject: "CIT 214 Data Structures", new_room: "ICT 310", change_professor: false,
    });
  });

  it("refuses writes when the signed-in account is not the owner", async () => {
    const { deleteMeetings } = await import("./account");
    await expect(deleteMeetings("someone-else", subject, [0])).rejects.toThrow("signed-in account changed");
  });
});
