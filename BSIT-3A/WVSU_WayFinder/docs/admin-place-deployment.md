# Stage C.1 guarded administrator place management

The [canonical SQL](../supabase/migrations/0013_wayfinder_place_admin.sql) adds the place read view and save RPC. The Admin dashboard uses those endpoints for places. During this additive stage, existing base-table grants, RLS policies, triggers, and faculty interfaces remain in service. Operator approval is required for production deployment.

## API and verification rules

- `public.wayfinder_admin_places` is a security-barrier view with owner-rights access to `places`. It explicitly checks caller identity and active membership. Authenticated callers can select through the view. Ordinary users and inactive admins get no rows, and anonymous callers lack a grant. The dashboard requests explicit columns and pages by name and ID. It continues to use the same rows for filters, counts, CSV export, and Faculty place pickers.
- `public.save_wayfinder_place(p_id text, p_values jsonb, p_expected_updated_at timestamptz)` is a security-definer RPC with an empty search path and fully qualified application objects. It requires an authenticated active member, including a recheck after waiting for the write lock. A null expected timestamp requests creation with the supplied stable ID. An edit requires the exact timestamp returned by the view. The dashboard preserves its full precision and keeps the proposed create ID when retrying from the same editor. A missing or stale edit returns HTTP 409 through PostgREST. A confirmed save returns the place ID. [PostgREST error mapping](https://docs.postgrest.org/en/stable/references/errors.html)
- The JSON object accepts only form fields. Omitted keys retain their stored values and explicit nulls clear nullable fields. Aliases, printed room labels, room types, and review notes are outside the write allowlist. Blank names, unsupported values or relationship targets, malformed numeric data, and unknown or server-managed keys are rejected. The existing room-code constraint remains in use. New or changed codes are normalized, while an omitted legacy code remains stored as-is.
- Rooms and offices need a building for new or changed links. Publishing or reverifying an indoor record requires its building to be verified. A draft can reference an unverified building. An unchanged verified row with complete provenance can be saved as a no-op even if its legacy parent is unverified. It can also be moved to review or archived so existing inconsistencies can be resolved.
- Archiving a verified building or moving it to any other nonverified status is rejected while it has any verified room, office, floor plan, entrance, map feature, or room-code prefix directly linked to it. Resolve those links or statuses first in the appropriate workflow. The RPC never changes dependent records. Blueprint placements inherit the building link through their plan. Existing links from colleges and units to a home building are optional metadata, so those links and publication statuses are preserved. Draft dependents can keep their links.
- Optional college/unit parents can reference a building, college, or unit. New or changed building/landmark hierarchy links are rejected. Parent changes check for self-reference and cycles. Creation, coordinate changes, and verification require paired coordinates in range when coordinates are supplied.

Kind changes preserve these existing relationship contracts across all statuses. A legacy link whose current target kind already falls outside its contract is not a reason to block a repair.

| Inbound reference | Supported place kinds |
| --- | --- |
| Room or office parent | Building |
| College or unit parent | Building, college, unit |
| Faculty affiliation | College, unit |
| Faculty office, blueprint placement, process-step office | Room, office |
| Floor plan owner or room-code prefix | Building |
| Entrance or map feature | Building, landmark, including campus gates |

| Transition | Verification result |
| --- | --- |
| Create or save as Needs review, Sample, or Archived | Source is retained unless explicitly cleared. Verification actor and time are null. The dashboard keeps its existing behavior of editing Sample places as Needs review. |
| Create as Published or publish from another status | Requires a nonblank source. The server stamps the current Auth UUID and server time. |
| Edit a Published place and keep it Published | Changing any editable fact, including its source, requires explicitly submitting Published with a nonblank source. The server stamps a new actor and time. Repairing an incomplete verification also requires explicit publication. |
| Save an unchanged Published place with complete provenance | The existing verification and update timestamps are preserved. An unchanged record with incomplete provenance must be repaired or moved out of Published. |

The existing update trigger sets `updated_at` on actual writes. The RPC serializes place writes at Read Committed isolation. For a kind change or building withdrawal, it also takes shared locks on the tables needed for that check until commit. Reads can continue. Use one save per transaction and retry if a concurrent import causes a lock timeout or deadlock. The definer role must see all dependent rows, and its RPC fails closed if a later RLS change would filter those reads. Existing direct writers can still introduce inconsistent links after a guarded save. Coordinate imports and direct writes during the rollout. These checks apply to the RPC and create no new cross-table triggers or constraints. [PostgreSQL lock behavior](https://www.postgresql.org/docs/17/sql-lock.html)

## Future deployment order

1. **Verify the intended project and record the baseline.** In the production SQL Editor as `postgres`, run [read-only prerequisites](../supabase/production/verify_place_admin_prerequisites.sql). Require every automatic check to pass. Review the returned kind/status expressions, timestamp trigger body, `auth.uid()` and membership helper definitions, additional triggers, and creator default grants. Confirm the Data API exposes `public`, runs requests at Read Committed, and permits pages of 500 rows. The SQL Editor session alone cannot establish those service settings. Run [interface and catalog verification](../supabase/production/verify_place_admin_deployment.sql) and save the `baseline` rows securely. Both interface rows should say `ABSENT`.
2. **Approve the recovery point and release inputs.** Confirm a recoverable backup, the prior dashboard artifact, and the reviewed Live build. Schedule the window and coordinate imports and direct place writes. Production already has `0012_student_timetable.sql`. Use the confirmed [timetable catalog report](../supabase/production/verify_student_timetable.sql) as its baseline. Review the recorded timetable grant issue and keep this release scoped to `0013`.
3. **Install the database interface first.** After approval, submit the complete contents of [migration 0013](../supabase/migrations/0013_wayfinder_place_admin.sql) in one SQL Editor run as `postgres`. This is the only production patch for this release. It runs its own preflight inside the transaction and requests a PostgREST schema reload on commit. If any statement fails, roll back any open transaction, inspect the interface state, and reconcile the cause before another attempt. [PostgREST schema cache](https://docs.postgrest.org/en/stable/references/schema_cache.html)
4. **Verify SQL and the Data API before releasing the browser.** Rerun the catalog script as the same SQL operator. Require `PASS` for both new interfaces and compare all baseline rows with the saved output. Use the manual checks below to verify Data API visibility and role behavior. Keep any test mutations on the disposable project.
5. **Release the reviewed Live dashboard and observe its first approved save.** Complete the dashboard checks below. If a database or API check fails, keep the prior dashboard in service. If the new dashboard is already live, restore the prior artifact before targeted SQL rollback.

Fresh installations apply `0011_wayfinder_faculty_admin.sql`, `0012_student_timetable.sql`, and `0013_wayfinder_place_admin.sql` in that order. Existing production uses the single-file procedure above. Treat the live catalog as evidence of the timetable installation and leave any migration ledger untouched.

### Expected timetable catalog

- The private `schedule-images` bucket allows 20 MiB and the MIME types JPEG, PNG, WebP, and PDF. Its Storage object policy limits access to the authenticated caller's UUID as the first folder component. Inspect all policies on `storage.objects` for broader rules that also match this bucket.
- Both timetable tables have RLS enabled. `schedule_uploads` checks `user_id = auth.uid()` for existing and new rows. `class_sessions` applies the same owner check and requires any supplied `upload_id` to identify an upload owned by the caller. Compare defaults and validated constraints with `0003_schedule.sql`, including owner references to `auth.users`, the upload link, and the optional room link to `places`.
- Authenticated callers have the required table CRUD grants and can execute both timetable RPCs. Anonymous callers lack timetable table and column access and RPC execution. Check browser role ownership, RLS bypass, effective privileges, and any additional policies or inherited grants.
- Both RPCs are invoker functions with an empty search path. Compare the returned definitions and parameter names with `0012_student_timetable.sql`. The SQL reports only schema, access rules, and bucket configuration. Hosted Auth and Storage service behavior require a separate check with approved test accounts.

**Stage C.3 follow-up.** Production confirmed effective `TRUNCATE` privileges for `authenticated` on both `public.class_sessions` and `public.schedule_uploads`. PostgreSQL applies `TRUNCATE` to whole tables outside RLS. Record the privilege source and remove the unnecessary grants in the separately reviewed C.3 change. Stage C.1 preserves these grants. [PostgreSQL row security](https://www.postgresql.org/docs/17/ddl-rowsecurity.html)

### Manual admin smoke test

1. Before the dashboard switch, read `/rest/v1/wayfinder_admin_places?select=id&limit=1` with the project publishable key in approved separate sessions. Expect permission denial without a user session, an empty result for an ordinary or inactive authenticated account, and an accessible result for an active admin. If an inactive test account already exists, include it without changing membership for the check. Confirm the public place and faculty directory reads and authenticated faculty admin reads still work.
2. Check `POST /rest/v1/rpc/save_wayfinder_place` with the deliberately invalid JSON payload `{"p_id":null,"p_values":{},"p_expected_updated_at":null}`. Expect HTTP 401 for anonymous, 403 for ordinary or inactive authenticated users, and 400 with the invalid-ID message for an active administrator. The payload contains no savable record. Investigate any missing function or schema-cache error before switching the browser.
3. After switching the dashboard, sign in at `/admin` as the approved active admin. In **Directory**, check known records under Published, Needs review, and Archived where present, then check search and Type filtering. In the browser network panel, confirm the place requests page by name and ID if the first response fills 500 rows. In **Settings**, check **Export CSV** locally. In **Faculty**, open a record and verify the college and office pickers. With a separate ordinary session, verify the dashboard denies administrator access.
4. Observe the first pre-approved, legitimate place edit. In the browser network panel confirm it calls `save_wayfinder_place`, returns the expected stable ID, and reloads the record with an advanced `updated_at`. If the approved change publishes a record, verify the recorded source, verification timestamp, and attribution to the active operator. Keep destructive, stale-edit race, and synthetic write checks in rehearsal. If no production edit is approved for the window, record write verification as pending.

For an approved edit, the SQL operator can replace the placeholder with the single place ID and compare the result before and after saving.

```sql
begin transaction read only;
select id, status, updated_at, source, verified_by, verified_at
from public.places
where id = '<approved place ID>';
rollback;
```

### Logical backup recovery check

The data-only dump warning is consistent with the self-referencing `places.parent_id` foreign key. A schema-first restore can reject a child inserted in a separate statement before its parent. The warning describes restore order. Treat file presence and sizes as evidence of backup creation only.

1. Confirm the dump tool, options, scope, source snapshot, required extensions, and expected role/owner mapping with the backup custodian. Use an isolated recovery target, explicit connection details, and an approved protected recovery point. Provision managed Auth and Storage dependencies in the target as appropriate. Check recovery coverage for external Storage objects separately when a full project restore is in scope.
2. Prefer a full trusted archive or managed recovery point. Restore a custom PostgreSQL archive into an empty recovery database with `pg_restore --exit-on-error --single-transaction --dbname=<isolated-target> <trusted-archive>`. The archive places table data before post-data foreign keys and triggers. For the existing split plain SQL backup, use reviewed pre-data and post-data schema components matching the dump snapshot. Apply any approved role mappings first. For transaction-compatible files, run `psql -X -v ON_ERROR_STOP=1 --single-transaction --dbname=<isolated-target> -f <pre-data.sql> -f <data.sql> -f <post-data.sql>`. If the supplied schema file combines the two sections, have the custodian prepare or supply the matching split or a full archive before attempting recovery. [PostgreSQL pg_restore](https://www.postgresql.org/docs/17/app-pgrestore.html#APP-PGRESTORE-OPTIONS) · [PostgreSQL psql](https://www.postgresql.org/docs/17/app-psql.html)
3. Require a clean exit and restore log, validated constraints, enabled triggers, and zero orphaned place parents. Compare expected non-sensitive counts and references and verify that the restored catalog matches the saved grants, RLS policies, and faculty/timetable interfaces. This check should use synthetic data for local rehearsal. The backup custodian can confirm the actual recovery point under the approved data-handling procedure.

## Targeted rollback

1. Restore the prior compatible React dashboard or take the admin dashboard offline. Confirm traffic from the new client is drained before dropping its endpoints. A client still using Stage C.1 receives the interface-unavailable message.
2. If SQL removal is needed, apply [place_admin_rollback.sql](../supabase/production/place_admin_rollback.sql) as the reviewed owner-level role. It transactionally drops only the new RPC signature and view without cascading and requests a cache reload. If a dependency or lock blocks the rollback, keep the prior dashboard in service and resolve the blocker before retrying.
3. Rerun interface and catalog verification. Expect both Stage C.1 endpoints to report `ABSENT` and the existing baseline to match. Check the prior dashboard and faculty reads. Successful place saves stay in the database. If a later release already removed direct place grants, use that release’s compatibility/recovery plan before restoring the old browser. For a fresh project tracking applied migrations, record a new forward migration if removing these objects from its managed history.
