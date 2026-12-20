# Parking Live-Sync: Process and Current State

## Goal

The goal is for a guard's confirmed entry, exit, or mismatch report to change
shared Firestore parking state, and for Head Security screens to receive those
changes without refreshing.

The shared flow is intended to be:

```text
Guard action
  -> FirestoreParkingRepository transaction
  -> parking_slots / parking_sessions / violations
  -> Firestore snapshot stream
  -> Head Security screen rebuilds
```

The existing guard activity feed is separate. It reads `vehicle_checks`; it
does not automatically update parking slots.

## Design decisions

### Fixed capacity, changing occupancy

`lib/data/sample_parking_areas.dart` contains the official 18 area capacities
and allowed pass types. These are fixed facts. Do not decrement capacity when
a vehicle enters.

For an area:

```text
available = fixed capacity - authorized slots currently occupied
```

A slot counts as occupied only when it has a non-available status and
`countsTowardCapacity` is true. Therefore:

- A valid parking-privileged pass reserves a slot and counts toward capacity.
- A Yellow pass can have an active visit session but does not reserve a slot.
- A Yellow-pass mismatch may appear yellow in the grid but still does not
  reduce availability.
- A parking-privileged mismatch remains an occupied space.

### Stable slot identifiers

The chosen format is `{areaId}-{two-digit slot number}`. For example, P-6's
19 slots are `P-6-01` through `P-6-19`. A parking-enabled Firestore pass must
refer to a valid `assignedAreaId` and unique `assignedSlot`.

### Firestore documents

`parking_slots/{slotId}` is the shared source of current slot display state.
The seed script initially creates each slot as available. Later transactions
change its status and occupant fields.

`parking_sessions/{vehicleId}` stores the vehicle's latest active/exited
session. The current repository uses one deterministic session document per
vehicle; it does not retain every past trip as a separate history record.

`violations/{incidentRef}` stores a submitted mismatch report. The mismatch
transaction also updates the relevant slot and session.

## What has been done so far

1. The fixed area catalogue and allowed pass types are in
   `lib/data/sample_parking_areas.dart`.
2. The slot ID format and Firestore starting fields were defined.
3. `tools/parking-seed/seed-parking-slots.mjs` was created as a separate Node
   Admin SDK utility. It checks all expected IDs and creates only missing
   documents; it does not overwrite existing occupancy.
4. The developer ran the seed script against the `websupark` project. The
   reported output was: `Created 367 slots. 0 existing slots were left
   unchanged.`
5. Local Application Default Credentials were set up so the Admin SDK script
   could use the developer's Google account without storing a service-account
   key in the repository. This credential is only for the seeding tool, not
   for the Flutter app.
6. `.gitignore` was updated to exclude the seed tool's `node_modules` and
   common local credential files. The seed script and its npm manifest remain
   source files.
7. `lib/repositories/firestore_parking_repository.dart` was added with a
   `ParkingSlot` model, a `watchAllSlots()` stream, and transaction methods
   for entry, exit, and mismatch reporting.
8. `lib/services/app_services.dart` exposes it as `AppServices.parking`.
9. `flutter analyze` passed after those repository changes.

## What is not done yet

The feature is not end-to-end live yet:

- The guard UI still needs to call `AppServices.parking.recordEntry`,
  `recordExit`, and `reportMismatch`.
- The current patrol verification screen is not itself a gate-entry workflow.
  Entry/exit should be explicit actions; scanning a pass for patrol must not
  silently reserve or release a slot.
- The guard flow needs to collect the actual observed area and slot. The
  current sample guard data simulates a detected area.
- The Head Security parking grid and Central Overview still need to listen to
  the parking repository instead of using sample occupancy.
- Firestore rules for `parking_slots`, `parking_sessions`, and `violations`
  must be published in the correct Firebase project before client writes work.
- Yellow/no-pass visitor reporting needs a visitor flow if those vehicles must
  be reported without a registered vehicle session.
- The deterministic session document stores only the latest session. Add a
  separate history collection if the system must preserve every entry and
  exit.

Adding seed records alone does not provide synchronization. Synchronization
starts only after guard actions write the state and Head Security screens
listen to its Firestore snapshots.
