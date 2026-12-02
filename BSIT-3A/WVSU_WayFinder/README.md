# WVSU WayFinder

An interactive campus navigation and student services guide for West Visayas State University Main Campus, developed for **CC 207B – Application and Development Technologies** by BSIT-3A.

WayFinder helps students, visitors, and other members of the university community find campus locations, navigate to classrooms and offices, understand university procedures, and manage their class schedules.

## Core Features

- **Campus Directory:** Search buildings, classrooms, offices, facilities, and verified faculty records by name or room code.
- **Campus Maps and Floor Plans:** Explore interactive campus maps, building details, and highlighted rooms on supported floor plans.
- **Walking Route Navigation:** Select a manual or GPS-assisted starting point and preview walking routes with estimated distance and travel time. Unavailable routes and approximate entrances are identified rather than presented as verified directions.
- **Student Process Guides:** Browse university procedures, requirements, ordered steps, progress checklists, and available office relationships. Supported guides include the Activity Design guide and available official resources.
- **My Schedule:** Import timetable PDFs or images, review and correct extracted meetings, manage weekly classes, edit room and professor information, and configure reminders. Authenticated Live timetables synchronize across clients through Supabase.
- **AI Guide:** Ask natural-language campus questions, make contextual follow-up requests, access navigation and procedure actions, and receive personalized timetable assistance.

Supporting features include student authentication, guest access, account profiles, notifications, and a protected React administration dashboard for faculty and campus place management.

## Technology Stack

| Component | Technology |
| --- | --- |
| Mobile | Flutter 3.47.7, Dart 3.13.5 |
| Web | React 19.3.1, TypeScript 7.0.2, Vite 8.3.8 |
| Navigation | go_router, React Router DOM |
| Maps | flutter_map, latlong2, MapLibre GL JS, shared campus assets |
| Location | geolocator, browser Geolocation API |
| Backend | Supabase PostgreSQL, Auth, Storage, REST API, Edge Functions |
| Backend clients | supabase_flutter, @supabase/supabase-js |
| Timetable documents | file_picker, image_picker, pdfrx, PDF.js, mobile Google ML Kit text recognition |
| Local persistence | shared_preferences, browser storage |
| Notifications | flutter_local_notifications, timezone, browser Notifications API |
| AI | Google Gemini API, Supabase Edge Functions (Deno), deterministic application logic |
| Testing | Vitest, React Testing Library, PGlite, flutter_test, mocktail |

See `package.json`, `package-lock.json`, `mobile/pubspec.yaml`, and `mobile/pubspec.lock` for dependency constraints and resolved versions. The SDK versions above describe the final verification environment.

## Live and Demo Modes

**Live is the default.** Enable Demo at launch or build time using `VITE_DEMO_MODE=true` for React or `--dart-define=DEMO_MODE=true` for Flutter. Restart or rebuild to change modes.

| Capability | Live | Demo |
| --- | --- | --- |
| Campus navigation | Shared campus assets and available verified backend records | Bundled campus assets and demonstration routes |
| Faculty and procedures | Verified records where available, with supported bundled guides | Bundled demonstration records |
| Accounts | WVSU Google sign-in; Flutter also supports email/password | Simulated account flows |
| Timetables | Authenticated cloud synchronization; guest schedules remain local | Separate local demonstration state |
| AI Guide | Public campus assistance and local personal timetable assistance | Scripted demonstration replies |
| Administration | Authorized React administrators | Unavailable |

Demo does not connect to the production backend. Demo and Live student state are separate. Demo is not a complete offline synchronization system. On Android, the variants share an application ID, so installing one may replace the other.

See [mode setup and launch instructions](docs/demo-live-modes.md) for additional development context. The commands below reflect the final release verification workflow.

## Getting Started

### Prerequisites

- Git and a working Node.js/npm installation.
- Flutter SDK and the platform tooling required for your target (Android SDK/JDK for APK builds, Chrome for web development).
- Python 3 available as `python3` on PATH for the full web/database test suite.
- A configured Supabase project and public client credentials for connected Live functionality.

Run commands from the `BSIT-3A/WVSU_WayFinder` project directory unless otherwise specified.

### Configure Live

For React, copy `.env.example` to `.env.local` and set:

```dotenv
VITE_SUPABASE_URL=<project-url>
VITE_SUPABASE_ANON_KEY=<public-client-key>
```

For Flutter, copy `mobile/env.example.json` to `mobile/env.json` and set:

```json
{
  "SUPABASE_URL": "<project-url>",
  "SUPABASE_PUBLISHABLE_KEY": "<public-client-key>"
}
```

Use only public client keys in application configuration. Never commit private environment files, service-role keys, OAuth client secrets, or the Gemini API key. Demo requires no backend credentials. Unconfigured Live clients retain supported local features and report unavailable connected services.

### Run React (PowerShell)

```powershell
npm.cmd ci
$env:VITE_DEMO_MODE = 'false'
npm.cmd run dev -- --port 5173 --strictPort
```

For Demo, use a separate terminal:

```powershell
$env:VITE_DEMO_MODE = 'true'
npm.cmd run dev -- --port 5174 --strictPort
```

### Run Flutter (PowerShell)

```powershell
cd mobile
flutter pub get
flutter run -d chrome --web-port=8080 --dart-define=DEMO_MODE=false --dart-define-from-file=env.json
```

For Demo, from `mobile/`:

```powershell
flutter run -d chrome --web-port=8081 --dart-define=DEMO_MODE=true
```

For a phone or emulator, run `flutter devices` and replace the Chrome target and web-port arguments with `-d DEVICE_ID`.

## Production Builds

### React (project root)

```powershell
$env:VITE_DEMO_MODE = 'false'
npm.cmd run build -- --outDir dist/final-live

$env:VITE_DEMO_MODE = 'true'
npm.cmd run build -- --outDir dist/final-demo

Remove-Item Env:VITE_DEMO_MODE
```

### Flutter Web (from `mobile/`)

```powershell
flutter build web --release --dart-define=DEMO_MODE=false --dart-define-from-file=env.json --output=build/final-web-live
flutter build web --release --dart-define=DEMO_MODE=true --output=build/final-web-demo
```

### Flutter Android (from `mobile/`)

```powershell
flutter build apk --release --dart-define=DEMO_MODE=false --dart-define-from-file=env.json
```

The release APK is generated at `mobile/build/app/outputs/flutter-apk/app-release.apk` (relative to the project root). The verified Live build is approximately 117.3 MB. Copy it to a separate location before building another APK variant, since subsequent builds can overwrite the same output.

## AI Guide

The Live AI Guide uses a hybrid architecture combining deterministic handling, verified campus information retrieval, bounded conversational context, and Google Gemini. The external model is accessed through the Supabase `ai-guide` Edge Function, not directly from client applications.

The five implemented capability areas are:

1. **Verified campus assistance:** Answers campus and faculty questions using available verified records, with citations for grounded public answers.
2. **Conversational intelligence:** Retains relevant entity references across follow-ups and supports clarification of ambiguous questions.
3. **Intelligent navigation:** Resolves destinations and starting locations and provides map, route, and floor-plan actions.
4. **University process assistance:** Answers contextual questions about recorded requirements, steps, and policies and provides links to supported procedure details.
5. **Personalized schedule assistance:** Calculates current, next, today’s and tomorrow’s classes from authorized timetable data, with professor, classroom, time, and navigation follow-ups.

Recognized personal timetable queries are handled locally in the client; private schedule records and private conversational context are not forwarded to the public AI service. Account changes clear private conversation state. Public requests may be processed by Gemini; users should avoid entering sensitive personal information in public questions.

The public function implements input validation, bounded context, source validation, timeouts, and per-instance rate limiting. It provides clarification or unavailable-information responses when supported evidence is insufficient. The rate limiter is not a globally coordinated quota.

The last confirmed model configuration is `gemini-3.1-flash-lite`; deployment configuration can override the default. The Gemini API key belongs in Supabase Edge Function secrets. See [AI Guide deployment and operation](docs/live-ai-guide.md). The existing production function is already deployed; routine client builds do not require redeployment.

## Project Structure

```text
WVSU_WayFinder/
├── src/
│   ├── App.tsx                 # Active React routing
│   ├── wf/                     # Redesigned web application
│   │   ├── screens/            # Student-facing screens
│   │   ├── data/               # Campus catalog and floor-plan data
│   │   └── live/               # Auth, timetable and AI Guide integration
│   ├── admin/                  # Protected administration dashboard
│   ├── lib/                    # Shared web data and utility modules
│   └── features/               # Earlier screens and reusable feature code/tests
├── public/wf/                  # Web campus assets
├── mobile/
│   ├── lib/main.dart            # Flutter entry point
│   ├── lib/wf/                 # Active redesigned Flutter application
│   │   ├── app.dart            # Root application and routes
│   │   ├── core.dart           # Application state
│   │   ├── map.dart            # Campus map
│   │   ├── directory.dart      # Campus directory
│   │   ├── processes.dart      # Process guide UI
│   │   ├── schedule.dart       # Class schedules
│   │   └── live/              # Live account, timetable and AI services
│   ├── lib/data/               # Data repositories and clients
│   ├── lib/screens/            # Earlier and reused screens, including import
│   ├── assets/                # Campus data, photos and floor plans
│   └── test/                  # Flutter tests
├── supabase/
│   ├── migrations/            # Database schema and access controls
│   ├── functions/ai-guide/    # Public AI Guide backend
│   ├── production/            # Reviewed production compatibility SQL
│   └── tests/                 # Database tests
├── scripts/                   # Campus catalog and route utilities
└── docs/                      # Technical documentation
```

The earlier application trees remain for reference, reusable functionality, and tests. The active entry points select the redesigned interfaces. React and Flutter share campus identifiers and generated data, not a single cross-language implementation of all application logic.

## Backend and Data Management

### Fresh Supabase Installation

The migration chain is intended for a **new empty project or disposable local test database**. Apply the reviewed migrations in order:

| Migration | Purpose |
| --- | --- |
| 0001 | Places |
| 0002 | Canonical faculty directory |
| 0003 | Private schedules |
| 0004 | Processes |
| 0005 | Entrances, walkways and floor plans |
| 0006 | Building cards and polygon links |
| 0007 | Room labels and blueprint positions |
| 0008 | Reviewed room directory, aliases and room types |
| 0009 | Walkway evidence and direction |
| 0010 | Administrator membership and campus directory policies |
| 0011 | Faculty administrator view, save RPC and verified public endpoint |
| 0012 | Connected student timetable RPCs and upload restrictions |
| 0013 | Guarded administrator place view and save RPC |
| 0014 | Student timetable editing and atomic replacement RPCs |

Configure authentication providers and callback URLs, publish reviewed campus and procedure data, and configure and deploy the AI Guide using the linked deployment instructions. Migrations alone do not populate every production record or configure external services.

### Existing Production Database

**Do not replay the fresh-install migration chain, run `supabase db push`, or repair migration history against the existing manually configured production database without a reviewed reconciliation.** The production project uses manually applied SQL and existing records.

The reviewed [faculty compatibility patch](supabase/production/faculty_directory_compatibility.sql), [rollback script](supabase/production/faculty_directory_rollback.sql), and [historical faculty import reference](supabase/drafts/faculty_directory_import_reference.sql) are retained for maintenance and recovery, not routine installation.

Before any approved database change, export and protect the schema, grants, and data, back up Storage objects separately, and rehearse on a disposable restored copy. Review access controls, preservation checks, and rollback consequences. Apply only the approved change after reconciliation and verify public, authenticated, and administrator access. Do not assume historical record counts still represent the current database.

See [administrator place deployment](docs/admin-place-deployment.md) for the guarded place management deployment procedure.

### Authentication and Private Timetables

Live Google sign-in uses Supabase Auth and accepts confirmed WVSU accounts. Configure the Google provider and the actual web and mobile callback URLs in Supabase Auth. For the React local Live launch above, allow `http://localhost:5173/login` (or the exact origin actually used). Keep OAuth secrets on the backend.

Authenticated schedules are stored in `class_sessions`, with private uploads in `schedule-images`. Row-level security and account-scoped operations restrict access. Imports are reviewed before saving; append and replacement operations support schedule management. Guests retain local schedules. Browser reminders require permissions and an active tab; Flutter implements native scheduled reminders.

### Administrator Dashboard

Open `/admin` in the React Live application. An authorized database operator provisions administrator membership in `public.wayfinder_admins` using the corresponding Auth UUID and active membership flag. Supabase Auth and database authorization govern administrative access; a client publishable key does not grant administrator privileges.

Faculty management uses the canonical `public.faculty_directory`, guarded `wayfinder_admin_faculty` view and `save_wayfinder_faculty` RPC. Campus place management uses the guarded place view and save RPC. Public directory access is limited to the appropriate published or verified records and public fields.

The read-only **Processes** menu shows existing guides, requirements, steps, and student visibility. It uses the administrator-only RPC installed by [migration 0020](supabase/migrations/0020_wayfinder_admin_processes.sql).

### Campus Catalog and Routing

Generate or validate the shared campus catalog using the reviewed seed data and local PGlite environment:

```powershell
node scripts/build-map-catalog.mjs --check
```

When intentionally updating reviewed catalog data, use `node scripts/build-map-catalog.mjs` and review the generated changes before committing. Historical draft SQL is not an authoritative published catalog.

Verified location relationships connect building polygons, rooms, offices and floor plans. Missing classroom or office matches remain unconfirmed rather than being guessed. Routes use available walkway evidence, respect blocked and directional links, and distinguish estimated previews from verified routes. A floor plan may remain available even when a walking route cannot be calculated.

For building photo maintenance, see [BUILDING_PHOTOS_GUIDE.md](BUILDING_PHOTOS_GUIDE.md).

## Testing

From the project root:

```powershell
python3 --version
npm.cmd test
npx.cmd tsc --noEmit
npx.cmd --yes deno check supabase/functions/ai-guide/index.ts
```

The web suite includes unit, interface, flow, Edge Function, and database tests. Database tests use a local PGlite database rather than the production project. Tests that require backend behavior use controlled test configurations and mocks. On Windows, ensure `python3` resolves to an installed interpreter, not the Microsoft Store execution alias.

From `mobile/`:

```powershell
flutter pub get
flutter analyze
flutter test --concurrency=1
```

## Release Verification

Final automated verification conducted on **December 1, 2026**, with the tested source and resolved lockfile recorded in commit `5f18e5e`.

| Verification | Result |
| --- | --- |
| React, SQL and Edge Function regression suite | 420/420 passed (46 test files, including 67 Edge Function tests) |
| TypeScript type checking | Passed |
| Flutter static analysis | 0 errors, 0 warnings, 12 informational lints |
| Flutter regression suite | All passed |
| Deno Edge Function type checking | Passed |
| React Live production build | Passed |
| React Demo production build | Passed |
| Flutter Live web build | Passed |
| Flutter Demo web build | Passed |
| Flutter Live Android APK build | Passed (117.3 MB) |

The Flutter builds emitted a CupertinoIcons font warning. The Android build also reported future Gradle, Android Gradle Plugin, and Kotlin compatibility warnings. These did not prevent successful builds. Physical Android acceptance, including sign-in, native reminders, navigation and the latest process resource actions, remains pending at the time of this verification record. iOS build and device verification has not been established.

## Known Limitations and Future Work

- Campus records, procedure requirements, deadlines, entrance points and walking routes require continued verification with the university.
- Indoor navigation uses available floor plans and highlights; continuous indoor positioning is not implemented.
- Walking routes and travel times are estimates where appropriate, not guarantees of accessibility or physical route accuracy.
- AI assistance is limited by available evidence, query recognition and external service availability. Filipino and Hiligaynon language quality requires further review; personalized timetable replies are currently in English.
- Personal schedule assistance reflects recorded weekly meetings, not actual cancellations, holidays or temporary classroom changes.
- Browser reminders are limited by browser permissions and active-tab behavior. Native notification delivery depends on device settings and operating system restrictions.
- Demo is a separate demonstration mode, not a complete offline synchronization solution.
- Future enhancements include expanded administrative publishing workflows, improved offline access and accessibility, further route surveys, expanded multilingual and personalized assistance, and formal usability evaluation.

## Project Team

BSIT-3A — West Visayas State University

- Mark Henry Alejandro
- Bryan Roy Cartera
- Justine Luis Dasa
- Daniella Dayrit
- James Remegio

AI-assisted development and individual contributions are documented in the accompanying final project documentation and AI Usage Log.
