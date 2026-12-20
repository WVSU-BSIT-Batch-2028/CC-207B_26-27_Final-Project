# Clinch website

The website is the plain HTML, CSS, and JavaScript application in this folder.
It is the reference behavior for the Clinch Study Hub; it is not a Flutter app.
Firebase Hosting is configured by `firebase.json`.

## Local website demo

For the offline packaged demo, follow [`START-HERE.txt`](START-HERE.txt). Keep
`index.html` and the `assets` folder together when extracting the demo archive.

For the connected Owner demo, run `..\start-demo.ps1` from
`IT 3A\Apex_Triad_Co`. It starts the Functions emulator from this folder, then
the Windows API, a sync runner, and the Flutter Owner app. The sync runner
performs a read-only dry run and requires you to type `LIVE` before it writes
business data to the `clinch-demo` Firestore project. Review the sync output
before approving it. The launcher does not deploy Firebase Hosting.

To start only the Functions emulator manually from this folder:

```powershell
$env:ComSpec = "$env:SystemRoot\System32\cmd.exe"
Set-Location .\functions
npm install
Set-Location ..
$env:FUNCTIONS_DISCOVERY_TIMEOUT = '30'
firebase emulators:start --only functions --config firebase.functions-emulator.json
```

The Functions-only config disables Emulator UI, avoiding a startup failure if
the default UI port (4000) is already occupied. The main `firebase.json` stays
unchanged, so full Auth/Firestore emulator workflows can still use the UI.
Firestore and Authentication remain live unless their emulators are separately
configured; the demo launcher removes emulator host variables from the API and
sync runner so those services do not write to local emulators by accident.

## Data and secrets

The website uses the existing Firebase Auth and Firestore collections. The
owner app sync runner mirrors sales, stock changes, reviewed purchase receipt
fields, bookings, and job openings; it does not change the Firestore schema or
security rules. Receipt images are not stored by the sync runner.

Do not commit API keys, local secret files, service-account credentials, or
emulator output containing private data. The Functions local secrets file
`functions/.secret.local` is ignored by Git. Never deploy from this demo guide.
