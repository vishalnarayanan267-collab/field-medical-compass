# FieldReach Connect — Security and Authorization Model

**Status:** Target security architecture + repository findings. The deployed Supabase project has not yet been introspected or penetration-tested.

## 1. Security objectives

Protect hospital/contact information, staff records, collections, invoice mirrors, expense evidence, and location snapshots against unauthorized read, creation, modification, deletion, role escalation, and bulk export.

Assume:
- A browser user can modify JavaScript, local storage, request bodies and object IDs.
- A signed-in worker may deliberately call the Data API directly rather than use the UI.
- A staff account or mobile device may be compromised.
- External CSV files and third-party payloads may contain malicious content.
- A privileged secret, if exposed, bypasses ordinary RLS controls.

UI-level role checks are convenience only. The database and trusted server boundary are authoritative.

## 2. Current role model

Current database enum: `admin`, `worker`, `accountant`. Frontend code also uses `field_rep` as a display/UI alias for `worker`; it is not a stored enum value.

### Target capability matrix

| Capability | Worker / field rep | Accountant | Admin / owner |
|---|---:|---:|---:|
| Read own profile and minimum coworker directory | Yes | Yes | Yes |
| Read hospital/contact info | Assigned branch (interim: existing shared directory) | Read as required | All |
| Create visit / follow-up | Own only | No | Yes |
| Read team-wide visit history | No | Finance-related subset only | Yes |
| Create collection capture | Own, pending verification | Yes | Yes |
| Verify/unverify collection | No | Yes, with audit reason | Yes |
| Create/edit/delete invoice mirror | No | Controlled create/edit, no hard delete | Yes |
| Submit expense | Own | No | Yes |
| Verify expense claim | No | Yes, with reason and history | Yes |
| Assign task / weekly plan / hospital | No | No | Yes |
| Complete assigned task | Own task; limited transition | No | Yes |
| Manage roles/invitations | No | No | Admin; owner process for highest privilege |
| Delete hospital/contact | No | No | Deactivate/merge workflow, not routine hard delete |
| Export financial data | No | Yes | Yes |
| Read team location snapshots | No | No | Yes, for disclosed operational purpose |

The interim branch-read rule should be narrowed after a reliable hospital-assignment workflow is implemented; do not break existing mobile flows before the transition.

## 3. Confirmed repository-level risks

These findings are from committed migration and application source inspection. They are not proof of the deployed database's current state.

| ID | Severity | Evidence in repository | Risk | Required remediation |
|---|---|---|---|---|
| SEC-01 | Critical | `20260712045920_...sql`: `handle_new_user()` maps a hard-coded email address to `admin`; public sign-up exists in `src/routes/auth.tsx` | Untrusted signup can gain privileged role if that email can be registered | All self-signups must default to worker; remove email/metadata-based promotion; invitation/provisioning for staff; separate audited admin bootstrap |
| SEC-02 | Critical | `20260716191224_...sql`: `hm_delete_auth` and `hc_delete_auth` use `USING (true)`; earlier `*_delete_admin` policies are dropped | Any authenticated user can delete hospital/contact rows where FK constraints permit | Drop broad policies; delete only admin with guarded workflow; prefer soft deactivate and merge |
| SEC-03 | Critical | `20260718112940_...sql`: invoice and collection select/insert/update/delete policies are broad (`true` / any authenticated) | Any authenticated user can alter/delete finance records; invoice deletion cascades collections | Revoke unnecessary grants; role-specific RLS; disable financial hard delete; append corrections; accountant/admin verification |
| SEC-04 | Critical | `20260706181451_...sql` + later expense columns: worker may update own entire visit row | Worker can set their own expense verification metadata and mutate visit history | Make visits append-only for workers; privileged verification action only; protect verification fields in DB |
| SEC-05 | High | `20260716102748_...sql`: worker update policy on assigned_tasks permits broad row mutation | Assigned worker can change fields beyond completion (e.g. schedule/details) | Restrict worker update to explicit completion transition and completion evidence |
| SEC-06 | High | `20261002105946_...sql`: worker-owned follow_ups and demo_kits allow broad updates; demo_kits also allow owner delete | Custody and follow-up records can be reassigned or altered beyond intended workflow | Use restricted state transitions and immutable movement/audit history; remove worker hard delete |
| SEC-07 | High | `src/routes/auth.tsx`: public self-service sign-up tab | Unmanaged account creation can create unapproved workforce accounts | Disable public sign-up after onboarding or require invitation allow-list; all new users default to worker and require activation |
| SEC-08 | High | `src/components/BillingDashboard.tsx`: delete invoice and collection actions; direct updates | UI encourages irreversible financial record deletion | Replace with void/reversal/correction workflow and audit |
| SEC-09 | Medium | `src/components/BillingDashboard.tsx`: outstanding totals use invoice status and collected totals include all collections | KPIs can overstate/understate actual receivables and verified collections | Derive balances from authoritative invoice amounts and reconciled allocations |
| SEC-10 | Medium | `daily_visit_logs` stores both `date` and `visit_date` | Different views may count different dates; backdated visits become ambiguous | Define visit_date as business date and created_at as capture timestamp; profile/backfill safely |
| SEC-11 | Medium | `src/lib/csv.ts` and custom admin CSV export | CSV quoting alone does not prevent spreadsheet formula injection | Neutralize formula-leading untrusted text, centralize exports and test malicious cells |
| SEC-12 | Medium | No database tests or test script/framework observed in package manifest/migration tree | Authorization assumptions may regress without detection | Add pgTAP tests and application-level RLS tests; enforce in CI |
| SEC-13 | Unknown / verify | Root `.env` was committed; reviewed removal diff showed only Supabase URL and publishable key | Repository history remains public; deployment secret store/history not inspected | Search full Git history and deployment settings for privileged keys without printing values; rotate only genuinely exposed secrets |
| SEC-14 | Unknown / verify | Migrations do not define Storage buckets/policies | Receipt/proof privacy cannot be established from repository evidence | Inspect live Storage buckets and `storage.objects` policies; receipts must use private buckets |

## 4. Authorization implementation rules

### 4.1 Grants + policies

For every table in an exposed schema:
1. Enable RLS.
2. Revoke broad/default grants from `anon` and `authenticated`.
3. Grant only required SQL operations.
4. Write separate SELECT, INSERT, UPDATE and DELETE policies, each naming the intended role.
5. Test both allowed and denied operations.
6. Index columns used in RLS predicates and foreign-key joins.

RLS filters rows; grants determine which operations can be attempted. A correct policy does not remove an excessive table grant. See [Supabase Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security).

### 4.2 Role helper functions

- Keep internal authorization helpers in a non-exposed schema such as `private`.
- Use `SECURITY DEFINER` only when necessary; pin `search_path = ''` and schema-qualify every reference.
- Revoke execute from `PUBLIC` and `anon`; grant only the exact required role.
- Avoid a helper that accepts an arbitrary user ID when a current-user-only helper can use `auth.uid()`.
- Never trust user metadata, request body role, email string, localStorage, or frontend state as an authorization signal.
- Admin provisioning is an explicit controlled operation; it must not be self-service.

### 4.3 Object-level authorization

For every record ID provided by a client:
- Verify the caller may access that exact object.
- Verify parent/child consistency: contact belongs to selected hospital; visit, task and follow-up belong to allowed branch; collection invoice is accessible; uploaded attachment belongs to the authorised claim.
- Never trust a hidden select box to prevent changing a foreign key.
- Test cross-user read/update/delete attempts (worker A against worker B's task, collection, expense and location).

This directly addresses OWASP API Broken Object Level Authorization: [OWASP API1:2023](https://owasp.org/API-Security/editions/2023/en/0xa1-broken-object-level-authorization/).

### 4.4 Append-only financial and audit history

- No worker deletes a collection, invoice mirror, or expense submission.
- No ordinary client deletes invoices or collections.
- Verification is a state transition with actor, time, reason and prior state.
- Corrections use void/reversal/adjustment events; keep the original event.
- Use DB constraints for amount > 0, valid method/state, currency precision, and foreign keys.
- Avoid racing overpayment checks in client code. Use one transaction that locks the invoice/balance row before confirming a receipt amount.

### 4.5 Storage controls

- Store receipts, payment proofs and visit attachments in private buckets.
- Check `storage.objects` RLS on upload, read, update and delete.
- Validate bucket, path ownership, linked record permissions, MIME type and maximum size.
- Serve files via authenticated download or short-lived signed URLs; never place financial proofs in a public bucket.
- Do not log signed URLs or include them in AI prompts.
- Confirm whether existing buckets exist; none were declared in the reviewed migration files.

See [Supabase Storage Access Control](https://supabase.com/docs/guides/storage/security/access-control).

## 5. Authentication and account lifecycle

1. New account begins as worker and inactive/pending approval if the workforce needs admin approval.
2. Owner/admin invites/provisions new user; avoid open public signup in production.
3. Profile role is assigned server-side, never through self-supplied metadata.
4. Disable staff accounts immediately on exit; revoke sessions and reassign tasks, follow-ups and assets.
5. Never delete staff profile rows that are required for historical records; deactivate instead.
6. Use strong password and MFA policy for admin/accountant where supported.
7. Alert on role changes, repeated failed sign-ins, unusual exports and privileged writes.

## 6. Location privacy and integrity

- Current implementation is foreground `getCurrentPosition` snapshots at visit submission and task completion; it is not continuous tracking.
- Display a clear reason before capture and keep visit/task completion functional when GPS is denied.
- Store accuracy, event source, capture time and related record.
- Limit visibility to the individual and authorised manager; establish a documented retention window with the owner.
- Treat browser coordinates as user/device-reported observations. They can be inaccurate or spoofed and are not proof of attendance.
- Do not implement background tracking without a new explicit business, privacy and legal review.

## 7. Threat model and controls

| Threat | Control |
|---|---|
| Worker edits another worker's record by changing UUID | Row-level policy + parent/object checks + cross-user tests |
| Worker self-verifies collection/expense | Database-level privilege split + immutable verification history |
| Worker deletes master/financial records | No worker DELETE grant; soft-deactivate / reversal |
| Self-service admin escalation | Signup default worker; no email-based role bootstrap; private role function |
| Service-role secret in browser/Git | Secret scanning, server-only env, review bundles, rotate actual leaked secret |
| Malicious spreadsheet values | CSV formula neutralization; import as staged/untrusted input |
| Public receipt URL | Private bucket + RLS + short-lived signed access |
| Replay/duplicate import | Unique source IDs/fingerprints, idempotency key and import-batch checks |
| GPS spoofing | Accuracy/time/source metadata; independent evidence; do not represent as proof |
| Compromised admin | MFA, alerts, least privilege, backups, audit history, break-glass process |
| AI reveals unrelated records | Query layer applies the same scope; retrieval is logged; no unrestricted service-role agent |

## 8. Mandatory RLS test personas

Seed isolated identities for:
- Anonymous caller.
- Worker A.
- Worker B.
- Accountant.
- Admin.

Prove both allow and deny cases for every table and operation. At minimum:
- Worker A can insert and read their own visit; Worker B cannot read/update/delete it.
- Worker cannot change expense verification columns or delete any visit.
- Worker can read only permitted invoice information and insert a collection for self against an allowed invoice.
- Worker cannot verify, edit or delete collections or invoices.
- Accountant can verify collections/expenses but cannot assign staff or alter roles.
- Admin can assign work and manage reference data; financial history still uses audited correction rather than hard deletion.
- Anonymous cannot read or write private data.
- Role escalation by modifying profile, signup metadata, or direct REST payload is denied.

Follow [Supabase pgTAP RLS testing](https://supabase.com/docs/guides/database/postgres/testing-row-level-security); test against actual local/preview clients as well as SQL policy metadata.

## 9. What is not yet verified

- Live RLS policies, database grants, triggers, functions and extensions.
- Whether deployed schema has manual changes absent from migrations.
- Existing Auth users and whether any current admin needs a controlled migration.
- Storage buckets, object policies and existing uploaded files.
- Secret-scanning / Git history / Lovable / hosting environment configuration.
- Backup retention, PITR settings, recovery time and tested restore.
- Actual database behavior via Supabase CLI or authenticated user clients.

Do not describe the system as production-secure until these items are checked and the RLS test suite passes.
