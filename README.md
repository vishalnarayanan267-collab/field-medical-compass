# FieldReach Connect

Independent field-force automation, hospital CRM and operational intelligence platform for LifeCare Medical Agency.

## Stack

- React 19 and TypeScript
- TanStack Start and Vite
- Tailwind CSS 4 and Radix UI
- Supabase Auth and PostgreSQL
- Recharts for operational analytics

## Development

Install dependencies with Bun:

```sh
bun install
bun run dev
```

Copy `.env.example` to `.env` and configure the new Supabase project's URL and publishable key. Never place a service-role key in a `VITE_*` variable.

## Quality checks

```sh
bun run test:unit
bun run typecheck
bun run lint
bun run build
```

## Engineering documents

- [System architecture](docs/architecture/README.md)
- [Current data model and target ERD](docs/architecture/data-model.md)
- [Security and authorization model](docs/architecture/security-and-authorization.md)
- [RLS policy matrix and test cases](docs/architecture/rls-policy-matrix.md)
- [Operational workflows and integrations](docs/architecture/workflows-and-integrations.md)
- [Analytics and AI guardrails](docs/architecture/analytics-and-ai.md)
- [Implementation roadmap and acceptance gates](docs/implementation/roadmap-and-acceptance.md)
- [Repository security audit](docs/SECURITY_AUDIT_2026-12-28.md)
- [Architecture decisions](docs/architecture/decisions/)

## Data and release safety

Tally Gold remains the accounting source of truth. FieldReach may capture, reconcile and analyse operational records, but it must not autonomously post financial transactions. Database migrations must be tested against this new isolated project, with role-based RLS tests and backup/restore checks, before production rollout.
