# FieldReach Connect 2.0 — Execution Blueprint

**Status:** Planning baseline; no production schema or application behavior changed by this document.  
**Date:** 2026-12-28  
**Repository:** Existing FieldReach Connect application  
**Working principle:** Extend the existing product; do not rebuild or discard working workflows.

## 1. Product outcome

FieldReach Connect is the operational system for Life Care Medical Agency's field sales and hospital relationship workflows. It should let a field employee complete a visit quickly while creating reliable records for management, finance reconciliation, and later analytics.

The system must support:
- Hospital and branch directory with contacts and relationship history.
- Field staff tasks, visit plans, visit capture, and follow-ups.
- Product enquiries, demos, order requirements, and sample/demo-kit custody.
- Collection capture and expense claims with evidence and approval.
- Management reporting on coverage, follow-up discipline, collections, expenses, and business development.
- Controlled imports/exports for Tally and future integrations.

**Source-of-truth boundary:** Tally Gold remains the accounting source of truth until a separately tested integration is approved. FieldReach may capture and reconcile operational information; it must not silently post accounting transactions.

## 2. Existing application — preserve and improve

The current repository already contains a React 19 + TypeScript application using TanStack Start, Vite, Tailwind/Radix UI, Supabase Auth/Postgres, and Recharts. Existing database types and UI indicate these workflows/tables are already present:

- Hospital/contact: `h_master`, `h_contacts`
- Staff/access: `staff_profiles`
- Visits/location: `daily_visit_logs`, `staff_locations`
- Tasks/planning: `assigned_tasks`, `weekly_plans`
- Follow-up: `follow_ups`
- Finance: `invoices`, `collections`
- Field assets: `demo_kits`
- Leave: `staff_leaves`

Existing UI areas include worker, admin, and billing dashboards, staff management, follow-up feed, weekly plans, hospital directory, quick payment, and admin location views. These must be regression-tested before replacement or redesign.

## 3. Roles and permissions

Treat the following as a target permission model, then reconcile it with the actual Auth users and database roles before implementation:

| Capability | Field worker | Accountant | Admin/owner |
|---|---:|---:|---:|
| View assigned hospitals/tasks | Yes | As needed | Yes |
| Create own visit/follow-up | Yes | No | Yes |
| Create collection record | Yes, pending verification | Reconcile | Yes |
| Verify collections/expenses | No | Yes | Yes |
| Manage hospital/contact directory | Limited request workflow | No | Yes |
| Assign staff/tasks/territories | No | No | Yes |
| View team-wide reports | No | Finance reports only | Yes |
| Export accounting/reconciliation data | No | Yes | Yes |
| Change roles/permissions | No | No | Owner/admin only |

Enforce permissions in PostgreSQL RLS and server-side logic, not only by hiding UI controls. Workers must not be able to alter verification fields, assign themselves privileged roles, edit another worker's records, or delete financial history.

## 4. Core workflows

### 4.1 Start-of-day and task execution
1. Employee signs in.
2. Sees today's assigned hospitals, due follow-ups, and outstanding tasks.
3. Opens a hospital and sees its branch details, contacts, previous visits, open enquiries, and due follow-ups.
4. Records a visit against the correct branch and contact.
5. Captures purpose, outcome, product interest, next action/date, and optional expense evidence.
6. Visit is saved with a timestamp and an explicit foreground GPS snapshot only when permission is granted.
7. The visit updates the hospital timeline and creates linked follow-up/enquiry records where applicable.

Do not implement covert or continuous employee tracking. Explain GPS capture and collect it only for a clear business purpose with appropriate access controls.

### 4.2 Hospital CRM
- Treat each physical hospital branch as a distinct location record.
- Store normalized names and location fields; use duplicate warnings and an admin merge workflow.
- Do not rely only on a case-sensitive text uniqueness constraint to prevent duplicates.
- Contacts belong to a branch and may have designation, phone, email, preferred contact method, and active/inactive status.
- Preserve historical visit references when a branch/contact is deactivated or merged.

### 4.3 Enquiry and order pipeline
Track stages separately from visit notes:
`new_enquiry → qualified → quotation_requested → order_confirmed → fulfilled → invoiced → closed/lost`.

An enquiry may contain multiple products. Record brand, product, quantity/unit, urgency, expected value if known, competitor/context notes, owner, next action, and stage history. Do not mark an enquiry as a confirmed order without an explicit confirmation event.

### 4.4 Collections and expenses
- Collection entry records amount, date, method, reference/proof, employee, hospital, and invoice allocation where known.
- A collection remains unverified until an authorized accountant/admin checks it.
- Support partial payments and one collection allocated across multiple invoices only after the accounting data model is confirmed.
- Expense claims support multiple line items per trip/visit, category, amount, notes, receipt image, submitter, and approval state.
- Keep submitted, approved, rejected, and reimbursed states distinct.
- Preserve an audit trail for edits and verification.

### 4.5 Tally reconciliation
Phase 1 is controlled CSV/XLSX import/export, not direct write access:
1. Inspect real Tally exports supplied by the business.
2. Build explicit column mapping and preview.
3. Validate dates, amounts, parties, invoice numbers, and duplicates.
4. Import into a staging area with batch/row status.
5. Require human review before applying mapped records.
6. Export reconciliation results and exceptions.
7. Never expose Tally credentials or permit an AI agent to post transactions.

## 5. Proposed data model additions — proposal only

Do not create these tables until the current schema, live data, constraints, and migration history have been reviewed and the migration plan is approved.

Potential additions:
- `brands`, `products`, `product_categories`
- `hospital_assignments`, `territories`, `staff_territories`
- `enquiries`, `enquiry_items`, `enquiry_stage_history`
- `expense_claims`, `expense_items`, `expense_attachments`, `approval_history`
- `import_batches`, `import_rows`
- `audit_logs`, `visit_attachments`, `payment_proofs`

Data-model rules:
- Use UUID primary keys, foreign keys, timestamps, and appropriate indexes.
- Avoid storing multiple products, expense lines, or invoice allocations in a single text/JSON field when they need reporting.
- Prefer soft deactivation for hospitals, contacts, products, and staff references that appear in historical records.
- Add tenant/business scoping if the app may ever serve more than one agency.
- Define retention and access rules for location and financial evidence.

## 6. Security work — priority zero

Prior repository review identified broad historical policy patterns on financial tables and master data that require a live, complete audit. Do not assume the current deployed database exactly matches repository migrations.

Before adding features:
1. Inventory every table, view, RPC, storage bucket, trigger, and RLS policy in the deployed Supabase project.
2. Test access as anonymous, worker A, worker B, accountant, and admin.
3. Verify that a worker cannot read another worker's private records unless explicitly required.
4. Verify workers cannot update/delete invoices, collections, expense verification, or approval fields.
5. Verify users cannot self-promote or create privileged staff profiles.
6. Verify storage receipts/proofs are private and authorized per record.
7. Add audit events for privileged changes and finance verification.
8. Check Git history and repository configuration for accidentally committed environment files or credentials. Never print secret values in logs or reports; rotate any exposed credential.

Do not run destructive data cleanup or production migrations as part of an audit.

## 7. Analytics and AI

Initial dashboards:
- Hospital coverage and visit cadence by branch/territory.
- Follow-ups due, overdue, completed, and conversion.
- Enquiry pipeline by stage, product, brand, hospital, and owner.
- Collections captured vs verified and outstanding reconciliation.
- Expenses by category, employee, territory, and period.
- Data-quality indicators: duplicate branches, missing contact details, stale follow-ups, unlinked collections.

Staff performance must not be reduced to visit counts. Interpret visit activity alongside quality of outcomes, follow-up completion, territory workload, travel, and data completeness.

AI features should be read-only or draft-only initially:
- Voice-to-structured visit note with employee confirmation.
- Hospital/contact duplicate suggestions.
- Daily manager summary with links to source records.
- Follow-up recommendations and enquiry summaries.
- Expense anomaly flags with explanation.
- Natural-language analytics with visible filters and traceable source records.

AI must not independently verify payments, approve expenses, modify accounting records, send external messages, or change staff permissions.

## 8. Mobile and reliability requirements

- Mobile-first responsive interface for field staff.
- Large touch targets and short forms; save a visit draft before optional enrichment.
- Show network status and pending sync state.
- If offline support is added, use an explicit local queue, idempotency keys, retry policy, and conflict resolution; do not claim offline capability until tested.
- Handle denied GPS permission gracefully; visit capture must still work.
- Validate all user input and show actionable errors.
- Use pagination/search for large hospital, contact, and invoice datasets.

## 9. Delivery sequence and acceptance gates

### Phase 0 — Baseline and security audit
Deliver: route/component inventory, schema/policy inventory, auth-role map, secrets hygiene check, current build/lint status, and prioritized risks.
**Gate:** no feature migration until critical authorization risks have a tested remediation plan.

### Phase 1 — Workflow and data contract
Deliver: agreed field workflow, role matrix, entity relationship diagram, data dictionary, import samples, and migration plan.
**Gate:** owner confirms business rules and sample Tally mappings.

### Phase 2 — CRM and field workflow
Deliver: branch/contact quality, task plan, visit timeline, structured enquiries, follow-ups, and regression tests.
**Gate:** pilot users can complete a full visit without duplicate or orphaned records.

### Phase 3 — Collections and expense control
Deliver: collection capture, receipt evidence, verification workflow, expense claims, approval history, and reconciliation exports.
**Gate:** worker/accountant/admin permission tests pass.

### Phase 4 — Management analytics
Deliver: coverage, follow-up, enquiry, collection, expense, and data-quality dashboards.
**Gate:** dashboard totals reconcile to underlying records and agreed accounting extracts.

### Phase 5 — Integrations and AI
Deliver: controlled Tally import/export, approved WhatsApp/email integrations, and draft-only AI assistance.
**Gate:** each integration has explicit authorization, audit logs, failure handling, and human review.

### Phase 6 — Pilot and production
Deliver: pilot checklist, staff onboarding, backup/restore test, monitoring, incident process, and release notes.
**Gate:** owner signs off; deployment and public release are separate explicit decisions.

## 10. Immediate engineering tasks

1. Confirm repository default branch and working tree before edits.
2. Inventory all routes, components, hooks, migrations, policies, and storage buckets.
3. Compare repository migrations with the live Supabase schema and RLS policies.
4. Run install, lint, type-check (if configured), and production build.
5. Produce a risk register with severity, evidence, impact, and safe remediation.
6. Do not alter production data, apply migrations, change roles, or deploy during this audit.

## 11. Business decisions still assumed

These defaults are provisional and must be validated during pilot:
- Tally Gold remains the accounting system of record.
- Field workers can submit but cannot verify collections or approve expenses.
- GPS is event-based and disclosed, not continuous.
- Hospital branches are separate CRM locations.
- AI starts in read-only/draft-only mode.
- Existing user accounts and records are preserved; no mass reset or deletion.
