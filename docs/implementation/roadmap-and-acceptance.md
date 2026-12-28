# FieldReach Connect — Implementation Roadmap and Definition of Done

**Baseline date:** 2026-12-28  
**This is a delivery plan, not confirmation that any phase is production complete.**

## 1. Delivery sequence

### Phase 0 — Security and engineering baseline (P0)
**Work**
- Confirm live schema, migration history, RLS policies, grants, triggers/functions, Storage buckets, Auth configuration and active staff roles.
- Remove public admin bootstrap path; define staff invitation and role provisioning.
- Restrict hospital/contact delete/update, finance write/delete, visit verification, task updates and asset custody.
- Add pgTAP RLS coverage plus app-client cross-user tests.
- Inspect Git history and hosting/Lovable settings for privileged secrets; keep only publishable Supabase key in client env.
- Add CI lint/build checks and reproducible environment template.
- Replace destructive finance deletion with audited void/reversal workflow.
- Verify backup retention and conduct a restore rehearsal.

**Acceptance**
- Anonymous access is denied to all internal data.
- Worker A cannot read/change/delete Worker B's private records.
- A worker cannot self-promote, self-verify collections/expenses, or delete financial history.
- Accountant can verify only allowed financial evidence and cannot manage roles.
- All tests run against the same RLS and roles used by the application.
- Production migration is staged and reviewed; no schema is changed directly in Dashboard without a migration file.

### Phase 1 — Canonical CRM and field data contract
**Work**
- Profile existing hospital/contact data; report duplicates and missing identifiers.
- Formalize a branch-level hospital data dictionary.
- Add approved active/deactivated lifecycle and controlled merge workflow.
- Add staff-to-hospital assignments if managers need access scoping.
- Resolve `date` vs `visit_date` semantics after profiling.
- Define structured visit outcomes and next-action rules.
- Create data dictionary, ERD and import templates.

**Acceptance**
- Branch duplicate report approved by owner.
- Historical visit/task/follow-up references remain valid.
- Field worker sees their permitted branches without breaking existing visit capture.
- No data is deleted as a side effect of cleanup.

### Phase 2 — Core field CRM and pipeline
**Work**
- Branch/contact timeline and quick search.
- Structured visit event with multiple products discussed.
- Enquiries and enquiry line items with stage history.
- Tasks, weekly plans and follow-ups tied to branch/contact/enquiry.
- Mobile-first and retry-safe entry.
- Optional foreground GPS with disclosed purpose; no continuous tracking.

**Acceptance**
- A field rep completes a normal hospital interaction with minimal typing.
- Visit, product interest, enquiry and follow-up form one traceable relationship chain.
- Duplicate/replay submissions are handled safely.
- GPS denial does not block a visit.

### Phase 3 — Collection, expense and asset controls
**Work**
- Collection capture with balance/overpayment validation inside a transaction.
- Private payment evidence and accountant verification history.
- Expense claim with multiple lines and receipt files.
- Approval/rejection/reimbursement events.
- Demo kit checkout, transfer, return, loss/damage events.
- Financial exports with stable Tally references.

**Acceptance**
- Concurrent reports cannot exceed permitted invoice balance under the chosen policy.
- Worker cannot approve/verify own submissions.
- No hard-delete path loses a financial/asset event.
- Exports match approved data and reconciliation totals.

### Phase 4 — Tally reconciliation
**Work**
- Obtain redacted sample Tally exports from real business.
- Versioned mapping profiles and staging tables.
- Duplicate voucher detection and ambiguous party matching.
- Row validation and preview.
- Human confirmation and idempotent apply.
- Reconciliation report, unmatched queue and export.

**Acceptance**
- Re-import of the same file creates no duplicates.
- Sample-period invoice and receipt counts/totals reconcile to Tally.
- Ambiguous records are held for human review.
- No Tally credentials or autonomous posting capability exists in the app.

### Phase 5 — Management BI
**Work**
- Branch coverage, visit cadence and outcome quality.
- Follow-up backlog and completion cohorts.
- Enquiry pipeline and conversion cohorts.
- Collections/receivables from validated allocation data.
- Expenses by category and staff.
- Data-quality and import freshness dashboard.

**Acceptance**
- Each KPI has definition, source, filters, period and freshness.
- Dashboard totals reconcile to underlying filtered rows.
- Financial KPI labels distinguish reported, verified and Tally-matched.

### Phase 6 — AI and approved integrations
**Work**
- Read-only AI assistant with role-filtered retrieval.
- Voice note drafts, hospital summaries, follow-up drafts and data-quality alerts.
- WhatsApp/email integration only with human approval and compliant opt-out flow.
- IndiaMART/GeM intake with provenance and draft-first workflow.
- Model monitoring, evaluation dataset and incident process.

**Acceptance**
- AI cannot call privileged finance or staff-management methods.
- AI answers link back to source records and as-of timestamps.
- Prompt injection in notes/imported data does not change tools or permissions.
- Every outgoing message is previewed and explicitly approved by a human.

### Phase 7 — Pilot and production
**Work**
- Pilot with a small number of real field users and accountant.
- User onboarding, help text and support process.
- Backup, restore, monitoring and incident runbook.
- Performance checks on real-sized data.
- Owner acceptance and deployment checklist.

**Acceptance**
- Pilot feedback and unresolved risks recorded.
- Restore rehearsal succeeds.
- RLS, business workflow and reconciliation tests pass.
- Owner approves production release; publishing app-store/browser access is a separate release step.

## 2. Priority backlog

| Priority | Deliverable | Dependencies |
|---|---|---|
| P0 | Replace email-based admin bootstrap | Auth config and controlled owner account |
| P0 | RLS/grant hardening for all current tables | Live schema diff |
| P0 | Append-only/guarded finance and expense verification | Workflow decision; existing UI update |
| P0 | Task/follow-up/demo-kit transition restrictions | Existing UI state mapping |
| P0 | pgTAP role matrix | Local Supabase stack |
| P0 | Git/hosting secret audit | Repository history and provider settings |
| P1 | Branch lifecycle and dedupe workflow | Hospital data profiling |
| P1 | Staff/hospital assignment model | Owner confirms territory workflow |
| P1 | Canonical visit date and data contract | Existing rows profiled |
| P2 | Products/brands/enquiries/line items | Product catalogue supplied by business |
| P2 | Structured expense claim | Expense policy and sample receipts |
| P2 | Tally staging/import reconciliation | Redacted real Tally exports |
| P3 | Verified analytics and role-scoped read models | Source data quality |
| P4 | AI assistant and notifications | RLS and read-only integration established |

## 3. Test strategy

### Database
- pgTAP policy tests for anon, worker A, worker B, accountant and admin.
- Assert allow and deny for SELECT/INSERT/UPDATE/DELETE.
- Test parent/child foreign-key mismatches and ownership transfer attacks.
- Test constraints (positive money, valid statuses, uniqueness, FK integrity).
- Test transactional collection concurrency and idempotency.
- Test triggers and audit events.

### Application
- Auth/signup/invitation and signout.
- Role-based route visibility plus direct API denied paths.
- Visit + follow-up linked workflow and partial failure recovery.
- Assigned task completion only for current worker.
- Finance verification with authorised accountant/admin.
- Hospital/contact duplicate warnings and deactivation.
- CSV exports containing formula-like names/notes.
- Mobile viewport and denied GPS.
- No service-role secret in browser bundle.

### Integration
- Tally import valid/invalid/duplicate file.
- Re-run identical batch.
- Different file with same voucher ID.
- Mismatched party and invoice.
- Sum/count reconciliation across sample accounting period.
- Provider webhook signature and replay tests before any messaging automation.

## 4. Definition of Done for every feature

- Business behavior and edge cases documented.
- Data dictionary and constraints updated.
- RLS and grants updated in the same reviewed migration.
- Positive and negative role tests pass.
- UI handles loading, empty, error and retry states.
- Important writes are idempotent or transactionally safe.
- Audit event emitted where state is financial/privileged.
- Mobile behavior checked.
- No secret, excessive PII or unverified external data logged.
- Lint/build and automated tests pass.
- Rollback/recovery path documented.
- No production data change without backup and migration verification.

## 5. Release and repository workflow

- Work on the feature branch; keep every pushed commit in a buildable state because Lovable syncs repository changes.
- Never force-push or rewrite published history.
- Keep migrations and tests in the same PR.
- CI should run dependency install, lint, production build, SQL formatting/migration checks and pgTAP when local Supabase is configured.
- Preview database must be isolated from production. Confirm branch configuration before applying migrations.
- Merge to `main` only after preview verification; then apply production migrations in a controlled release.
- This current work has not run local lint/build/pgTAP because the GitHub connector cannot execute repository commands or access the deployed Supabase database.
