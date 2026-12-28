# ADR-0004 — AI starts as read-only and draft-only

- **Status:** Accepted design baseline
- **Date:** 2026-12-28

## Context
The business wants AI summaries, field note assistance, follow-up support and analytics. Financial and customer information is sensitive, and autonomous transaction rights are not appropriate for the initial rollout.

## Decision
AI retrieval must use user-scoped, least-privilege data access. Initial AI outputs are analysis or drafts that a human reviews. AI does not verify collections, approve expenses, change roles, post Tally vouchers, submit bids/orders, or send external messages.

## Consequences
- Never provide a service-role key to an AI agent.
- Ground factual outputs in record references and timestamps.
- Treat notes, uploads and external content as untrusted data.
- Log retrieval scope and tool use without logging secrets.
- Add an explicit human-confirmation UI for any later write workflow.
