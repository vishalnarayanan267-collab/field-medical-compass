# FieldReach Connect — System Architecture

**Version:** 1.0 design baseline  
**Reviewed:** 2026-12-28  
**Implementation status:** Architecture specification; proposed future entities and controls are not yet deployed.

## 1. Purpose and product boundary

FieldReach Connect is the internal field-operations and customer-relationship platform for Life Care Medical Agency. It coordinates hospital-branch relationships, field visits, sales enquiries, tasks, follow-ups, demo/sample custody, collection capture, expense claims, and operational reporting.

It is **not** the accounting system, payment gateway, clinical record system, or autonomous purchasing system.

- **Accounting system of record:** Tally Gold.
- **Operational system of record:** FieldReach for field activity, assignments, relationship history, follow-up and submitted operational evidence.
- **Financial reconciliation:** FieldReach may stage/compare Tally extracts; it must not silently overwrite Tally or post vouchers.
- **AI boundary:** read-only analysis and draft suggestions, with human review. No autonomous payment verification, expense approval, accounting write, role change, or external message send.
- **Patient-data boundary:** do not collect patient-level clinical or identifying data. The CRM needs institutional contacts and product/commercial context, not patient records.

## 2. Architecture principles

1. Extend the existing product; preserve working workflows and historical data.
2. Enforce authorization in PostgreSQL and trusted server code, not UI visibility.
3. Separate business events from current-state summaries. Preserve immutable history for visits, collections, approvals, imports, and audit events.
4. Use structured relational data for anything that must be filtered, joined, reconciled, or measured.
5. Make important operations idempotent and transactional.
6. Keep Tally as accounting authority until reconciliation is proven.
7. Treat every third-party integration and AI output as untrusted until validated.
8. Collect only necessary personal/location data and explain foreground GPS capture.
9. Prefer reversible, additive migrations; no destructive cleanup as a routine workflow.
10. Each phase ends with tests and an operational acceptance gate.

## 3. Current technical baseline (repository review)

The repository currently uses:
- React 19 and TypeScript
- TanStack Start and TanStack Router
- Vite
- Tailwind CSS and Radix UI components
- Supabase Auth and PostgreSQL through `@supabase/supabase-js`
- Recharts for reporting components
- Bun lockfile is present; package scripts include `lint` and `build`

Current feature areas include worker, admin, and billing dashboards; hospital/contact directory; visit capture; tasks and weekly plans; follow-ups; collections/invoices; expense verification; leave requests; sample/demo kits; and event-based GPS snapshots.

Current schema/migration inventory is documented in [data-model.md](./data-model.md). The code/migration security findings are in [../SECURITY_AUDIT.md](../SECURITY_AUDIT.md).

## 4. System context

```mermaid
flowchart LR
  Worker[Field worker mobile browser]
  Admin[Owner / admin browser]
  Accountant[Accountant browser]
  App[FieldReach React + TanStack Start]
  Auth[Supabase Auth]
  DB[(Supabase PostgreSQL + RLS)]
  Storage[(Private Supabase Storage)]
  Tally[Tally Gold]
  Files[Approved CSV / XLSX exchange]
  AI[Read-only AI analysis layer]
  Msg[WhatsApp / email provider]
  Map[Maps / geocoding provider]

  Worker --> App
  Admin --> App
  Accountant --> App
  App <--> Auth
  App <--> DB
  App <--> Storage
  Tally --> Files
  Files --> App
  DB --> AI
  AI --> App
  App -. future approved integration .-> Msg
  App -. optional routing .-> Map
```

### Trust boundaries

- Browser code is untrusted. Users can alter requests and call Supabase endpoints directly.
- Supabase Auth establishes identity; it does not grant business privileges by itself.
- PostgreSQL grants + RLS are the authoritative data access boundary.
- Trusted server-side code may perform narrowly scoped privileged operations only after verifying the caller's identity, role, and object-level access.
- Service-role/secret keys bypass RLS and must never enter browser bundles, client-visible environment variables, logs, Git, or AI prompts.
- Tally extracts and external provider responses are untrusted input; validate and stage them.
- AI output is advisory text, not a command or verified fact.

## 5. Logical component architecture

| Component | Responsibility | Security boundary |
|---|---|---|
| Field workspace | Today's tasks, visit capture, follow-ups, collections submitted by a worker | Authenticated identity; own/assigned records only |
| Hospital CRM | Branch records and institutional contacts | Read access according to assignment; controlled create/update/deactivate |
| Task & route planning | Assignment, scheduling, completion | Only admin assigns; assigned worker can complete their own task |
| Sales operations | Product enquiry, product interest, quotation/order stages | Owner/assigned rep; immutable stage history |
| Collections | Capture payment evidence and reconciliation state | Worker submits own; accountant/admin verifies; no hard-delete |
| Expense control | Expense claims, attachments, approval history | Worker submits; accountant/admin decides |
| Asset custody | Demo kits and samples | Custody owner can return/update permitted fields; manager oversight |
| Management reporting | Coverage, pipeline, follow-ups, collection/expense views | Role-scoped read model; totals reconcile to source records |
| Tally import | Staging, validation, matching, exceptions, export | Accountant/admin only; human approval before applying |
| AI assistant | Summaries, transcription drafts, suggestions, anomaly flags | Least-privilege read; explicit human confirmation for any write |

## 6. Deployment and environment model

### Environments
- **Local:** developer machine + local Supabase stack for migrations, pgTAP, and integration tests.
- **Preview:** feature branch with isolated preview database if Lovable/Supabase branching is configured.
- **Production:** protected release path; backup and rollback plan; migration status verified before release.

Do not assume GitHub branches automatically have isolated Supabase databases. Verify Lovable and Supabase branch-environment configuration before relying on preview isolation.

### Configuration
- Browser configuration may include only Supabase URL and publishable key.
- Server-only configuration includes any privileged Supabase secret key, never prefixed with `VITE_`.
- Keep local `.env` out of Git. Commit only placeholder names in `.env.example`.
- A production secret rotation is required only when a genuinely privileged credential is found exposed or compromised; publishable keys are designed for browser use when RLS is correct.

## 7. Non-functional requirements

| Area | Target design |
|---|---|
| Mobile usability | Core visit and collection flows usable on ordinary Android phones; large touch targets and minimal typing |
| Reliability | Save draft before optional GPS; clear retry state; never silently drop a failed follow-up |
| Network | Show online/offline and pending-sync status; offline writes only after durable queue/idempotency/conflict design |
| Performance | Server-side pagination/search; indexed foreign keys and RLS filters; avoid fetching entire ledgers |
| Auditability | Append-only audit/event trail for privileged and financial state changes |
| Privacy | No patient medical records; purpose-limited foreground GPS; restricted financial and staff information |
| Accessibility | Labels, keyboard navigation, readable status, and non-color-only status communication |
| Operability | CI lint/build, RLS tests, migration checks, monitoring, backup/restore rehearsal |
| Recoverability | Restore procedure tested against a separate environment before release |

## 8. Key design choices

- Single-business deployment initially; keep tables business-scoped only if a multi-agency SaaS path becomes a real requirement.
- Existing `h_master` represents a physical hospital branch, not an entire hospital chain.
- Current invoices and collections are an operational mirror, not the accounting ledger. Tally IDs and source references must be retained during future imports.
- Event records (visits, collections, expense submissions, stage changes, asset movements) should be corrected through traceable adjustments rather than deletion.
- A map pin or client GPS coordinate is an observation, not cryptographic proof of attendance.
- Any use of AI must be permission-filtered at the data-query layer and should return traceable record references.

## 9. Release principle

A green frontend build is not production readiness. A release requires database migration validation, role-by-role RLS tests, workflow regression tests, import/export reconciliation, backup/restore evidence, and owner acceptance. The current repository review is not a live Supabase security certification.
