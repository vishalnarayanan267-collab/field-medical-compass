-- Add covering indexes for foreign keys identified by Supabase's database linter.
-- These indexes support joins, parent-row updates/deletes and common operational lookups.
BEGIN;

CREATE INDEX IF NOT EXISTS assigned_tasks_assigned_by_idx ON public.assigned_tasks(assigned_by);
CREATE INDEX IF NOT EXISTS assigned_tasks_h_id_idx ON public.assigned_tasks(h_id);
CREATE INDEX IF NOT EXISTS collections_collected_by_idx ON public.collections(collected_by);
CREATE INDEX IF NOT EXISTS collections_verified_by_idx ON public.collections(verified_by);
CREATE INDEX IF NOT EXISTS daily_visit_logs_contact_met_id_idx ON public.daily_visit_logs(contact_met_id);
CREATE INDEX IF NOT EXISTS daily_visit_logs_expense_verified_by_idx ON public.daily_visit_logs(expense_verified_by);
CREATE INDEX IF NOT EXISTS demo_kits_contact_id_idx ON public.demo_kits(contact_id);
CREATE INDEX IF NOT EXISTS demo_kits_h_id_idx ON public.demo_kits(h_id);
CREATE INDEX IF NOT EXISTS demo_kits_visit_log_id_idx ON public.demo_kits(visit_log_id);
CREATE INDEX IF NOT EXISTS follow_ups_contact_id_idx ON public.follow_ups(contact_id);
CREATE INDEX IF NOT EXISTS follow_ups_h_id_idx ON public.follow_ups(h_id);
CREATE INDEX IF NOT EXISTS follow_ups_visit_log_id_idx ON public.follow_ups(visit_log_id);
CREATE INDEX IF NOT EXISTS invoices_created_by_idx ON public.invoices(created_by);
CREATE INDEX IF NOT EXISTS staff_leaves_reviewed_by_idx ON public.staff_leaves(reviewed_by);
CREATE INDEX IF NOT EXISTS weekly_plans_created_by_idx ON public.weekly_plans(created_by);

COMMIT;
