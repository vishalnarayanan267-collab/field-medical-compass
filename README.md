# FieldReach Connect

Field CRM and field-expense workflow application for LifeCare Medical Agency.

## Current stack

React 19, TypeScript, TanStack Start, Vite, Tailwind/Radix UI, Supabase Auth/PostgreSQL and Recharts.

## Engineering documents

- [System architecture](docs/architecture/README.md)
- [Current data model and target ERD](docs/architecture/data-model.md)
- [Security and authorization model](docs/architecture/security-and-authorization.md)
- [RLS policy matrix and test cases](docs/architecture/rls-policy-matrix.md)
- [Operational workflows and integrations](docs/architecture/workflows-and-integrations.md)
- [Analytics and AI guardrails](docs/architecture/analytics-and-ai.md)
- [Implementation roadmap and acceptance gates](docs/implementation/roadmap-and-acceptance.md)
- [Repository security audit (2026-12-28)](docs/SECURITY_AUDIT_2026-12-28.md)
- [Architecture decisions](docs/architecture/decisions/)

## Development

Use Bun (see bun.lock):

~~~sh
bun install --frozen-lockfile
bun run dev
~~~

Required browser configuration is shown in [.env.example](.env.example). Copy it to .env and replace placeholders with the project's values. Never put a Supabase secret/service-role key in a variable prefixed with VITE_.

## Quality checks

~~~sh
bun run test:unit
bun run lint
bun run build
~~~

Database migrations and Row Level Security tests must be run against a local/isolated Supabase project before production release. The architecture and security audit documents distinguish source-repository findings from live database verification.
