# FieldReach Connect — Row-Level Security Policy Matrix

**Status:** Target policy specification. Do not execute as SQL. Reconcile with deployed schema and the actual workflow before writing a migration.

## 1. Personas

- **anon:** no private access.
- **worker:** field representative; can access own operational records and minimum customer context needed for assigned work.
- **accountant:** financial review and reconciliation; not staff administration.
- **admin:** operational administration and team-wide visibility.

The current stored enum values are **admin**, **worker**, and **accountant**. Frontend alias **field_rep** maps to **worker**.

## 2. Table-by-table target

| Table | Worker | Accountant | Admin |
|---|---|---|---|
| staff_profiles | Read minimum directory/profile; edit own non-role profile fields only | Same | Read/manage workforce; change roles through guarded operation |
| h_master | Read permitted directory; request/add branch under duplicate validation | Read as needed | Create/update/deactivate/merge |
| h_contacts | Read permitted branch contacts; request/add contact | Read as needed | Create/update/deactivate/merge |
| daily_visit_logs | Insert own visit; read own visits; no update/delete | Read expense evidence; verify by guarded action | Team-wide read; audited correction only |
| assigned_tasks | Read assigned tasks; transition own task to permitted completion state | No routine access | Assign/reassign/reschedule/cancel |
| follow_ups | Read/insert own; complete or request reschedule with history | No routine access | Team-wide view and reassignment |
| weekly_plans | Read own | No routine access | Create/update |
| staff_leaves | Read/insert own; may cancel own pending request if policy supports it | No routine access | Read all and decide |
| staff_locations | Insert/read own snapshots | No routine access | Read team snapshots for disclosed purpose |
| invoices | Read minimum invoice context for permitted branches; no writes | Read/create/update mirror; no hard delete | Read/create/update; no hard delete |
| collections | Insert own pending collection; read own | Read all; verify/reject/reconcile with history | Read all; verify/reject/reconcile with history |
| demo_kits | Read own custody; checkout/return permitted assets; no delete | No routine access | Read/manage inventory and transfer history |

### Notes

- The existing UI permits field users to edit/delete hospital/contact rows. Restricting policies will require a matching UI change (remove delete controls and route edits to a request/admin workflow) to avoid confusing errors.
- The existing QuickPayment workflow lists unpaid invoices. Once hospital assignments exist, invoice SELECT should be scoped to assigned/approved branches; until then, the exact interim read rule must be deliberately chosen rather than granting all workers unrestricted invoice data.
- The current invoice and collection tables do not support multi-invoice allocations. Do not design an RLS policy around a future allocation table before it exists.
- Accountants should not inherit admin privileges merely because they can verify financial records.
- Admins should prefer deactivation/reversal over hard deletion. If a legally required deletion process exists, it needs its own review and audit semantics.

## 3. RLS policy construction rules

For every exposed table:
- Enable RLS explicitly.
- Revoke default privileges from anon and authenticated, then grant only required table/column operations.
- Create separate policies for SELECT, INSERT, UPDATE and DELETE.
- Include explicit TO authenticated or TO anon as intended.
- For UPDATE, use both USING and WITH CHECK; the row must remain within the caller's allowed scope after update.
- Avoid broad permissive FOR ALL policies combined with narrower policies: PostgreSQL permissive policies combine with OR semantics.
- Index foreign keys and columns used by policy predicates.
- Avoid recursive policy subqueries; use carefully scoped private helper functions only where necessary.
- Review function grants independently of table policies.

See [Supabase RLS guidance](https://supabase.com/docs/guides/database/postgres/row-level-security).

## 4. Required authorization test matrix

| Test | Anon | Worker A | Worker B | Accountant | Admin |
|---|---|---|---|---|---|
| Read own visit | Deny | Allow | Deny A's row | Allow finance subset | Allow |
| Insert visit as own user | Deny | Allow | Allow own only | Deny | Allow |
| Change another worker's visit | Deny | Deny | Deny | Deny except approved expense action | Controlled |
| Set own expense_verified=true | Deny | Deny | Deny | Only via verification action | Only via audited action |
| Read invoice for permitted branch | Deny | Allow | Only own permitted branch | Allow | Allow |
| Read unrelated invoice | Deny | Deny | Deny | Allow | Allow |
| Insert collection as current user | Deny | Allow pending, permitted invoice only | Allow pending, permitted invoice only | Allow per accounting process | Allow |
| Verify/delete collection | Deny | Deny | Deny | Verify only; no hard delete | Verify/correct; no routine hard delete |
| Update invoice amount/status | Deny | Deny | Deny | Controlled update | Controlled update |
| Delete invoice or cascade collections | Deny | Deny | Deny | Deny | Deny; use correction/void |
| Read another worker's GPS | Deny | Deny | Deny | Deny | Allow for defined need |
| Complete assigned task | Deny | Allow own task only | Allow own task only | Deny | Allow |
| Reassign task/change objective | Deny | Deny | Deny | Deny | Allow |
| Change staff role | Deny | Deny | Deny | Deny | Guarded admin action only |
| Upload/read receipt | Deny | Own claim only | Own claim only | Authorised finance scope | Authorised admin scope |

## 5. Required state-transition tests

- Pending task → completed by assigned worker: allowed.
- Pending task → completed by another worker: denied.
- Worker changes task worker_id/h_id/scheduled_date/assigned_by/task_notes: denied.
- Pending follow-up → done by owner: allowed.
- Worker changes follow-up owner/branch/contact: denied.
- Worker deletes demo-kit custody history: denied.
- New Auth user profile role becomes worker even if metadata/email contains role/admin markers.
- Profile row insertion by client cannot assign admin/accountant.
- Accountant verifies a pending expense/collection; actor and timestamp are assigned by database, not accepted from client payload.
- Repeated verification request is idempotent or rejected with an explicit state conflict.

## 6. Test execution

Use Supabase local development and pgTAP:

~~~sh
supabase start
supabase test db
~~~

The RLS suite must run as actual anon/authenticated database roles with request JWT subject set to isolated fixture users. It must test rows returned and effects of writes, not merely inspect pg_policies.

When a write is expected to be denied by RLS row filtering, a zero-row update/delete may return no error. Assert the row count and read the row back as its owner to prove it was unchanged.

Follow [Supabase RLS pgTAP testing guidance](https://supabase.com/docs/guides/database/postgres/testing-row-level-security).
