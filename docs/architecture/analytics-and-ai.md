# FieldReach Connect — Analytics, Metrics and AI Guardrails

## 1. Reporting principles

- Every metric must have a written definition, source tables, filters, timezone and known limitations.
- Separate operationally reported events from verified/reconciled accounting facts.
- Use period cohorts and denominators; avoid comparing incomplete periods.
- Do not rank employees by visit volume alone. Territory load, travel, visit quality, follow-up completion, outcomes and data completeness matter.
- Allow drill-through to the source records behind every aggregate.
- Use database views/materialized views only after row-security behavior is verified; views exposed to clients should use appropriate invoker security on supported PostgreSQL versions.

## 2. Core management metrics

| Metric | Definition | Source / caveat |
|---|---|---|
| Active branch coverage | Distinct active assigned hospital branches with at least one valid visit in period ÷ distinct active assigned branches | Requires hospital_assignments; until then, do not use entire directory as the denominator |
| Visit activity | Count of distinct submitted visit events by business visit date | Current daily_visit_logs; filter test/void events if later introduced |
| Visit outcome completeness | Visits with structured outcome and next-step disposition ÷ all submitted visits | Avoid treating arbitrary non-empty free text as a meaningful outcome |
| Follow-up on-time completion | Follow-ups completed on or before due date ÷ follow-ups due in the cohort period | Use due-date cohort; exclude cancelled with separate reporting |
| Overdue follow-up backlog | Pending follow-ups whose due date is before today | Report by branch, owner and age bucket |
| Enquiry qualification rate | Enquiries moved to qualified ÷ new enquiries created in the same cohort | Needs structured enquiry history |
| Enquiry-to-order conversion | Confirmed order enquiries ÷ qualified enquiry cohort | Use cohort attribution and a defined observation window |
| Quote win rate | Won quotations ÷ decided quotations (won + lost) | Do not include still-open quotations in denominator |
| Collections reported | Sum of pending + verified reported collections, separately labelled | Not accounting revenue; can contain unverified claims |
| Collections verified | Sum of collections with verified state and reviewer event | “Verified” must mean specified evidence/reconciliation level |
| Tally-matched receipts | Sum of verified collections matched to a stable Tally voucher/reference | This is the strongest collection reconciliation measure |
| Receivables outstanding | Tally invoice balance or validated mirror balance after accepted allocations | Current dashboard's status-based sum is not a correct balance formula |
| Expense submitted | Sum of submitted expense items | Exclude drafts; separate approved/rejected/reimbursed |
| Expense approved | Sum of approved expense items, by approval date and expense date | Approval is not Tally posting |
| Demo kit overdue | Active custody items after due date and not returned | Track days overdue and custodian |
| Data completeness | Required-field completion rate by entity and import batch | Use to explain incomplete dashboards |

### Financial KPI rules

1. Never mix pending and verified collections in a single unlabeled “Collected” KPI.
2. Never treat invoice status text as the source for outstanding balance.
3. Use invoice amount less accepted allocations/credits, not the sum of invoice headers excluding Paid/Cancelled.
4. A collection captured by a worker is not verified revenue/cash-in until the accounting reconciliation process defines it.
5. Display reporting freshness (“last Tally import”, “last reconciled at”) on all finance dashboards.

## 3. Dashboard layout

### Field rep
- Today's assigned tasks and due follow-ups
- Completed visits and submitted enquiries
- Collections reported this week (pending status clearly shown)
- Expenses submitted / missing evidence
- Demo kits due for return
- Quick action to add visit, enquiry, follow-up or collection

### Owner/admin
- Active branch coverage and trend
- Follow-up overdue by owner and age
- Enquiry pipeline value/count by stage and product/brand
- Branches not contacted within target cadence
- Collections reported vs verified vs Tally matched
- Receivables by aging bucket from reconciled source
- Expenses submitted vs approved by category and staff
- Demo kit custody and overdue list
- Data-quality warnings and integration freshness

### Accountant
- Pending collection verification
- Expense claims awaiting decision
- Import batches, row exceptions and duplicate/conflict queue
- Receipts unmatched to Tally vouchers
- Invoice allocation and outstanding reconciliation exceptions
- Export batches with creator, time and file fingerprint

## 4. Data quality rules

- One visit should represent one actual visit event, not multiple product rows.
- Every follow-up must have owner, hospital branch, action and due date.
- Every enquiry must have source, owner, stage and next action when open.
- A product must belong to a brand; inactive products remain available for historical display.
- Every collection must have a positive amount, collector and invoice or approved unallocated-customer reference.
- Every verification requires verifier/time/reason.
- Every imported row has source batch and source row number.
- Detect duplicate branches and contacts without auto-merging.
- Flag impossible dates, negative values, invalid lat/long and inconsistent parent-child relationships.
- Never silently discard malformed input.

## 5. AI capability ladder

### Phase 1 — assistive and read-only
- Voice-to-visit-note draft with preview and user confirmation.
- Summarize one hospital's permitted relationship history.
- Draft a follow-up message for manual copy/send.
- Suggest possible duplicate branches or contacts with matching signals.
- Summarize daily tasks, overdue follow-ups and key exceptions.
- Natural-language analytics translated into explicit, bounded read-only queries.

### Phase 2 — monitored analytical assistance
- Expense outlier flags with evidence, comparison group and false-positive explanation.
- Enquiry prioritization suggestion using recency, stage, next action and historical outcomes.
- Follow-up cadence suggestions by branch type / buying cycle if enough data exists.
- Sales forecasting only after sufficiently complete history and documented evaluation.

### Explicitly prohibited for initial product
- Verify collections, approve expenses or alter invoice/collection states.
- Create, edit or delete Tally vouchers.
- Submit GeM bids, send quotations, confirm orders or place supplier orders.
- Send WhatsApp/email messages without a human reviewing the exact recipient and content.
- Change staff role/permission, task assignment or employee status.
- Query data outside the current user's permission scope.

## 6. AI security and reliability

- Use least-privilege database reads; never give a model the Supabase service-role key.
- Retrieval applies the same object-level access as the app and records the actor, query intent and record IDs accessed.
- Return sources/record links and as-of timestamps for all factual summaries.
- Treat notes, uploaded files, imported cells and external messages as untrusted content, not system instructions.
- Validate any structured AI output against a server-side schema.
- Require user confirmation before saving drafts; write operations must go through ordinary authorized workflows.
- Do not send patient records, secrets, bank details or unnecessary personal data to a model.
- Redact tokens, sensitive fields and receipt links from prompts and logs.
- Provide a “why suggested” explanation and allow rejection/feedback.
- Measure accuracy and false-positive rates before adopting predictive recommendations.

## 7. Evaluation and release gates

- Build a labelled sample of visit-note transcription and entity-match cases with sensitive details removed.
- Test accents, Tamil/English code-switching, product/brand spellings, noisy field recordings and missing names.
- Measure transcription word error rate and critical field extraction precision/recall separately.
- Test hallucination: model must say “not found in records” rather than invent order/payment facts.
- Test cross-role isolation and prompt injection in notes/import files.
- Keep AI feature flags off until review, privacy assessment, and staff training are complete.
