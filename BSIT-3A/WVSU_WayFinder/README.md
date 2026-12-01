# WVSU WayFinder

Campus wayfinding for WVSU Main Campus (CIT 210 – Web Systems and Technologies).
The redesigned clients share the same place IDs and support Live and Demo modes.

- **Web app** (React + Vite + TypeScript) in this folder: the CIT 210 submission.
- **Mobile app** (Flutter) in [`mobile/`](mobile/README.md).

## Demo and Live modes

**Live is the default.** Set `VITE_DEMO_MODE=true` for React or pass `--dart-define=DEMO_MODE=true` for Flutter to enable Demo. See [launch and build commands, feature availability, and development ownership](docs/demo-live-modes.md).

## Design (2026-11-28 redesign)

Both apps follow the WayFinder design in `~/Downloads/WayFinder-SVGs` (exported from the clickable prototype in `~/Downloads/WayFinder-Prototype/site`).

- **Web:** `src/App.tsx` routes to the redesigned screens in `src/wf/`. The prototype stylesheet is `src/wf/app.css`, and its data is in `src/wf/data/`. Logos, building photos, blueprints and floor plans are in `public/wf/`.
- **Mobile:** `lib/main.dart` runs `lib/wf/` (`WFApp`). It uses the same routes, `assets/wf/wayfinder.json` (generated from the prototype data), and the Signika and Fira Sans fonts.
- **Content:** both modes use the bundled campus map, rooms, and floor plans. Demo enables the existing student sign-in, timetable scan, and Ask WayFinder simulations. Live reads faculty profiles from the configured Supabase project and shows an unavailable state for unfinished student features.
- **AI Guide:** redesigned Live builds use the Supabase Edge Function to answer from verified campus records. Demo keeps its scripted answers. See the [AI Guide deployment and operation guide](docs/live-ai-guide.md).
- **Previous UI:** the old screens (`src/LegacyApp.tsx` and `src/features/`, `mobile/lib/app.dart` and `mobile/lib/screens/`) remain available for reference and tests.

## Data rules

- **Submitted room catalog:** `node scripts/build-map-catalog.mjs` evaluates the migrations and room seed in local PGlite and generates the shared web/Flutter catalog. Run it after updating the reviewed seed. Use `node scripts/build-map-catalog.mjs --check` to verify the catalog and images and audit older drafts. Draft SQL is replayed in a separate local database for the audit and excluded from the catalog.
- **Redesigned directions:** the six campus-verifier-approved walks from CICT are bundled from `supabase/seed/campus_walkways.sql`. A configured Supabase project with verified edges supplies the live graph. Apply the walkway seed after `room_directory.sql` to publish the same graph to Supabase. With no connected entrance, the app leaves the floor plan available.

- **Live mode:** faculty reads require Supabase configuration and return verified rows. Failed requests offer **Retry**. Missing configuration shows an unavailable message.
- **Demo mode:** labeled demo faculty fixtures and existing scenarios run without backend connections. Student state and preferences are separate from Live.
- **Unconfirmed locations:**
  - A room code that doesn't match a verified place is kept as typed and shown as *Room location unconfirmed*.
  - Teachers without a verified office link show *Office location unconfirmed*.
- **Private schedules:** classes entered in the redesigned app are stored on the current browser or device. Live starts with an empty timetable. Connected Flutter Live saves confirmed imports to the signed-in account. React Demo can import PDFs and images in the browser.

## Setup

Follow the [mode setup and exact run commands](docs/demo-live-modes.md). For Flutter platform requirements, see the [mobile README](mobile/README.md).

### Supabase for a fresh installation

This sequence is for a new, empty project or a local test database. For the manually configured production project, use the compatibility procedure below.

1. Apply `supabase/migrations/0001`–`0013` in order:
   - `0001` places
   - `0002` canonical `faculty_directory` table
   - `0003` private schedules
   - `0004` processes
   - `0005` entrances, walkways and floor plans
   - `0006` building cards: links map polygons to places, plus `description` and `photo_url`
   - `0007` room labels and room positions on blueprints
   - `0008` reviewed room directory, aliases and room types
   - `0009` walkway evidence and direction
   - `0010` administrator membership and campus directory policies
   - `0011` faculty admin view, save RPC and verified-only public endpoint
   - `0012` connected student timetable RPCs and upload restrictions
   - `0013` guarded administrator place view and save RPC
2. Follow the [AI Guide deployment instructions](docs/live-ai-guide.md) to configure the server-side Gemini key and deploy the Edge Function.

### Google sign-in on React

In Live mode, **Continue with Google** uses Supabase Auth and accepts confirmed `@wvsu.edu.ph` Google accounts. Enable the Google provider in Supabase and allow each React origin's `/login` URL in **Authentication → URL Configuration**. For the local Live demo, use `http://127.0.0.1:5174/login`. Keep the OAuth client secret in Supabase.

### Admin dashboard and faculty directory

On the React web app, open `/admin` and sign in with a Supabase Auth email and password. An authorized database operator provisions the Auth user's UUID in `public.wayfinder_admins` with `is_active = true`. The browser uses the same publishable key as the student app. The user's access token and the database membership check authorize admin actions.

Students use **Directory → Faculty** in the redesigned web and Flutter apps. The public endpoint reads verified profiles and public columns from `public.faculty_directory`. Active administrators read drafts and review metadata through `wayfinder_admin_faculty` and save through `save_wayfinder_faculty`. The RPC authorizes each write using `is_wayfinder_admin()` and stamps new verification from the authenticated account. UUIDs, foreign keys, and publication constraints are enforced by the canonical table.

### Existing production database

The inspected project has 407 faculty records, including 406 verified and one unverified, and one administrator membership. It uses manually applied SQL. The reviewed [compatibility patch](supabase/production/faculty_directory_compatibility.sql) is independent of the fresh-install chain. The archived [faculty import](supabase/drafts/faculty_directory_import_reference.sql) is retained as historical reference outside the migrations directory.

1. Before any approved cutover, capture a database recovery point and export schema, grants, and data to protected storage. Back up Storage files separately. Restore and rehearse on a disposable copy.
2. Review the full compatibility patch and run it as `postgres` in one SQL Editor submission on the restored copy. It checks the inspected baseline, briefly locks faculty and membership writes, restricts browser roles, creates the admin view and RPC, and compares full-row fingerprints before commit. If the counts or schema changed since inspection, reconcile the evidence and revise the preflight for review. Keep the existing remote migration ledger untouched.
3. On the restored copy, check the Data API using anonymous, ordinary authenticated, and administrator sessions. The public endpoint must return only verified profiles for all three sessions and deny the private fields. Check admin-only view and save access, retained UUIDs and office links, membership revocation, and the existing campus, schedule, and process flows.
4. After explicit production approval, apply only the compatibility patch during the reviewed change window and deploy the compatible clients. The script requests a PostgREST schema reload. Confirm the public endpoint and admin read access, then verify the preservation counts. Run test writes on the restored copy.

If a preflight or preservation check fails, roll back the open transaction before retrying. For post-commit recovery, prefer reverting the client while keeping the database protections if the prior client is compatible. The transactional [rollback script](supabase/production/faculty_directory_rollback.sql) removes the added view, RPC and restrictive policy, and reconstructs the original grants from the patch's catalog snapshot. It preserves edits made after deployment. Restoring those grants also restores the old metadata visibility, so review and approve that tradeoff before running the rollback. Use the pre-change export or recovery point if targeted rollback is insufficient.

For the Stage C.1 release, verify the previously applied student timetable migration, then apply only `0013_wayfinder_place_admin.sql`. Verify the place view and save RPC before releasing the updated admin dashboard. Follow the [Stage C.1 deployment order](docs/admin-place-deployment.md#future-deployment-order).

### Tappable buildings (Campus Map)

Tapping a building drawn in our MapTiler "Wayfinder" dataset opens its place card. The card always
shows the dataset name (`name:en`, else `name`). Extra details appear only from a **verified** record:

- **Link a polygon to a place:** insert into `building_features (feature_id, place_id, status)`. Use the
  polygon's `place_id` property from the dataset as `feature_id` and the shared place ID as `place_id`,
  with `status = 'verified'`. A building drawn as two polygons gets two rows pointing at one place.
- **Description and photo:** set `places.description` and `places.photo_url` (a public image URL).
  Without a photo, the card shows "Building photo coming soon". To collect and add photos, see
  [`BUILDING_PHOTOS_GUIDE.md`](BUILDING_PHOTOS_GUIDE.md).
- **Offices, rooms, floors:** come from verified `places` rows whose `parent_id` is the building.
- **Floor plan:** export the approved Canva blueprint as PNG, upload it to a public bucket, and add a
  verified `floor_plans` row for the building and floor. The card then shows *View floor plan*.

## How to test

```bash
npm test          # Vitest: unit, component and flow tests, plus migration/RLS tests in PGlite
npm run build     # type-check + production build
```

- **Web tests:** they never read `.env.local`. Tests that need live behavior stub the environment and `fetch`.
- **Database tests:** `supabase/tests` runs the SQL migrations in an in-process Postgres (PGlite) with stand-ins for Supabase's `auth` and `storage` schemas. That proves the SQL and access rules, not that anything is applied to a live project.
- **Mobile tests:** see [`mobile/README.md`](mobile/README.md).

## Still needed for a live demo

- Apply migrations 0003–0006.
- Link building polygons to verified places (`building_features`).
- Publish verified places with coordinates, entrances, walkways and floor plans.
- Link verified faculty profiles to verified office records. A room in the bundled catalog opens its floor plan directly.
- Add a MapTiler key.
- Deploy `ai-guide`.
- Have a native speaker review the Tagalog and Hiligaynon text.
- Add background push reminders, which need a service worker, VAPID keys and a scheduler.

### React timetable parity with Flutter

React Live now offers Google sign-in and first-time profile setup while retaining
guest access. Signed-in users share `class_sessions`, private schedule uploads, and
profile metadata with Flutter. Guests save schedules only in the current browser.
Home and My Schedule use the same timetable state, including uploaded and edited
classes. PDF/image imports open a review before saving; additional uploads append
and skip duplicate meetings. Replacement requires confirmation and saves atomically.
Class details support code, description, selected meeting room, and subject professor.

Migration `supabase/migrations/0014_manage_student_timetable.sql` defines the cloud
class edit and replacement RPCs. Allow the React `/login` callback URL
(for example `http://localhost:5173/login`) in Supabase Auth redirect settings.
Browser reminders require explicit permission and the tab to remain open; Flutter
provides native background reminders. Notifications are available in profile settings
and the notifications screen. No passwords or authentication tokens are displayed.
