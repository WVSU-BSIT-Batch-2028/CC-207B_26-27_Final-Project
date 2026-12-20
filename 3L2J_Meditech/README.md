# MediTech

MediTech is a Flutter + Supabase system with four client entry points: **Admin**, **Pharmacy**, **Customer**, and an optional **Design gallery** (no backend).

| Entry | Target | Purpose |
| --- | --- | --- |
| `lib/main_admin.dart` | Web / tablet | Approvals, catalogue, pharmacies, audit |
| `lib/main_pharmacy.dart` | Web / tablet | Inventory, reservations, LTO renewal |
| `lib/main_customer.dart` | Mobile / web | Search, reservations, Medipal assistant |
| `lib/main_gallery.dart` | Any | UI component gallery only |

---

## Prerequisites

- [Flutter](https://docs.flutter.dev/get-started/install) (Dart **3.13+**; see `pubspec.yaml`)
- [Supabase CLI](https://supabase.com/docs/guides/cli) and **Docker Desktop** (for local database)
- Chrome (typical for admin/pharmacy) or a connected device/emulator (customer)

Verify:

```bash
flutter doctor
supabase --version
```

---

## Setup

### 1. Install dependencies

From this folder (`3L2J_Meditech/`):

```bash
flutter pub get
```

### 2. Configure Supabase credentials

Runtime settings come from a JSON file passed at build/run time (not committed).

1. Copy the example (`copy env\prod.example.json env\prod.json` on Windows):

   ```bash
   cp env/prod.example.json env/prod.json
   ```

   For local development you can use `env/dev.json` instead (same shape).

2. Fill in `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (Supabase Dashboard → **Project Settings** → **API**, or from `supabase status` when running locally).

3. Set `APP_ENV` to `dev` or `prod` as appropriate.

`env/*.json` is gitignored; never commit real keys.

### 3. Backend (choose one)

#### Option A — Hosted Supabase (team / demo)

1. Create or use the linked Supabase project.
2. From `3L2J_Meditech/`:

   ```bash
   supabase link --project-ref <your-project-ref>
   supabase db push
   ```

3. Deploy edge functions if you use the customer assistant (see [supabase/functions/ai-assistant/README.md](supabase/functions/ai-assistant/README.md)).

CI in `.github/workflows/` can push migrations and deploy functions when repository secrets are configured.

#### Option B — Local Supabase (with demo seed)

From `3L2J_Meditech/`:

```bash
supabase start
supabase db reset
```

`db reset` applies migrations and runs `supabase/seed.sql` (demo users and branches). Use the API URL and **anon** key from:

```bash
supabase status
```

Put those values into `env/dev.json`, then run the apps with `--dart-define-from-file=env/dev.json`.

**Demo password (local seed only):** `Demo1234`

| Role | Sign in with | App |
| --- | --- | --- |
| Admin | `demo_admin` | Admin |
| Owner (La Paz) | `demo_owner` | Pharmacy |
| Pharmacist (La Paz) | `demo_pharma` | Pharmacy |
| Staff (La Paz) | `demo_staff` | Pharmacy |
| Owner, pending (Molo) | `demo_pending` | Pharmacy |
| Customer | `juan@demo.meditech.dev` or `09170000001` | Customer |
| Customer | `luke@demo.meditech.dev` or `09170000002` | Customer |

Do **not** load `seed.sql` on production.

---

## Run

All commands assume your shell is in `3L2J_Meditech/`. Replace `env/prod.json` with `env/dev.json` for local Supabase.

**Admin (Chrome):**

```bash
flutter run -d chrome -t lib/main_admin.dart --dart-define-from-file=env/prod.json
```

**Pharmacy (Chrome):**

```bash
flutter run -d chrome -t lib/main_pharmacy.dart --dart-define-from-file=env/prod.json
```

**Customer:**

```bash
flutter run -t lib/main_customer.dart --dart-define-from-file=env/prod.json
```

Add `-d <device-id>` from `flutter devices` when needed (e.g. Android emulator).

**Design gallery (no Supabase):**

```bash
flutter run -t lib/main_gallery.dart
```

### Hot reload

With `flutter run` active, save Dart files to hot reload; `r` / `R` in the terminal for manual reload / restart.

---

## Tests

**Flutter widget/unit tests:**

```bash
flutter test
```

**Database (pgTAP) — requires local Supabase:**

```bash
supabase db reset
supabase test db
```

---

## Project layout (short)

| Path | Contents |
| --- | --- |
| `lib/` | Flutter UI, routes, providers, services |
| `supabase/migrations/` | Postgres schema and RPCs |
| `supabase/functions/` | Edge functions (e.g. `ai-assistant`) |
| `supabase/seed.sql` | Local demo data only |
| `env/` | Runtime config (`*.example.json` committed; `*.json` local) |
| `test/` | Flutter tests |

---

## Troubleshooting

- **"Missing settings. Run with --dart-define-from-file=env/dev.json"** — You started the app without a define file, or the JSON keys are empty.
- **Sign-in works locally but not on hosted** — Confirm `env/prod.json` points at the same project where migrations were pushed.
- **Assistant unavailable** — Customers only; set `GEMINI_API_KEY` in Supabase and deploy `ai-assistant` (see function README).

---

Final project repo: see [../Readme.md](../Readme.md) for submission and Git workflow.