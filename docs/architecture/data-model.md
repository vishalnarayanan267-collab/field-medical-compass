# FieldReach Connect — Data Model and Domain Boundaries

**Status:** Current schema inventory + proposed target model. Proposed entities are not deployed by this document.

## 1. Existing schema observed in repository migrations

| Table | Current responsibility | Important relationships / caveats |
|---|---|---|
| `h_master` | Hospital branch directory | Unique expression index on lower(name, branch area, city); invoices, visits, tasks, follow-ups and kits reference it |
| `h_contacts` | People working at a branch | FK to h_master; visit/follow-up/kit may reference a contact |
| `staff_profiles` | Auth user profile and app role | PK/FK to auth.users; roles admin, worker, accountant |
| `daily_visit_logs` | Visit event and legacy expenses | Contains both `date` and `visit_date`, outcome/product notes, optional GPS and expense verification fields |
| `assigned_tasks` | Admin-assigned field tasks | References worker, assigning staff, and hospital branch |
| `follow_ups` | Next action and due date | References staff, branch, optional contact and source visit |
| `weekly_plans` | Weekly goals and route notes | Unique (worker_id, week_start) |
| `staff_leaves` | Staff leave requests and decisions | Staff and reviewer references |
| `staff_locations` | Event-based location snapshots | Source is visit_log, task_update or manual; not continuous GPS tracking |
| `invoices` | Operational invoice header | One hospital branch, invoice number, amount, due/status and notes |
| `collections` | Collection against one invoice | One invoice FK, amount, method, submitter and verification fields |
| `demo_kits` | Sample/demo kit custody | Staff, hospital, contact and optional visit references |

Use the migration history as the versioned definition; use the deployed schema as the final authority before migration. The generated Supabase TypeScript types are a useful application contract but are not a substitute for the database catalog.

## 2. Current integrity gaps to resolve

1. **Two visit dates:** `date` defaults to current date and `visit_date` is added later. Define `visit_date` as the business date and `created_at` as immutable system timestamp; migrate/report legacy values only after profiling.
2. **Unstructured product activity:** `product_notes` and tags are free text. Product-level enquiries, quantity and order conversion cannot be reliably analysed.
3. **One collection to one invoice:** current schema has `collections.invoice_id`. Real customer receipts may settle more than one invoice; use allocations only after Tally mapping is understood.
4. **Expense granularity:** expense is one amount/category on a visit row. A visit/trip may have multiple line items and multiple receipts.
5. **Mutable financial records:** current data model permits edits/deletes at the policy layer; use approvals, correction records and audit history instead.
6. **Branch/contact lifecycle:** unique branch index is helpful but there is no controlled merge/deactivate model or contact duplicate workflow.
7. **Assignment scope:** there is no durable hospital-to-worker assignment table; current worker access largely derives from task/follow-up ownership.
8. **Product catalogue:** no normalized brands/products/suppliers table exists in the current migration set.
9. **Import provenance:** no first-class Tally import batch/row record, source voucher ID, duplicate resolution or exception lifecycle.
10. **Audit history:** no dedicated business audit log or approval history table exists in the reviewed migrations.

## 3. Target entity relationship model

```mermaid
erDiagram
  STAFF_PROFILES ||--o{ ASSIGNED_TASKS : assigned_worker
  STAFF_PROFILES ||--o{ VISITS : records
  STAFF_PROFILES ||--o{ FOLLOW_UPS : owns
  STAFF_PROFILES ||--o{ EXPENSE_CLAIMS : submits
  STAFF_PROFILES ||--o{ COLLECTIONS : collects
  HOSPITAL_BRANCHES ||--o{ HOSPITAL_CONTACTS : has
  HOSPITAL_BRANCHES ||--o{ VISITS : receives
  HOSPITAL_BRANCHES ||--o{ ASSIGNED_TASKS : target
  HOSPITAL_BRANCHES ||--o{ ENQUIRIES : receives
  HOSPITAL_BRANCHES ||--o{ INVOICES : billed_to
  VISITS ||--o{ VISIT_PRODUCTS : discusses
  VISITS ||--o{ FOLLOW_UPS : generates
  ENQUIRIES ||--o{ ENQUIRY_ITEMS : contains
  ENQUIRIES ||--o{ ENQUIRY_STAGE_HISTORY : changes
  BRANDS ||--o{ PRODUCTS : owns
  PRODUCTS ||--o{ ENQUIRY_ITEMS : requested
  PRODUCTS ||--o{ VISIT_PRODUCTS : discussed
  INVOICES ||--o{ INVOICE_ALLOCATIONS : receives
  COLLECTIONS ||--o{ INVOICE_ALLOCATIONS : allocates
  EXPENSE_CLAIMS ||--o{ EXPENSE_ITEMS : contains
  EXPENSE_CLAIMS ||--o{ APPROVAL_HISTORY : reviewed
  EXPENSE_ITEMS ||--o{ EXPENSE_ATTACHMENTS : evidenced
  IMPORT_BATCHES ||--o{ IMPORT_ROWS : contains
  HOSPITAL_BRANCHES ||--o{ HOSPITAL_ASSIGNMENTS : assigned
  STAFF_PROFILES ||--o{ HOSPITAL_ASSIGNMENTS : assigned_to
  VISITS ||--o{ AUDIT_EVENTS : audited
```

Target entity names may differ from implementation naming conventions. Keep current table names stable where practical and introduce normalized domain tables additively.

## 4. Proposed target entities

### CRM and team
- `h_master` (existing; branch-level physical location): add `normalized_name`, `is_active`, `created_by`, `updated_at`, optional address/coordinates only if the business needs them.
- `h_contacts` (existing): add email, active state, preferred contact method and updated timestamp only when the data is collected consistently.
- `hospital_assignments`: branch, staff, start/end date, assignment role, created_by; prevent overlapping active duplicates.
- `territories` and `staff_territories`: introduce only if managers need named geographies beyond a free-text weekly plan.

### Product and pipeline
- `brands`: normalized brand master (initial entries may include Helmer, Portex, BioradMedisys, Rivarp, Dolphin Sutures and Viggo; confirm spelling/current distribution list with owner).
- `products`: brand, SKU/catalogue code, description, unit, active flag; do not invent product SKUs.
- `enquiries`: branch, contact, owner, source (visit/phone/WhatsApp/IndiaMART/GeM/other), stage, next action, expected close date/value when known.
- `enquiry_items`: product, quantity, unit, notes and quotation/price fields where agreed.
- `enquiry_stage_history`: immutable old/new stage, actor, timestamp and reason.
- `visit_products`: links visit to one or more products, purpose/result and demo/sample details.

### Finance and expense evidence
- `invoices`: current header retained; add `source_system`, `source_record_id`, `last_import_batch_id`, and reconciliation status when Tally mapping is established.
- `collections`: capture claimed receipt and evidence; keep verification history separately.
- `invoice_allocations`: collection-to-invoice amount mapping for split receipts/multi-invoice receipts, introduced only after source-system matching rules are validated.
- `expense_claims`: employee, business date, claim state, submit/approve metadata and total derived from lines.
- `expense_items`: category, amount, currency, description, optional visit/task reference.
- `expense_attachments`: private object reference, checksum, mime type, size and uploader.
- `approval_history`: append-only reviewer, decision, timestamp and comments.
- Avoid storing bank credentials, card credentials, or full bank account information.

### Integrations and governance
- `import_batches`: source, file fingerprint, uploader, schema version, status, row counts and timestamps.
- `import_rows`: source row number, raw staged payload, validation result, mapped entity, duplicate/conflict result; limit access to finance/admin.
- `audit_events`: append-only actor, action, entity/table, entity ID, event time, request/correlation ID, safe before/after metadata. Never store access tokens or secrets.
- `integration_jobs`: provider, job type, idempotency key, state, attempt count, timestamps and safe error class. Avoid raw provider payloads unless retention and access are approved.

## 5. Integrity and data conventions

- Primary keys: UUID; foreign keys indexed and use explicit delete behavior.
- Time: store system event times as `timestamptz`; present in Asia/Kolkata. Business dates such as visit_date, due_date and invoice_date remain `date`.
- Money: use PostgreSQL `numeric(14,2)` or appropriately sized `numeric`; never use floating-point arithmetic for financial calculations. Currency defaults to INR only where scope is fixed; add currency code if multi-currency is possible.
- Quantity: use numeric precision appropriate to each unit; do not assume all products are integer-counted.
- Reference identifiers: preserve external source ID plus source system; don't rely on display invoice number alone for Tally matching.
- Statuses: use constrained enum/check or lookup tables, define allowed transitions and server-side state transitions.
- Deletes: restrict or soft-deactivate business masters with historical references. Financial events are corrected by reversals/adjustments, not hard deletion.
- Idempotency: import rows and external webhooks require unique keys within source/provider scope.
- Branch deduplication: normalize whitespace/case and compare city/branch; fuzzy matching should suggest possible duplicates for human confirmation, never silently merge.
- Contact deduplication: use phone/email/name as candidate signals; do not force uniqueness on name alone.
- Validation: non-negative expense and positive collection amount; database constraint is mandatory, not only frontend validation.

## 6. Accounting source-of-truth rules

- Tally Gold remains authoritative for posted invoices, ledger balances and accounting vouchers.
- FieldReach may store a reference/mirror for operational use with explicit sync state and last-verified timestamp.
- Collection captured by a field worker is a **reported receipt**, not automatically a verified or posted accounting receipt.
- A verified collection still needs reconciliation semantics: matched to Tally receipt/voucher reference or clearly labelled as checked evidence but not yet posted.
- Invoice balance must be derived from authoritative invoice amount less accepted allocations, not from manually setting invoice status.
- Never calculate outstanding as a sum of invoices marked anything except Paid. Current dashboard does this and does not subtract actual collections; replace with derived balances after data mapping and tests.

## 7. Migration strategy

1. Export/backup and inspect deployed schema, RLS policies, triggers, storage and live counts.
2. Profile existing rows: duplicate branches, nulls, date discrepancies, orphan candidates and amount validity.
3. Build a data dictionary with real sample records masked for personal information.
4. Add new structures and compatibility views/functions in an additive migration.
5. Backfill using deterministic scripts with a dry-run report and row-level reconciliation.
6. Add indexes/constraints only after duplicate and null remediation has been proven.
7. Run pgTAP RLS suite and application regression tests against a local/preview database.
8. Promote migration only after backup/restore and owner sign-off.

Never apply this target model directly over production data without a verified schema diff and rollback plan.
