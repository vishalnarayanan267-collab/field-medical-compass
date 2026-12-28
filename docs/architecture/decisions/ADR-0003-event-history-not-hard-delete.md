# ADR-0003 — Preserve operational and financial event history

- **Status:** Accepted design baseline
- **Date:** 2026-12-28

## Context
Field visits, payments, expense claims, approvals, assignments and demo-kit custody are evidence of business activity. Hard deletion can erase audit history and break reconciliation.

## Decision
Treat visit, collection, expense submission, approval, stage-change, import and custody movement records as append-only business events for ordinary users. Corrections use an explicit amendment, void, reversal or adjustment event with actor, timestamp and reason.

## Consequences
- Workers cannot delete business/financial event rows.
- Admin correction is permission-gated and audited.
- Master data uses active/deactivated lifecycle and controlled merge rather than routine hard delete.
- Reporting includes correction/reversal semantics.
- Retention/deletion requirements must be documented and legally reviewed before production.
