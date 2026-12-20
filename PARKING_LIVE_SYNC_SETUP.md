# Parking Live-Sync Setup and Test Guide

This guide covers only the parking-slot live-state setup, from the seeded
Firestore documents through local testing.

> **Current limitation:** The slot seed, Firestore repository, and
> `AppServices.parking` registration are present. The guard actions and Head
> Security screens are not yet fully connected to the repository. The setup
> commands below let a groupmate run and inspect the app, but the complete
> guard-to-live-grid test must wait until those screens are wired.

## 1. Understand what is being connected

The shared data flow is intended to be:

```text
Guard confirms entry / exit / mismatch
  -> AppServices.parking
  -> Firestore transaction updates slot/session/violation
  -> Head Security listens to Firestore snapshots
  -> parking grid and availability rebuild automatically
```

The fixed capacities and allowed pass types remain in
`lib/data/sample_parking_areas.dart`. Do not decrement capacity. Availability
is calculated as:

```text
available = fixed capacity - slots that count as occupied
```

Firestore documents use:

- `parking_slots/{slotId}` for current slot state, such as `P-6-01`.
- `parking_sessions/{vehicleId}` for the vehicle's latest entry/exit state.
- `violations/{incidentRef}` for mismatch reports.

The current `parking_sessions/{vehicleId}` format stores the latest session
for a vehicle; it is not a full historical log.

## 2. Verify the one-time seed

The `websupark` Firebase project was already seeded. The reported script
output was:

```text
Created 367 slots. 0 existing slots were left unchanged.
```

In Firebase Console, select project `websupark`, then open **Firestore
Database → Data → parking_slots**. Confirm example document IDs:

```text
P-1-01
P-6-01
P-18-30
```

Each newly seeded slot starts with:

```text
areaId: "P-6"
slotId: "P-6-01"
status: "available"
plate: null
passNumber: null
vehicleId: null
sessionId: null
countsTowardCapacity: false
```

Do not rerun seeding to reset occupancy. The script creates missing slot
documents and leaves existing slots unchanged. Groupmates using the shared
`websupark` project normally do not need to seed anything.

### Commands used for the successful seed

The seed was run from `BSIT-3A/WEBSUPARK` in PowerShell using:

```powershell
Set-Location .\tools\parking-seed
gcloud config set project websupark
gcloud auth application-default login
$env:FIREBASE_PROJECT_ID = 'websupark'
node .\seed-parking-slots.mjs
```

The output was:

```text
Created 367 slots. 0 existing slots were left unchanged.
```

The local account was authenticated with Application Default Credentials
(ADC). A quota-project warning appeared, but the seed completed successfully.
Do not repeat this command against the shared project just to test locally.

### Optional: seed a separate test Firebase project

Only do this for a **different, empty test project**. From
`BSIT-3A/WEBSUPARK`, run:

```powershell
Set-Location .\tools\parking-seed
npm ci
gcloud config set project YOUR_TEST_PROJECT_ID
gcloud auth application-default login
$env:FIREBASE_PROJECT_ID = 'YOUR_TEST_PROJECT_ID'
node .\seed-parking-slots.mjs
```

Replace `YOUR_TEST_PROJECT_ID` with the exact test project ID. The Google
account used by ADC must have Firestore data permissions. Never put an Admin
SDK key in the Flutter app or commit one.

## 3. Prepare the local Flutter Firebase configuration

Each tester needs the team's Firebase **client** configuration. It is not
committed because the real `firebase_config.json` is ignored by Git.

From `BSIT-3A/WEBSUPARK`, create a local copy of the placeholder:

```powershell
Copy-Item .\firebase_config.example.json .\firebase_config.json
```

Open `firebase_config.json` and replace the placeholders using the Firebase
Web App settings for project `websupark`. The file must have these keys:

```json
{
  "FIREBASE_API_KEY": "VALUE_FROM_FIREBASE_WEB_APP",
  "FIREBASE_APP_ID": "VALUE_FROM_FIREBASE_WEB_APP",
  "FIREBASE_MESSAGING_SENDER_ID": "VALUE_FROM_FIREBASE_WEB_APP",
  "FIREBASE_PROJECT_ID": "websupark",
  "FIREBASE_AUTH_DOMAIN": "VALUE_FROM_FIREBASE_WEB_APP",
  "FIREBASE_STORAGE_BUCKET": "VALUE_FROM_FIREBASE_WEB_APP"
}
```

Use the actual values for the team's Firebase Web App; these uppercase
placeholders are examples. Share the local config through the team's approved
secure channel, not through a commit. This client config is different from an
Admin SDK key.

## 4. Check Firestore rules

The guard client must be permitted to update slots and sessions and create
violations. Head Security must be permitted to read the slot data. In Firebase
Console → **Firestore Database → Rules**, merge these matches inside the
existing `match /databases/{database}/documents` block. Keep the existing
`isStaff()` and `isGuard()` functions and all other collection rules:

```javascript
match /parking_slots/{slotId} {
  allow read: if isStaff();
  allow create: if false;
  allow update: if isGuard()
    && request.resource.data.areaId == resource.data.areaId
    && request.resource.data.slotId == resource.data.slotId
    && request.resource.data.status in ['available', 'occupied', 'mismatch']
    && request.resource.data.countsTowardCapacity is bool;
  allow delete: if false;
}

match /parking_sessions/{vehicleId} {
  allow read: if isStaff();
  allow create, update: if isGuard();
  allow delete: if false;
}

match /violations/{incidentId} {
  allow read: if isStaff();
  allow create: if isGuard();
  allow update, delete: if false;
}
```

Click **Publish** after editing. Do not use public rules such as
`allow read, write: if true`. The Admin SDK seeder can create the initial
slots even though client creation is denied; the Flutter app uses the rules
for its later updates.

Each tester must sign in with Firebase Authentication. For guard/head reads
and writes, the Firestore profile document must be `users/{Auth UID}` and its
`role` must be exactly `guard` or `headSecurity`.

## 5. Confirm vehicle-pass test data

For a parking-enabled test pass, confirm
`vehicle_passes/{passNumber}` contains:

```text
vehicleId: "EXISTING_VEHICLE_DOCUMENT_ID"
passType: "studentWithParking"
status: "active"
validUntil: Firestore Timestamp
assignedAreaId: "P-6"
assignedSlot: "P-6-01"
```

The pass type must exactly match a Dart enum name:

```text
studentWithParking
parentGuardianWithParking
facultyStaffWithParking
withoutParking
```

Each active parking pass must have a unique assigned slot. Check that the
area's `allowedPassTypes` in `sample_parking_areas.dart` includes the pass
type. Yellow passes (`withoutParking`) must not have a capacity-counting slot.

## 6. Run and check the Flutter app locally

From the repository root in PowerShell, run:

```powershell
Set-Location .\BSIT-3A\WEBSUPARK
flutter pub get
flutter analyze
flutter run -d chrome --dart-define-from-file=firebase_config.json
```

If PowerShell is already in `BSIT-3A/WEBSUPARK`, omit the `Set-Location`
command.

The parking repository is registered in `lib/services/app_services.dart` as
`AppServices.parking`. It provides:

- `watchAllSlots()` — listens to Firestore snapshots.
- `recordEntry(...)` — validates a pass and transactionally reserves its
  assigned slot, or creates a non-counting session for a Yellow pass.
- `recordExit(...)` — releases the session's current slot and marks the
  session exited.
- `reportMismatch(...)` — marks the observed slot yellow and saves a violation
  in a transaction.

Transactions prevent concurrent guard actions from claiming the same slot.
The Head Security UI must subscribe to `watchAllSlots()` to display changes.

## 7. What can be tested now, and what must wait

### Test now

1. `flutter analyze` completes without errors.
2. The app starts with the local Firebase configuration.
3. The app points to the `websupark` Firebase project.
4. The seeded slot documents exist in Firestore.
5. A guard/head account has the expected Firestore role profile.

### Test after UI wiring is merged

Use a guard client and a Head Security client, both connected to the same
Firebase project:

1. Keep the Head Security Parking Monitoring screen open.
2. Record entry for an active, unexpired parking pass with an available
   assigned slot. Verify that slot changes to `occupied` and availability
   decreases by one without refreshing.
3. Record a Yellow-pass entry. Verify it does not reserve a slot or reduce
   availability.
4. Report a mismatch with the actual observed area and slot. Verify that the
   slot becomes yellow. A parking-privileged vehicle still counts as occupying
   a slot; a Yellow pass does not.
5. Record an exit. Verify its slot becomes available and capacity is restored.
6. Try an expired pass, duplicate active entry, occupied slot, missing slot,
   and denied write. Each should show an error, not a success message.

**At present, the guard actions and Head Security screens are not yet fully
calling/listening to this repository.** Until that wiring is completed, do not
interpret a static grid or a successful seed as proof that live synchronization
works.

## Troubleshooting

- **`[core/not-initialized]`:** Ensure local `firebase_config.json` has real
  values and run with `--dart-define-from-file=firebase_config.json`.
- **`permission-denied`:** Check the selected project, Firebase Auth account,
  `users/{uid}.role`, and published Firestore rules.
- **Pass/slot not found:** Verify exact document IDs and required fields.
- **`Cannot find package firebase-admin`:** Run `npm ci` in
  `tools/parking-seed`. This affects only optional seeding, not Flutter.
- **No automatic grid update:** The UI still needs to call repository writes
  and listen to `watchAllSlots()`; seeding alone does not provide live updates.
