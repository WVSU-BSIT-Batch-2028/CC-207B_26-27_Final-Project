# WVSU WayFinder (Flutter)

The redesigned mobile client shares campus assets and place IDs with the web app. Live uses the configured Supabase project. Demo uses bundled data and simulations.

## Run

Requires Flutter 3.41+ / Dart 3.10+, Android (at least API 23; the installed Flutter SDK may require newer) or iOS 15.5+.

```bash
flutter pub get
flutter run -d chrome --dart-define=DEMO_MODE=false --dart-define-from-file=env.json
flutter run -d chrome --no-web-resources-cdn --dart-define=DEMO_MODE=true
```

`DEMO_MODE` defaults to `false`. Create `env.json` from `env.example.json` for the Live command. Demo needs no credentials. See [commands for both platforms and contributor ownership](../docs/demo-live-modes.md).

Live Google sign-in uses the configured Supabase Google provider. Add the Flutter Web origin with a trailing slash (for example, `http://127.0.0.1:5181/`) and `ph.edu.wvsu.wayfinder://login-callback/` for Android and iOS to the allowed redirect URLs in Supabase. Students sign in with a confirmed `@wvsu.edu.ph` Google account.

`env.json` is gitignored. Use public Supabase and map keys only. Android builds use Gradle 8.14.3, Android Gradle Plugin 8.11.1 and Kotlin 2.2.20 to support the installed Flutter toolchain. Use a full Java 21 JDK that includes `jlink`; a stripped runtime such as an IDE’s bundled JBR may not work. Select it with `flutter config --jdk-dir=/path/to/jdk21` if Flutter selects a newer incompatible JDK. iOS builds require full Xcode and CocoaPods; the Podfile sets the ML Kit minimum deployment target.

## Live sign-in and first-time profiles

Live login offers one Continue with Google button for new and returning users,
alongside Continue as guest. Email account access remains available in My Schedule.
After authentication, accounts missing profile fields or consent complete the same
three-step profile setup used in Demo. Profile details are saved in the signed-in
user's Supabase metadata. Email sign-up may require email confirmation before login.

For Google redirects, add the Flutter web origin to Supabase Authentication → URL
Configuration → Redirect URLs. A stable local launch is:

```bash
flutter run -d chrome --web-port=7357 --dart-define=DEMO_MODE=false --dart-define-from-file=env.json
```

Allow `http://localhost:7357/` for that launch, the deployed app origin for production,
and `ph.edu.wvsu.wayfinder://login-callback/` for Android/iOS. The native callback scheme
is registered in AndroidManifest.xml and Info.plist. Google must also be enabled
in Supabase Authentication → Providers with the corresponding Google OAuth client.
The client never saves passwords in profile metadata.

## Legacy schedule importer

The following importer, document storage, SQL mappings, and OS reminders belong to the previous Flutter UI. The redesigned Live app supports manual class entry and import. The redesigned Demo app simulates the scan and reminder.

1. On Home, tap **Add my Schedule**, then **Choose schedule file**.
2. Select the IUIS timetable or Certificate of Registration (COR) exported as a PDF, PNG, JPG or WebP (up to 20 MB; PDFs up to 20 pages).
3. Review the detected subjects, days, times, rooms and professors. Edit uncertain fields or uncheck unwanted meetings. Missing rooms remain unconfirmed and can be completed later, as allowed by the SQL schema. Classes can still be added manually.
4. Leave **Enable class reminders** on and save. Allow phone notification permission. On Android, allow exact alarms for timely reminders; without exact access, reminders can be delayed by Android.

PDF text and image/scanned-PDF recognition are processed locally. The document is not sent to a server. When saving, room codes can be checked against the configured campus directory; unrecognized rooms remain unconfirmed. Each selected document is copied from the picker cache into private app storage before recognition. Its preview remains visible on the import screen and under **My Schedule → Saved schedule files**, including when zero meetings were detected. The recognized text and reviewed classes are stored on this device. **Review classes from this file** reopens a saved upload after restarting the app. Previously uploaded reference images remain viewable and removable.

The parser supports row tables with section/number prefixes, course codes in different columns, subject titles in header-defined tables, weekday names or abbreviations (including MWF and TTh), 12/24-hour time ranges, OCR spacing around colons/AM/PM, and room/professor columns in different orders. Weekday headings and text geometry are used for weekly grids whose class blocks print time ranges. It reconstructs rows from PDF character positions and OCR text positions. Recognition is best effort: check every extracted meeting. The supplied screenshot shows the failed import result, not the original timetable, so its exact format is not yet verified. Grids with no printed times in class blocks and unusual layouts may require manual correction. **Review recognized text → Read these details** lets a student fix missed details without losing the selected file or starting over. Recognition never invents a class time from the visual height of a colored block. Image OCR requires the Android/iOS app; a browser preview cannot run native ML Kit.

Imports append to existing classes and skip duplicate meetings. A course meeting several days a week creates a class entry for each day. Times and reminders use Asia/Manila regardless of device timezone.

## Schedule SQL compatibility

`../supabase/migrations/0003_schedule.sql` matches the supplied schema. New class/upload IDs are UUID v4 values. Saved class records use `upload_id`, `start_time`, `end_time`, `tz`, `room_code_raw`, `room_place_id`, `professor_name` and `remind_minutes`. Old camelCase preferences still load, preserving existing classes and reminder IDs. Validation enforces the schema's subject/day/time/timezone/reminder constraints. Changes are persisted before the UI or reminders are notified; failed writes do not replace the current class list.

Saved upload metadata includes `id`, `storage_path` and `uploaded_at`, plus local display name and recognized text. The path resolves inside app-private storage. Imported classes reference that local upload ID. These are local equivalents of the SQL records: Supabase Auth, RLS and the private bucket policies are unchanged. The SQL bucket's 5 MB image-only limit applies to future authenticated cloud uploads, while this app's 20 MB PDF/image imports stay local. No student owner ID or anonymous cloud access is fabricated.

## Class reminders

Phone notifications include the subject, start time, classroom and professor, and repeat weekly, including when the app is closed. Editing or deleting a class updates or cancels its reminder. Android receivers restore scheduled reminders after a reboot. Notification permission is requested when saving an import with reminders enabled, or when tapping **Enable class reminders** in My Schedule; startup does not show permission prompts.

The schedule page shows permission and scheduling status. Android exact-alarm denial uses an inexact fallback. OS power restrictions, disabled notifications or a force-stopped app can prevent timely delivery. A maximum of 64 class reminders is scheduled, with a warning for additional classes. Reminders continue every week until you turn them off or delete the classes; there is no automatic semester end date. Desktop/web retain the existing in-app reminder fallback.

Dependencies are pinned for the verified APIs: [ML Kit text recognition 0.15.1](https://pub.dev/packages/google_mlkit_text_recognition/versions/0.15.1), [pdfrx 2.4.8](https://pub.dev/packages/pdfrx/versions/2.4.8), and [local notifications 19.5.0](https://pub.dev/packages/flutter_local_notifications/versions/19.5.0).

## Redesigned features

- Home, Schedule, Map, and Directory share the same layout in both modes.
- The campus map, room search, floor plans, and reviewed bundled walking routes work offline.
- Configured Live builds can read the verified graph and faculty directory from Supabase.
- Demo uses the shared sample faculty fixtures from `assets/demo` and `../src/data/demo`.
- Schedule entries remain on the current device and use separate storage keys for each mode.

## Validation

```bash
flutter analyze
flutter test
flutter build apk --debug
# Optional manual read-only check against live Supabase:
flutter test --dart-define-from-file=env.json integration_live/
```

Before releasing, verify an actual IUIS/COR export and a clear screenshot on a phone. Confirm notification delivery with the app closed, permission denial, an edited/deleted class and Android reboot behavior. Native OCR and actual notification delivery need a device; Dart tests cover parser/import review, persistence, timezone calculations and native scheduling through a fake backend.

## Timetable edits and replacement

Migration `../supabase/migrations/0014_manage_student_timetable.sql` defines the
account-scoped edit and replacement RPCs using existing RLS. Replacement deletes
and inserts inside one database transaction; failed imports preserve the old classes.
Original upload records/files remain available. Upload additional classes keeps the
existing timetable and skips duplicates. Class code/description changes apply to all
meetings of the subject; room changes apply only to the selected meeting and clear
the old mapped room. Local device schedules support both operations without SQL.
