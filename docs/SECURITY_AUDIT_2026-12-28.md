# FieldReach Connect — Repository Security Audit

**Audit date:** 2026-12-28  
**Scope:** Public GitHub repository source, migration files, package manifest, routes and key components.  
**Not in scope:** Live Supabase catalog/data, deployed environment settings, full Git-history secret scan, authenticated penetration test, database migration execution, restore test.  
**Conclusion:** Material authorization weaknesses are present in repository migrations and need urgent remediation. This is not a live-environment certification.

## 1. Evidence reviewed

- `supabase/migrations/20260706181451_ad322a1c-5d1c-4e36-a76d-f711fdc59e0d.sql`
- `supabase/migrations/20260712045920_a1327fda-89d4-4eab-83f9-ddb3c6b59edb.sql`
- `supabase/migrations/20260716102748_b9a1c315-9e22-4cba-8fe3-29be93691333.sql`
- `supabase/migrations/20260716191224_17b64517-b74a-40c2-85c9-08ea4937762c.sql`
- `supabase/migrations/20260718112940_c66d4843-1828-4ca6-92b6-c5bc7cb3c2f2.sql`
- `supabase/migrations/20261002105946_77354242-b518-44bd-a062-8c153f30e116.sql`
- `src/routes/auth.tsx`, `src/routes/index.tsx`
- `src/components/WorkerDashboard.tsx`, `AdminDashboard.tsx`, `BillingDashboard.tsx`, `QuickPayment.tsx`, `DirectoryTab.tsx`, `StaffManagement.tsx`, `FollowUpsFeed.tsx`, `DemoKitsPanel.tsx`
- `src/integrations/supabase/auth-middleware.ts`, `client.ts`, `client.server.ts`, `auth-attacher.ts`
- `src/lib/geolocation.ts`, `src/lib/csv.ts`
- `package.json`, `bun.lock`, `.gitignore`, `AGENTS.md`

## 2. Prioritized findings

### Critical — signup-based admin bootstrap
Migration `20260712045920...` replaces the original new-user trigger with a conditional that assigns role `admin` when a new account email exactly matches `admin@lifecare.local`. The auth screen in `src/routes/auth.tsx` exposes public sign-up.

**Impact:** If that address is available for registration in the deployed Auth configuration, an unauthorised user could create a privileged account. User metadata/email must never determine role.

**Remediation:** Replace trigger with unconditional worker role; remove hard-coded exception; move privileged provisioning to a controlled owner/admin path; consider invitation-only sign-up; add a database test proving new registrations cannot become admin/accountant.

### Critical — hospital/contact delete policy broadened
The initial migration defines admin-only delete policies. Migration `20260716191224...` explicitly drops them and creates `hm_delete_auth` and `hc_delete_auth` with `USING (true)`.

**Impact:** Any authenticated user can attempt to delete any hospital/contact. FK restrictions may block some hospital deletions, but the permission model is still too broad and contact deletions may succeed.

**Remediation:** Drop broad policy names, remove worker DELETE grant/policy; replace with admin-controlled deactivate/merge. Permit worker additions only under duplicate and validation rules; admin-only edits until a request/approval workflow exists.

### Critical — invoices and collections broad writes
Migration `20260718112940...` grants all CRUD operations to authenticated users and creates invoice/collection policies that allow SELECT all, any authenticated insert, UPDATE all and DELETE all.

**Impact:** A signed-in worker may mutate or delete financial records via the Supabase API, regardless of UI hiding BillingDashboard. Deleting an invoice cascades to its collection rows.

**Remediation:** Separate the read scope required by QuickPayment from accountant/admin finance operations. Workers may submit own collection reports against an accessible invoice, but cannot update/delete/verify. Accountant/admin may verify with reason and audit history. Remove ordinary hard-delete; use reversals/corrections.

### Critical — self-verification of visit expense
The first migration permits owner-row update of `daily_visit_logs`. A later migration adds `expense_verified`, `expense_verified_by` and `expense_verified_at`. No column-specific guard was identified in the reviewed migrations.

**Impact:** An employee can potentially update their own row's verification fields, not merely their visit notes.

**Remediation:** Make worker visit rows immutable after submit or restrict permitted mutable columns; privileged verification must be a guarded server/database operation with an audit event.

### High — task, follow-up and asset rows over-editable
- `assigned_tasks` worker update policy permits updating own row; no column/state guard.
- `follow_ups` update policy permits broad update for owner.
- `demo_kits` owner update and delete policies allow wider mutation/removal than custody workflows need.

**Impact:** A worker can alter task details or ownership fields, rewrite follow-up content/assignment, or delete custody evidence while remaining the row owner.

**Remediation:** Enforce allowed state transitions and protected fields with database triggers/limited RPCs; no worker delete for demo-kit records; track transfer/return history.

### High — open self-service signup
Public sign-up exists in auth UI. The initial profile trigger defaults to worker, but workforce account creation should still be controlled and account activation monitored.

**Remediation:** Invitation/allow-list or owner approval, default to worker, disable public signup in production if not needed. Do not rely on UI-only hiding.

### Medium — finance KPI definitions incorrect
In `BillingDashboard.tsx`, outstanding is derived from invoice statuses (sum of invoice amount when status isn't Paid/Cancelled), rather than subtracting accepted collections/allocations. Total collected includes unverified rows.

**Impact:** Dashboard values can misrepresent actual receivable and verified cash.

**Remediation:** Define reported, verified and Tally-matched totals separately; derive balance from invoice amount less accepted allocations; add reconciliation freshness.

### Medium — duplicated visit date
Existing schema has `date` and later-added `visit_date`. UI writes `visit_date`; some components also select `date`.

**Impact:** Date-based reports may disagree for backdated visits and historical imports.

**Remediation:** Profile existing values and define `visit_date` as business date; use `created_at` for actual capture time; avoid destructive backfill.

### Medium — CSV formula injection
The original `src/lib/csv.ts` quoted values but did not neutralize spreadsheet formula prefixes; the AdminDashboard export also reimplemented escaping separately.

**Impact:** A crafted contact/hospital/outcome string can be interpreted as a spreadsheet formula when opened in spreadsheet software.

**Mitigation added on this branch:** exports now use one shared CSV builder which neutralizes formula-leading untrusted text (including whitespace/BOM prefixes), retains normal numeric values, and centralizes AdminDashboard export. A Bun regression script covers commas, quotes, line breaks, formula prefixes and numeric negatives. The committed Bun regression script passed in GitHub Actions. TypeScript type-check, ESLint correctness rules, and the production build also passed on the feature-branch PR. The existing repository had 1,549 Prettier-only lint errors; the feature branch disables the Prettier ESLint rule while retaining the other ESLint rules. This is a temporary baseline choice, not a completed formatting cleanup.

### Unknown — exposed environment file
A root `.env` file was committed on the public repository. The reviewed diff for the current change showed a Supabase URL and publishable key only; publishable keys are intended for browser use when RLS is enforced. That does not prove a privileged key leaked. Removal from the current feature branch does not erase prior commits.

**Remediation:** Scan all Git history and connected hosting/Lovable secrets for values matching Supabase secret/service-role formats and other credentials without printing them. Rotate only a confirmed privileged credential or a key with evidence of abuse. Keep `.env` ignored.

### Unknown — Storage security
No bucket creation or `storage.objects` policy was found in the reviewed migration files.

**Remediation:** Inspect live buckets and policies. Payment proof, receipts and other staff evidence must remain in private buckets with record-level authorisation.

## 3. Current role/access architecture concerns

- Frontend role state in `src/routes/index.tsx` is a navigation concern, not an authorization boundary.
- `field_rep` is only a UI alias mapped to stored `worker`.
- `client.server.ts` defines a service-role client; server-only use must be verified across every route/function and production bundle. A repository-wide text search from the GitHub connector did not return call-site matches, but this is not a conclusive static security scan.
- `has_role(uuid, app_role)` and other SECURITY DEFINER functions should be reviewed for fixed search_path, schema qualification, grants and exposure.
- Current GPS implementation is foreground `getCurrentPosition` during visit/task events, not continuous tracking. Coordinates may be inaccurate or spoofed.

## 4. Required live audit checklist

- [ ] Compare live schema to migration history (including manual dashboard changes).
- [ ] Enumerate `pg_policies`, table/column grants and default privileges for every public table.
- [ ] Enumerate all functions/triggers and check SECURITY DEFINER, owner, search_path and execute grants.
- [ ] Check exposed schemas and views (invoker security).
- [ ] Check storage buckets, object policies and existing file ACLs.
- [ ] Check Auth providers, public signup, redirect URLs, MFA and active users/roles.
- [ ] Inspect Lovable/hosting environment secret settings without copying secret values.
- [ ] Scan Git history and GitHub secret scanning results without emitting credentials.
- [ ] Run pgTAP for anon, two workers, accountant and admin.
- [ ] Run application-level cross-user tests with two authenticated clients.
- [ ] Check backup retention/PITR and perform restore into an isolated project.
- [ ] Reconcile finance calculations against sample Tally exports.

## 5. Audit status

**Completed on the feature branch:** repository source/migration review, risk identification, architecture/data/workflow/security/AI design docs, RLS test matrix, ADRs, environment-file hygiene, shared spreadsheet-safe CSV export, CSV regression script, CI workflow, staff activation/deactivation UI, pending-activation screen, and removal of the demo-kit hard-delete control. GitHub Actions passed CSV regression checks, TypeScript type-check, ESLint (with the Prettier rule disabled), and production build on commit `1f926fb`; later UI changes still require a fresh CI pass.

**Not completed:** live database introspection, execution of the proposed security migration, pgTAP/RLS tests, repository history secret scan, hosting settings inspection, authenticated penetration test, backup/restore test, Tally reconciliation, final regression validation of the latest UI commit, and production release. The migration is a repository proposal only; it has not been applied to any Supabase project.

No claim of production security or production deployment should be made until the remaining checklist is closed.
