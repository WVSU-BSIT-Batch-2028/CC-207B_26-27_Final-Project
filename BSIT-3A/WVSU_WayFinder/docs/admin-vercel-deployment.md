# WayFinder admin upgrade — Vercel deployment

## Database

Apply `supabase/migrations/0023_admin_management.sql` after migrations 0001–0022. Test against a staging Supabase project first. This adds guarded place deletion, role management, seven map-record editors, building polygon storage, and map audit triggers. It does not delete existing records. No live migration was applied by this implementation.

The first administrator still needs an active row in `wayfinder_admins`, created by the database owner. Existing admins can then grant or revoke other accounts through Users. Self-role changes and deleting referenced places/map records are refused. Role changes and user deletion share a membership lock.

## Vercel configuration

Use the project root containing `package.json`, `api/`, `server/` and `vercel.json`. Build: `npm run build`; output: `dist`; Node.js runtime. Deploy the entire repository, not only `dist`.

Set these environment variables in Vercel:

| Variable | Value |
| --- | --- |
| VITE_DEMO_MODE | false |
| VITE_SUPABASE_URL | Your Supabase project URL |
| VITE_SUPABASE_ANON_KEY | Public anon key |
| APP_ORIGIN | Exact deployed HTTPS origin, e.g. https://wayfinder.example.com |
| ADMIN_SESSION_SECRET | Random 32-byte secret represented as 64 hexadecimal characters |

Generate the secret locally using `node -e "console.log(require('node:crypto').randomBytes(32).toString('hex'))"`. Store it only in server environment configuration. Never add a VITE_ prefix. Use different secrets and APP_ORIGIN values for staging/preview and production; configure a stable preview domain when testing. Rotating the secret signs out existing admins. No service-role key is needed or accepted by the browser.

The Vercel catch-all function `/api/admin/[...path].js` handles login, restore, logout, approved REST/RPC requests and building photo upload. Authentication tokens are sealed in an AES-256-GCM encrypted HTTP-only, SameSite=Strict cookie (Secure on Vercel). Sessions have an eight-hour absolute lifetime. The server refreshes upstream access tokens and checks active administrator membership on every protected request. Browser responses expose only user metadata and expiry. Previous localStorage admin credentials are removed on startup.

HTTP-only cookies prevent JavaScript from reading tokens; they do not make XSS harmless. Injected same-origin code can still make requests using an active session. Keep content escaped and dependencies maintained. Requests require a custom header, reject cross-site origins and use a strict endpoint allowlist.

## Local development

Run `npm run dev` and use `http://localhost:5173` (or the port Vite reports). Vite runs the same server handler. Local sessions use an ephemeral encryption key if no secret is supplied; restarting Vite signs admins out. LAN IP access to the local admin proxy is intentionally rejected. Public/student views retain their existing behavior. Restart Vite after this upgrade so the middleware loads.

`npm run preview` serves static output only; use Vercel Preview to validate the complete production deployment.

## Admin behavior

- Location deletion asks for confirmation and checks the exact revision. Linked records must be reassigned/removed first; archive remains available.
- Faculty, Users, locations, People, Processes and map records have pagination, sortable columns, page checkboxes, filtered CSV and selected-row CSV. Selection supports export; it does not mass-delete accounts or locations. Pagination limits DOM rows; current list APIs still load all records in batches.
- Users supports role and email-confirmation filters and confirmed role changes.
- Campus map includes a reference-map pin picker and editors for floor plans, room positions (marker/rectangle/polygon), building polygons, walking nodes/paths, entrances and room prefixes. Numeric inputs and keyboard map controls remain available. Existing student map rendering is unchanged: custom building polygon geometry is stored for map authoring and does not replace the bundled student campus artwork in this upgrade.
- Drafts remain hidden by existing verified-only database policies. Publishing map dependencies requires verified linked records. Map record updates compare their original snapshot to avoid overwriting another admin's changes.
- Photo uploads are limited to 4 MiB to fit the standard Vercel function request limit. Existing public photo URLs remain valid.
- Overview review names and Review buttons open the editor. Directory search and the header search synchronize with `?q=`; clearing either on Directory clears the URL query.

## Verification before release

Run `npm run build` and `npm test -- --pool=threads --maxWorkers=1`. On Vercel Preview, confirm login, refresh, logout, role revocation, a draft map save, CSV download, and a photo upload. Verify no admin tokens appear in localStorage or JSON responses and that the cookie is HttpOnly/Secure. Do not use production accounts/records for destructive smoke tests.

Vercel payload documentation: https://vercel.com/docs/errors/function_payload_too_large
