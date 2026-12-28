# ADR-0002 — Database-enforced authorization

- **Status:** Accepted design baseline
- **Date:** 2026-12-28

## Context
The application uses Supabase Auth and a browser Supabase client. Browser code and local role state are user-controlled. The reviewed migrations contain broad policies that permit authenticated users to update or delete business/financial records.

## Decision
PostgreSQL grants and RLS are the authoritative row-level access boundary. Trusted server code may add business validation but cannot replace database authorization. User interface checks only improve usability.

## Consequences
- Define a role matrix before writing policies.
- Grant only the operations required by each role.
- Write explicit policies per operation.
- Protect privileged state transitions and columns.
- Test allowed and denied cases for anon, worker A, worker B, accountant and admin.
- Keep internal SECURITY DEFINER helpers in a non-exposed schema, with empty search_path and restricted execute grants.
