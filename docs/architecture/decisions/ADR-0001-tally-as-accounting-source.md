# ADR-0001 — Tally remains accounting system of record

- **Status:** Accepted design baseline
- **Date:** 2026-12-28
- **Decision owners:** LifeCare owner/accounting function

## Context
LifeCare currently uses Tally Gold for accounting. FieldReach is being extended to capture field activity, collection reports, expenses and commercial follow-ups. Directly duplicating accounting write behavior creates reconciliation and audit risk.

## Decision
Tally remains the accounting source of truth. FieldReach may store operational references, reported collections, expense submissions, import staging and reconciliation outcomes. Initial integration is file-based and human-reviewed.

## Consequences
- No AI or field worker posts accounting vouchers.
- Imported rows retain source IDs, batch IDs and provenance.
- Ambiguous matches remain unresolved until a human reviews them.
- Dashboard totals distinguish reported, verified and Tally-matched values.
- Any future write integration is a separate decision with explicit finance approval, idempotency, audit and rollback.
