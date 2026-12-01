# Clinch Owner

This is the **separate Flutter native Owner app**, with Android and Windows runners. The website lives in `../website/`. In connected mode, both clients use the shared Node API; the website is never embedded in this app.

## Try the Windows demo

Extract **[Clinch-Owner-Windows.zip](../artifacts/Clinch-Owner-Windows.zip)** and run `clinch_owner.exe`. Use **1234** for both email and password. No server, Flutter SDK, or development tools are needed. Keep every DLL and the `data` folder with the executable.

This Windows x64 release defaults to `CLINCH_DEMO_MODE=true`, with encrypted sample records on this device. Local demo records are separate from both connected-mode data and the website's browser demo. No iOS build was produced. See the [build and review record](../docs/windows-build-2026-11-15.md).

The black and warm-gold Material 3 interface adapts to phones, tablets and desktop. It includes an overview with collections/occupancy, reservations and walk-ins, online check-in/completion, product cash checkout with optional reservation collection, accepted receipts, transaction history, employee provisioning/deactivation, profile and audit activity.

## Development setup

Install Flutter stable and the relevant Android/Windows toolchain. The default demo needs no API. Start the API only for connected mode. From this directory:

Source analysis was verified with Flutter **3.47.7** and Dart **3.13.5**. The resolved lockfile requires Dart 3.13 or newer. Keep the lockfile when reproducing this setup.

```powershell
flutter pub get
flutter analyze
dart test/outbox_test.dart
dart test/lease_test.dart
dart test/receipts_test.dart
dart test/money_test.dart
dart test/demo_service_test.dart
dart test/demo_api_test.dart
dart test/snapshot_store_test.dart
dart test/pending_sales_test.dart
```

The packaged Windows executable accepts `--connected --api-origin=http://127.0.0.1:8787` at startup. Close the running demo first. Builds can also set defaults with `--dart-define=CLINCH_DEMO_MODE=false` and `--dart-define=CLINCH_API_URL=...`. Use an origin without a path, credentials, query or fragment. Non-loopback servers require HTTPS. Pair a cashier through **Sync center** and the website's **Profile → Pair Windows terminal**. See the [local terminal walkthrough](../README.md#try-the-connected-terminal-locally).

For an Android emulator connected to the host API, first use:

```powershell
adb reverse tcp:8787 tcp:8787
```

Keep `CLINCH_API_URL=http://127.0.0.1:8787` with this reverse tunnel. `10.0.2.2` does not satisfy the demo server's loopback Host restriction. Windows uses the default loopback URL directly. For a shared local website + debug app, start **Start Clinch Shared Demo.cmd** in this folder and run this app with `flutter run -d windows --dart-define=CLINCH_API_URL=http://127.0.0.1:8788`. The backend, website, and connected-demo data are all under this folder's `backend` subfolder. Use **View Connected Demo Login.cmd**, also in this folder, to retrieve the same generated credentials for both clients. The standalone browser demo's `1234` / `1234` credentials and `owner@clinch.local` account are not credentials for the connected API. Native login always sends `role: owner` and `client: native`, and server authorization remains mandatory.

## Offline and sync behavior in connected mode

- A first online owner login is mandatory. Passwords are never cached. An owner lease lasts at most eight hours from online login, capped by server session expiry. Reopening the app does not renew the lease. Expiry requires online reauthentication as the same owner; encrypted queued changes survive it.
- Reachability is verified against the API rather than Wi-Fi status. One automatic attempt runs every 45 seconds while unlocked. Each attempt checks the session, sends at most 50 pending operations once, and refreshes the snapshot. Manual sync is also available; no unbounded retry loop runs.
- The snapshot is the last authoritative server state. Queued bookings/sales remain visibly separate and pending. Local cash totals/change and inventory are estimates; the server validates prices, stock, versions, overlap and collection status before acceptance.
- A cryptographically random, immutable operation ID and payload are encrypted and flushed to disk before sending. A lost response retries the same ID after app restart. Durable enqueue completes the local cart workflow even if the immediate network request fails, preventing accidental second admission from that cart.
- Only accepted server receipts remove pending operations. Missing receipts, transport errors, conflicts and rejections preserve them. Retry reuses the original payload/ID. Booking conflicts support editing as a new operation; the old conflict remains until the owner explicitly discards it. Discard requires confirmation and never reverses a server sale; inspect server history first after an uncertain response.
- Queued intent is bound to both API origin and Owner identity. A different configuration or owner cannot claim it. Restore the original configuration and sign in as the original owner for recovery. A new database at the identical origin is an operational restore concern: preserve the server's idempotency database and do not reuse an origin for an unrelated business.
- Logout is blocked while any pending change exists. Offline account creation, employee management and booking status changes are unavailable. An expired or revoked session does not erase snapshot, outbox or encryption key.

## Local data security

`cryptography` uses AES-256-GCM with a fresh nonce and filename-specific authenticated data for each write. A random 256-bit key and bearer token live in OS storage through `flutter_secure_storage` (Android Keystore-backed encrypted preferences / Windows secure credential storage). The app saves the encrypted snapshot and outbox under the platform's application support directory. It writes a complete ciphertext into the same directory, flushes it, and renames it over the previous file. It does not delete the old snapshot first. Failed writes prevent admission or retain the existing in-memory queue.

Android backup is disabled and backup rules exclude secure preferences and encrypted app files. Local HTTP is enabled only by the debug manifest; the release manifest has no permissive cleartext setting. Release use requires HTTPS, platform release signing and operational server backups. Generated platform files are source scaffolding, not device verification.

The Android source includes Internet permission, a gold Clinch vector launcher mark, a dark splash, backup exclusions, and a debug-only cleartext exception for `localhost`/`127.0.0.1`. Release cleartext is disabled and release signing is deliberately unconfigured rather than using the debug key.

Do not clear app data, uninstall, remove OS credentials or delete encrypted files while pending operations exist. If the secure key is unavailable but encrypted files remain, the app stops and preserves them rather than generating a replacement key. An authenticated-encryption error also stops initialization instead of silently resetting data. OS credential loss cannot be repaired without that original key.

## Verification scope

The Windows release compiled successfully with Flutter 3.47.7 / Dart 3.13.5 and Visual Studio 2022 Build Tools. Final `dart analyze` reported **No issues found**, and all eight standalone Dart test runners passed. They cover durable queue behavior, leases, exact-operation receipts, bounded money parsing, local demo service/adapter rules, snapshot persistence and pending-sale aggregation. A console-only test also checked mutex acquisition, duplicate rejection and reacquisition after release using the actual Windows guard source.

One explicitly approved GUI-control session verified a local cash checkout: one ₱30 coffee, ₱100 tendered, ₱70 change, stock decreased by one and an accepted demo receipt displayed. This does not establish power-loss recovery, full accessibility, or behavior on every Windows device. Android remains source-only.

The packaged ZIP includes the Flutter/plugin DLLs and app-local Microsoft C++ runtime. All 24 manifested files passed SHA-256 verification against ZIP contents. Three temporary workspace plugin junctions were removed after compilation; their dependency targets and the required compiled DLLs remain. Windows Developer Mode was not changed. Regenerating Flutter plugin links on this host may still require an approved development setup. Ordinary testing of the packaged app needs no plugin links.

## Repository layout

```text
Apex_Triad_Co/
├── website/        Firebase Hosting site, firestore.rules, firebase.json, functions/
└── windows-app/    this Flutter Owner app
    └── backend/    Node API, SQLite database, sync runner, launchers
```

Firebase project: `clinch-demo` (Firestore in `asia-southeast1`). The website talks to Firestore directly. The Windows app talks only to its local Node API, and the sync runner copies data between that API's SQLite database and Firestore, including importing website job applications for owner review.

## Firebase Functions: owner verification and receipt extraction

The `verifyOwnerAccess` Function validates the Firebase ID token and checks `users/<uid>.role == "owner"`. The `extractPurchaseReceipt` Function sends a receipt photo to Gemini for extraction. Clinch does not retain the original image, and the owner reviews the fields before saving. Both live in `website/functions/` (region `asia-southeast1`).

Owner verification allows 60 seconds for a cold Function start; the Windows client waits up to 70 seconds for the response and 30 seconds for Firebase Auth requests. These are source-code settings only: restart the local Functions emulator to use them locally. A deployed Function would need a separate approved deployment before its timeout changes.

For local receipt extraction, create `website/functions/.secret.local` with a `GEMINI_API_KEY` from Google AI Studio. This file must stay ignored by Git; never commit or share the key. Use sample or redacted receipts while testing. Deploying the Functions needs the Blaze plan and `firebase functions:secrets:set`; until then, run them in the emulator.

**Functions only (the live setup).** From `Apex_Triad_Co`, sign-in and data use the real Firebase project; only the Functions run locally:

```powershell
$env:ComSpec = Join-Path $env:SystemRoot 'System32\cmd.exe'
Set-Location .\website\functions
npm install
Set-Location ..
firebase emulators:start --only functions --config firebase.functions-emulator.json
```

**Full emulator (testing only).** Add the Auth and Firestore emulators. Everything then runs against fake data, including logins, and nothing reaches the deployed website:

```powershell
cd website
$env:ComSpec = Join-Path $env:SystemRoot 'System32\cmd.exe'
$env:FUNCTIONS_DISCOVERY_TIMEOUT = '30'
npx --yes firebase-tools emulators:start --only auth,firestore,functions --project clinch-demo
```

In the Emulator UI at `http://127.0.0.1:4000`, create a test user under **Authentication**, then add a Firestore document at `users/<that user's UID>` with `role` set to `owner`. Use a test password.

Keep the emulators running while you scan receipts. In the app's **Your workspace**, use **Connect Firebase account**, then **Verify saved connection**. The **Supplier receipt scanner** requires an active business API session and a verified Firebase Owner connection. It accepts JPEG, PNG or WebP photos up to 5 MB, presents editable fields, and saves only the reviewed data to the business API.

## Firebase primary sign-in

The app uses Firebase Auth as its sign-in provider when started with `--dart-define=CLINCH_PRIMARY_AUTH_FIREBASE=true`. The default remains local API Owner login. In Firebase mode the app signs in with Firebase, sends the ID token to the business API, and the API verifies it with Firebase Admin before issuing its normal Owner session. The Firebase project, the Web API key, the backend and the Functions must all refer to `clinch-demo`.

The Firebase Web API key is public configuration (`apiKey` in `website/firebase-config.js`). Do not put Firebase Admin credentials or a Gemini key in the app build, the website or this repository.

**The owner's database id must equal the Firebase UID.** The backend accepts a login only when the Firebase UID equals `users.id` for that email. A new database creates the owner with id `owner`, so before the first login:

1. Stop the API and the sync runner, and back up the database file.
2. In one transaction with `PRAGMA foreign_keys=OFF`, update `users.id` from `owner` to the owner's UID (Firebase console, Authentication, Users), and update every column that references it (`userId`, `staffId` and similar).
3. Run `PRAGMA foreign_key_check`. It must return no rows.

This backend has no `CLINCH_ALLOW_IDENTITY_MIGRATION` switch. A database whose stored `authProvider` is `local` is refused in Firebase mode ("provider mismatch"), so start Firebase mode on a new database file rather than reusing a local-login one. A recreated database needs step 2 again.

The SQLite API is a single-host service. Keep it on the owner PC, or deploy it separately behind HTTPS with durable storage before distributing the app. Do not expose this loopback server directly to the internet.

## Firestore sync bridge

Firebase sign-in does not sync business data by itself. Keep the sync runner open beside the API. It syncs app and website bookings (including slot locks) and job openings, imports Firestore products and stock into the app, mirrors explicit app product edits and app sales to Firestore, and copies reviewed receipt fields to `purchaseReceipts`. Receipt images are never saved or synced. Anything that cannot be safely reconciled is reported in the runner window.

### One-command local demo

From `IT 3A\Apex_Triad_Co`, set `CLINCH_FIREBASE_API_KEY` and
`CLINCH_OWNER_EMAIL` in the current PowerShell session, then run:

```powershell
powershell -ExecutionPolicy Bypass -File .\start-demo.ps1
```

The launcher starts each service in its own window and runs the sync runner in
read-only dry-run mode first. A dry-run error, checkpoint mismatch, missing sale
product, or unresolved sale/booking/job conflict prevents live sync. Review the
runner output; only type `LIVE` in that window if the proposed changes are
expected. Live sync writes to the `clinch-demo` Firestore project every
15 seconds. This is not a Hosting deployment.

The launcher requires `CLINCH_FIREBASE_API_KEY` and `CLINCH_OWNER_EMAIL` in the
invoking shell. It does not print or save the API key. Stop only processes
started by this launcher with:

```powershell
.\start-demo.ps1 -Stop
```

For manual startup, use the four-window instructions below. The API and sync
runner must use exactly the same `CLINCH_DB` path.

The runner and the API **must use the same database file**. Check the `Database:` line the API prints, and set `CLINCH_DB` to that exact path in the runner's window. Two copies of the project (for example OneDrive and a local folder) hold separate database files with the same name; work from one folder only.

### Live startup (four windows)

Run each in its own PowerShell window from the repository's `windows-app` folder. Variables last only in the window where they are set. Make sure `FIREBASE_AUTH_EMULATOR_HOST` and `FIRESTORE_EMULATOR_HOST` are **not** set in the API and runner windows, or logins and writes go to the emulator.

**1. API**

```powershell
cd backend
$env:GOOGLE_CLOUD_PROJECT = 'clinch-demo'
$env:CLINCH_FIREBASE_API_KEY = '<public web apiKey>'
$env:CLINCH_AUTH_PROVIDER = 'firebase'
$env:CLINCH_OWNER_EMAIL = '<owner email>'
$env:CLINCH_DB = Join-Path $PWD 'data\clinch-live.sqlite'
$env:CLINCH_PORT = '8788'
node server\main.mjs
```

Port `8788` matches the API origin used by the existing Windows app. Keep the API window open and confirm its `Database:` line points to `data\clinch-live.sqlite`.

**2. Sync runner** (start after the API has created the database)

```powershell
cd backend
$env:CLINCH_DB = Join-Path $PWD 'data\clinch-live.sqlite'
Remove-Item Env:CLINCH_SYNC_LIVE -ErrorAction SilentlyContinue
node server\clinch-sync.mjs
```

This first run is a dry run and writes nothing. Review the proposed sales, stock, product, receipt, booking, job-opening, and application changes. If they are expected and there is no checkpoint mismatch, enable live mode in the same window and run the runner again:

```powershell
$env:CLINCH_SYNC_LIVE = '1'
node server\clinch-sync.mjs
```

Keep the live runner window open; it syncs every 15 seconds. Website applications are copied to the Owner app for review; they are not written back to Firestore. Press `Ctrl+C` to stop the runner. Credentials come from `gcloud auth application-default login`; there is no key file. Optionally set `CLINCH_FIREBASE_OPERATOR_UID` to the owner's UID so synced sales and log entries carry it.

**3. Functions emulator**

```powershell
$env:ComSpec = Join-Path $env:SystemRoot 'System32\cmd.exe'
cd ..\website\functions
npm install
cd ..
$env:FUNCTIONS_DISCOVERY_TIMEOUT = '30'
firebase emulators:start --only functions --config firebase.functions-emulator.json
```

**4. App**

```powershell
flutter run -d windows `
  --dart-define=CLINCH_PRIMARY_AUTH_FIREBASE=true `
  --dart-define=CLINCH_API_URL=http://127.0.0.1:8788 `
  --dart-define=CLINCH_FIREBASE_API_KEY=<public web apiKey> `
  --dart-define=CLINCH_FIREBASE_FUNCTION_URL=http://127.0.0.1:5001/clinch-demo/asia-southeast1/verifyOwnerAccess `
  --dart-define=CLINCH_RECEIPT_FUNCTION_URL=http://127.0.0.1:5001/clinch-demo/asia-southeast1/extractPurchaseReceipt
```

Do **not** add `CLINCH_FIREBASE_AUTH_EMULATOR_URL` for live sign-in. With it, every login goes to `127.0.0.1:9099` and fails when the Auth emulator is not running.

The launchers `Start Clinch Sync.cmd` and `Start Clinch Firebase Sync.cmd` are fixed to `clinch-connected-demo.sqlite` and `clinch-firebase.sqlite`. Use them only with those databases; for `clinch-live.sqlite` use the commands above.

### Sync notes

- The sales sync keeps a progress marker in Firestore at `clinchPos/website`. If the runner reports "The Firebase checkpoint belongs to a different database history", stop it and verify the database path and history. Back up and reconcile existing sales and stock changes before changing or deleting the checkpoint.
- On retry, the sales mirror only skips a sale when both its Firestore sale and activity records exactly match the local sale; it advances the cursor without applying stock changes a second time. A partial record or any mismatch remains blocked for manual reconciliation. Do not delete the conflicting record or checkpoint to force progress.
- Stock moves as sales events, never as an overwrite. Product changes made in the Firebase console reach the app through the runner.
- Both sides can accept the same slot within one pass. The runner reports it and one booking must be cancelled by hand.
- Job openings can be created, edited, opened and closed from either the website or Windows owner app. The runner copies one-sided edits; if both sides changed the same opening differently, it reports a conflict and leaves both copies untouched. To resolve it, edit both copies to the agreed details; the runner will resume syncing once they match. Openings are closed rather than deleted. Applications and user accounts are not synced.
- Only one PC should run the API and the runner. The runner is not a cloud service and must stay on a trusted host with access to the API's database.

### Emulator testing of the sync

```powershell
$env:FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080'
```

Set this only in the runner's window, with the Firestore emulator running. Writes then go to the emulator only and never reach the deployed website. Remove the variable for live sync.

### Deploying the website

The website's **Supplier receipts** page is Owner-only. From `website\`:

```powershell
firebase deploy --only hosting,firestore:rules --project clinch-demo
```

## Troubleshooting

| Message | Cause and fix |
| --- | --- |
| `First startup requires a valid CLINCH_OWNER_EMAIL` | New database and the variable is not set in this window. |
| `Firebase authentication requires a project ID and Web API key` | Set `CLINCH_FIREBASE_API_KEY` and `GOOGLE_CLOUD_PROJECT`. |
| `Database authentication provider mismatch` | The file was created with local login. Use a new `CLINCH_DB` file. |
| `Database not found` (runner) | Start the API first, or fix `CLINCH_DB`. |
| App: `refused the network connection ... 127.0.0.1:9099` | The app was started with the Auth emulator define. Restart it without `CLINCH_FIREBASE_AUTH_EMULATOR_URL`. |
| App: `Email, password, or selected role is incorrect` | Firebase may accept the login while the owner row id differs from the Firebase UID. See the UID step above. |
| Runner: `Sales stopped ... different database history` | Stop the runner. Verify the API and runner use the same database and reconcile existing sales, stock, and checkpoint history before changing Firestore state. Do not delete `clinchPos/website` to force progress. |
| Runner dry run reports a sale record conflict | Keep live sync stopped. Compare the local sale with both Firestore `sales/<id>` and `audit/sale-<id>` records; only exact matching pairs are safely treated as already mirrored. Reconcile partial or differing records before retrying. |
| App shows no products or bookings | The runner and the API use different database files. Compare the paths. |

## Before you commit

Never commit `.secret.local`, `.env`, key files, `backend/data/`, `build/`, `.dart_tool/`, `node_modules/` or `.firebase/`. The repository is public. Remove temporary debug logging and one-off scripts used for troubleshooting.