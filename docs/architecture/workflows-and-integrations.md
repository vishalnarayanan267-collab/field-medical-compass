# FieldReach Connect — Operational Workflows and Integrations

## 1. Hospital relationship workflow

A hospital record represents one physical branch/location.

1. Search by normalized name, branch/area and city before creating.
2. If a possible duplicate exists, show candidate branches and require human selection.
3. Create a new branch only when it is genuinely a different physical location.
4. Create contacts under the branch with name, designation and phone/email where available.
5. Maintain relationship timeline from visits, enquiries, follow-ups, demo/sample movements and invoice references.
6. Deactivate obsolete branches/contacts; do not hard-delete historical relationships.
7. Merge duplicates only through an audited admin procedure that remaps dependent records and retains an alias/redirect record.

Do not use a single text field to represent a whole hospital chain and every branch.

## 2. Field day workflow

### Start of day
- Worker sees a date-specific task list, due/overdue follow-ups and weekly goals.
- Display branch address/contact and prior interactions.
- Allow navigation to the destination using a map provider; the app is not a route optimizer in the first release.

### Visit capture
Required:
- Business visit date
- Hospital branch
- Purpose
- At least one meaningful outcome note/tag
- Current authenticated employee as staff_id (server/database constrained)

Optional where relevant:
- Contact met
- Products discussed
- Order/enquiry details
- Demo/sample activity
- Next action and due date
- Expense line(s) and receipt
- GPS snapshot with accuracy and timestamp

After save:
- Persist the visit as one event.
- Create related enquiry/follow-up/expense records in a controlled transaction or idempotent workflow.
- If a linked follow-up save fails, display it as a recoverable incomplete action; never imply that the complete workflow succeeded.
- Provide a visit confirmation and next due action.

### Visit status
Visits are historical events and should be append-only for field workers after submission. Corrections should be an explicit amendment event with who/when/why.

## 3. Task workflow

Admin assigns worker, branch, business date and objective. The worker can view the task and perform a permitted completion action. Completion records timestamp, optional disclosed GPS observation and completion notes. Worker must not change the assigned worker, branch, target date, assigner or objective. Reassignment belongs to admin.

Suggested states:
`assigned → in_progress → completed`
with controlled `cancelled` or `rescheduled` admin transitions. Current app uses a free-text status; constrain this before expanding workflow.

## 4. Enquiry and sales pipeline

A visit is not automatically an enquiry or order. Keep distinct events.

Suggested lifecycle:
`new → qualified → quotation_requested → quotation_sent → negotiation → order_confirmed → fulfilled → invoiced → won`
with terminal `lost` or `on_hold` reasons.

An enquiry can be sourced from:
- Field visit
- Phone call
- WhatsApp
- IndiaMART
- GeM opportunity/tender
- Referral or other

Each enquiry has:
- Hospital branch and primary contact
- Owner/assigned employee
- Source and source reference
- Multiple product line items, quantities and units
- Need/usage notes and urgency
- Competitor/context notes where collected
- Current stage, expected action/date and stage history
- Optional quote/order/invoice references

Do not treat an IndiaMART enquiry, GeM opportunity, verbal request or quote as a confirmed order. Maintain source and explicit stage transitions.

## 5. Follow-up workflow

A follow-up is a dated commitment, not just a note.

- Create from a visit or enquiry.
- Record action type, due date, responsible staff, contact, branch and context.
- Remind in-app first; notification delivery is a separate approved integration.
- Completion should record who and when; rescheduling should retain the previous due date/reason.
- Managers see overdue and unowned follow-ups.
- Reopening or cancellation should have a reason and history.

Measure overdue rate and conversion, not only raw follow-up count.

## 6. Collection workflow

1. Worker selects an invoice that is visible under their branch/assignment rights.
2. Enters reported amount, date, payment mode and reference/proof.
3. System validates positive amount and available balance inside a transaction.
4. Record is created as pending verification and linked to the authenticated worker.
5. Accountant checks receipt evidence and Tally record.
6. Verification records actor, timestamp, reference and decision.
7. If rejected/disputed, preserve original capture and create a dispute/correction event.
8. Reconciliation export includes only approved/verified entries with stable references.

Do not infer invoice balance from manually selected status. Do not allow a browser-side sum check to be the concurrency control. A database transaction must lock/check balance before accepting the report.

Current database has one `invoice_id` per collection. Multi-invoice allocation should be introduced only after real Tally exports and collection practices are inspected.

## 7. Expense claim workflow

Replace one expense amount on a visit with a claim containing multiple expense lines where business need requires it:
- Category (travel/petrol, food, lodging, courier, other approved)
- Amount and business date
- Description/reason
- Linked visit/task (optional)
- Receipt image/proof (optional or policy-required by category)
- Submitter and submission time

Suggested states:
`draft → submitted → approved`
or `rejected → resubmitted`, then `reimbursed` if LifeCare uses reimbursement tracking.

Approval event stores reviewer, time, decision, comments and previous state. A verified claim is not the same as a Tally posting; export/reconciliation status is separate.

## 8. Demo/sample custody workflow

A demo kit is an asset with a custody history, not just a current row.

- Checkout: kit/serial, employee, hospital branch, contact, date, due date and condition.
- Transfer: previous and new custodian with both event and reason.
- Return: date, condition and staff acknowledgement.
- Exception: overdue, damaged, lost or unreturned with a follow-up.
- Never erase a kit's history through worker DELETE.

If products are consumables rather than reusable kits, model sample quantity movement separately from durable asset custody.

## 9. Tally Gold integration — staged first

### Phase A: file contract discovery
Collect representative, redacted exports for:
- Ledger / party master
- Sales invoices / voucher register
- Receipt vouchers / payment collections
- Outstanding / bill-wise details
- Expense/accounting extract if applicable

Record export date, Tally version, company/ledger context, column names and data types. Do not assume column names or bill allocation semantics.

### Phase B: import staging
1. User uploads CSV/XLSX; file stored privately.
2. Create import batch and calculate file fingerprint.
3. Parse with size/type/row limits.
4. Map source columns to canonical fields with a versioned mapping profile.
5. Validate required identifiers, dates, amounts, duplicate voucher numbers and references.
6. Store rejected rows and explicit reason.
7. Preview counts/totals and matched/unmatched parties.
8. User confirms the batch.
9. Apply idempotently to mirror/staging tables; never overwrite a manually verified record silently.
10. Export reconciliation exceptions and audit summary.

### Phase C: reconciliation rules
- Preserve Tally company ID, voucher type, voucher number, voucher GUID/master ID where present.
- Match on stable source ID first; voucher display number plus type/date/party is a fallback with ambiguity flagged.
- Compare debit/credit signs carefully; never silently absolute-value amounts.
- Preserve bill-wise allocation data if supplied.
- Track imported, matched, conflict, approved, applied and reversed states separately.
- Re-importing the same source file must not duplicate vouchers/collections.

### Phase D: controlled automation
Only after file reconciliation has been proven over multiple accounting periods may a read-only integration be considered. Any future write-to-Tally automation needs a separate, explicit finance-control design and owner approval.

## 10. WhatsApp, email and external channels

- The first release may create a draft/copyable follow-up message but should not auto-send.
- Later provider integration requires business-owned account, template/consent review, webhook signature validation, delivery state, idempotency and opt-out management.
- Store provider message IDs and status rather than duplicating whole conversations unnecessarily.
- Never give AI free-form access to send messages or share invoices/receipts.
- IndiaMART/GeM connectors need source attribution, permission scope, rate limits, dedupe and human confirmation before quote/bid submission.

## 11. Offline and synchronization

Offline mode is not established by current source code. Do not label it offline-capable until implemented and tested.

When introduced:
- Store a local draft/queue with opaque idempotency key and client event ID.
- Never cache full invoice/collection history on a shared phone.
- Encrypt device storage where platform supports; expire local data on logout.
- Sync through an authenticated endpoint and re-check access at sync time.
- Reconcile duplicate submissions, edits to deactivated branches and conflicting assignment changes.
- Provide a visible queue state and manual retry.
- Do not use background location tracking.

## 12. Workflow acceptance tests

A complete pilot must prove:
- Worker creates a branch visit, selects contact, records an enquiry and next follow-up; timeline links all records.
- Worker cannot change owner/branch of another person's records.
- GPS denied does not prevent a valid visit.
- Repeated form submission does not create duplicate collection/visit events.
- Worker cannot self-verify or delete finance/custody events.
- Partial collection and overpayment scenarios are handled against transactional balances.
- Failed import rows are retained with error explanations; re-upload is idempotent.
- One source voucher cannot map to two invoices/collections silently.
