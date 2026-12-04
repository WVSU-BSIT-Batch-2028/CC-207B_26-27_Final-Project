# Demo and Live mode development

React and Flutter each run one redesigned app. Live is the default. Demo is enabled at launch or build time and shows a **Demo Mode** banner. Restart the dev server or rebuild the app to change modes.

## Configure Live

- **React.** Copy `.env.example` to `.env.local` in the repository root. Set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` to the project URL and public key. Without these values, campus assets, reviewed offline routes, and local schedules remain available. Faculty shows that it requires a connection.
- **Flutter.** Copy `mobile/env.example.json` to `mobile/env.json`. Set `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. Set the mode on the command line. Demo needs no environment file.

Flutter Live uses the existing Supabase Auth project for timetable accounts. WVSU Google sign-in and email/password sign-in share the same timetable session. Apply `0012_student_timetable.sql` after `0003_schedule.sql`, then apply `0014_manage_student_timetable.sql` for editing and replacing saved timetables. Enable email/password authentication in Supabase. The upload is stored in the private `schedule-images` bucket, and confirmed meetings are stored under the signed-in account. Account creation uses the project's email confirmation settings. An unconfigured local Flutter preview keeps its timetable on the device.

Both local configuration files are gitignored. Use only public keys in either client. React excludes the Supabase URL, key, and MapTiler key from Demo bundles. Flutter skips reading those settings in Demo.

## Launch all four versions

Run the first two commands from the repository root in separate PowerShell terminals. Install the web dependencies first with `npm.cmd install` if needed.

| App | Mode | Command |
| --- | --- | --- |
| React | Live | `$env:VITE_DEMO_MODE = 'false'; npm.cmd run dev -- --port 5173 --strictPort` |
| React | Demo | `$env:VITE_DEMO_MODE = 'true'; npm.cmd run dev -- --port 5174 --strictPort` |
| Flutter | Live | `flutter run -d chrome --web-port=8080 --dart-define=DEMO_MODE=false --dart-define-from-file=env.json` |
| Flutter | Demo | `flutter run -d chrome --web-port=8081 --no-web-resources-cdn --dart-define=DEMO_MODE=true` |

Run the Flutter commands from `mobile/` after `flutter pub get`. The Demo web command serves the renderer locally. To launch on a phone or emulator, use `-d DEVICE_ID` in place of the Chrome, port, and CDN flags. Find the device ID with `flutter devices`.

## Production builds

React, from the repository root in PowerShell:

```powershell
$env:VITE_DEMO_MODE = 'false'
npm.cmd run build -- --outDir dist/live
$env:VITE_DEMO_MODE = 'true'
npm.cmd run build -- --outDir dist/demo
```

Flutter web, from `mobile/`:

```powershell
flutter build web --output=build/web-live --dart-define=DEMO_MODE=false --dart-define-from-file=env.json
flutter build web --output=build/web-demo --no-web-resources-cdn --dart-define=DEMO_MODE=true
```

Flutter Android, from `mobile/`. Both builds write to the standard release APK path, so copy the first artifact before building the second.

```powershell
flutter build apk --release --dart-define=DEMO_MODE=false --dart-define-from-file=env.json
Copy-Item build/app/outputs/flutter-apk/app-release.apk build/wayfinder-live.apk
flutter build apk --release --dart-define=DEMO_MODE=true
Copy-Item build/app/outputs/flutter-apk/app-release.apk build/wayfinder-demo.apk
```

## Feature availability

| Feature | Demo React and Flutter | Live React and Flutter |
| --- | --- | --- |
| Home and schedule | React starts with an empty timetable. Flutter includes the sample timetable. Both support demo time and manual entry | Blank on first run. Flutter syncs the signed-in timetable when Supabase is configured. React manual entries stay in the browser |
| Student sign-in and profile | Existing simulated sign-in and editable sample profile | React and Flutter support WVSU Google sign-in. Flutter also supports email/password for timetable accounts. Guest campus access stays available |
| OCR and PDF import | React reads uploaded PDFs and images in the browser. Flutter uses preset scan results in this mode. Both offer editable review | Flutter imports uploaded PDFs and images with editable review. React links to manual entry |
| Reminders and room change | Existing in-app demonstration, including the lock-screen example | Unavailable message |
| Ask WayFinder | Existing scripted replies | Verified-campus answers through the configured `ai-guide` Edge Function. [Setup and limits](live-ai-guide.md) |
| Map, rooms, floor plans, My Location | Bundled campus and floor plans. One-time location fix and manual pin | Same campus assets and location features |
| Walking directions | Reviewed offline graph with red-line routes for connected entrances | Verified graph, with reviewed bundled routes when unconfigured or empty. Connected red-line routes fill gaps and show estimated access. Failed requests offer Retry |
| Faculty | Labeled sample records | Verified `faculty_directory` records with office links when configured |
| Offices and university processes | Bundled office and process guides, including the sample activity guide | Bundled offices and transcript guide. The sample activity guide is excluded |
| External links and contact actions | Web keeps campus references visible and suppresses outbound links, calls, and mail actions. Flutter suppresses external link and phone actions | Existing links and contact actions. Flutter copies official links and phone numbers for the user to open |
| Admin dashboard, faculty and campus management | Web shows a Live Mode notice | React uses existing Supabase Auth, membership, and admin APIs. Flutter has no admin dashboard |

Student state is saved as `wf-demo-state-v1` or `wf-live-state-v1` in browser local storage and Flutter preferences. The older `wf-state-v1` key remains on the device and is ignored because it can contain sample identities and timetables. Web admin session storage belongs to Live. On Android the build variants have the same app ID. Installing one may replace the other's executable, while each reads only its own saved student state.

## Ownership for parallel development

| Owner | Main files and directories | Remaining work |
| --- | --- | --- |
| Demo developer | `src/wf/demo/`, `mobile/lib/wf/demo/`, `src/data/demo/`, `mobile/assets/demo/`, and the estimated route preview data in `src/wf/data/redWalkways.ts` and `mobile/assets/wf/red-walkways.json` | Rehearse the existing offline sequence. Refine scenario behavior and sample fixture consistency as needed. Retest the no-backend guarantee whenever adding a demo action |
| Live developer | `src/wf/live/`, `mobile/lib/wf/live/`, `src/lib/data/live.ts`, `mobile/lib/data/` live repositories, and `src/admin/` | Verify deployed faculty, admin permissions, walking routes, and the AI Guide. Plan student authentication, import, and notifications behind the shared UI |
| Shared | `src/config/mode.ts`, `mobile/lib/core/mode.dart`, both `wf/services` contracts, routers, screen widgets, and the genuine campus catalog and assets | Coordinate contract or screen changes. Keep shared screens focused on rendering and add mode-specific data behavior in the appropriate directory |

The old standalone screen trees remain in the repo for reference and tests. The active React and Flutter routers select the behavior used by the redesigned UI. The separate campus preview entry points honor the same mode flags.

## Local checks

The full web suite includes the local route-survey conversion tests. Put a working `python3` on the terminal's PATH before running it.

```powershell
npm.cmd test
node scripts/build-map-catalog.mjs --check
Set-Location mobile
flutter analyze
flutter test
```

The mode tests cover the Demo indicator, state isolation, unavailable routes, offline routes, and faculty behavior. Live smoke tests against a configured project and on-campus or device verification are separate from these local checks.


ph.edu.wvsu.wayfinder://login-callback/