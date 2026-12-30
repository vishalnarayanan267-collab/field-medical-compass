-- FieldReach Connect: security hardening for existing operational tables.
-- This migration replaces repository-defined policies. Compare with the LIVE
-- Supabase schema/policies before production application.
-- See docs/SECURITY_AUDIT_2026-12-28.md and docs/architecture/rls-policy-matrix.md.

BEGIN;

-- New Auth sign-ups are held inactive until an admin activates the staff profile.
-- Existing records remain active by default, so current staff are not locked out.
ALTER TABLE public.staff_profiles
  ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT true;

-- Keep authorization helpers outside PostgREST's exposed public schema.
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA private TO authenticated;

CREATE OR REPLACE FUNCTION private.current_app_role()
RETURNS public.app_role
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT sp.role
  FROM public.staff_profiles AS sp
  WHERE sp.id = (SELECT auth.uid())
    AND sp.is_active IS TRUE
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION private.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(
    (SELECT private.current_app_role()) = 'admin'::public.app_role,
    false
  );
$$;

CREATE OR REPLACE FUNCTION private.is_accountant_or_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(
    (SELECT private.current_app_role()) IN (
      'accountant'::public.app_role,
      'admin'::public.app_role
    ),
    false
  );
$$;

REVOKE ALL ON FUNCTION private.current_app_role() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.is_admin() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.is_accountant_or_admin() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.current_app_role() TO authenticated;
GRANT EXECUTE ON FUNCTION private.is_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION private.is_accountant_or_admin() TO authenticated;

-- Never infer privilege from email address, user metadata, or a client-supplied role.
CREATE OR REPLACE FUNCTION private.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_staff_name text;
BEGIN
  v_staff_name :=
    COALESCE(
      NULLIF(BTRIM(NEW.raw_user_meta_data ->> 'staff_name'), ''),
      NULLIF(SPLIT_PART(COALESCE(NEW.email, ''), '@', 1), ''),
      'New Staff'
    );

  INSERT INTO public.staff_profiles (id, staff_name, role, is_active)
  VALUES (NEW.id, v_staff_name, 'worker'::public.app_role, false)
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW
EXECUTE FUNCTION private.handle_new_user();

REVOKE ALL ON FUNCTION private.handle_new_user() FROM PUBLIC, anon, authenticated;

-- Prevent a user from promoting or demoting their own profile.
CREATE OR REPLACE FUNCTION private.guard_staff_profile_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF CURRENT_USER IN ('postgres', 'supabase_admin', 'service_role') THEN
    RETURN NEW;
  END IF;

  IF NEW.id IS DISTINCT FROM OLD.id THEN
    RAISE EXCEPTION 'Staff profile identity cannot be changed';
  END IF;

  IF NEW.is_active IS DISTINCT FROM OLD.is_active THEN
    IF OLD.id = (SELECT auth.uid()) THEN
      RAISE EXCEPTION 'Users cannot activate or deactivate their own account';
    END IF;
    IF NOT COALESCE((SELECT private.is_admin()), false) THEN
      RAISE EXCEPTION 'Only an admin can activate or deactivate staff accounts';
    END IF;
  END IF;

  IF NEW.role IS DISTINCT FROM OLD.role THEN
    IF OLD.id = (SELECT auth.uid()) THEN
      RAISE EXCEPTION 'Users cannot change their own role';
    END IF;

    IF NOT COALESCE((SELECT private.is_admin()), false) THEN
      RAISE EXCEPTION 'Only an admin can change staff roles';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS staff_profiles_guard_role ON public.staff_profiles;
DROP TRIGGER IF EXISTS staff_profiles_role_guard ON public.staff_profiles;
CREATE TRIGGER staff_profiles_role_guard
BEFORE UPDATE ON public.staff_profiles
FOR EACH ROW
EXECUTE FUNCTION private.guard_staff_profile_update();

-- Keep visit submission, but ensure a worker cannot self-verify an expense.
CREATE OR REPLACE FUNCTION private.guard_visit_log_write()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_role public.app_role;
BEGIN
  IF CURRENT_USER IN ('postgres', 'supabase_admin', 'service_role') THEN
    RETURN NEW;
  END IF;

  v_role := (SELECT private.current_app_role());

  IF TG_OP = 'INSERT' THEN
    IF v_role NOT IN ('worker'::public.app_role, 'admin'::public.app_role)
       OR NEW.staff_id IS DISTINCT FROM (SELECT auth.uid()) THEN
      RAISE EXCEPTION 'Visits must be submitted by the signed-in field employee';
    END IF;

    NEW.expense_verified := false;
    NEW.expense_verified_by := NULL;
    NEW.expense_verified_at := NULL;
    RETURN NEW;
  END IF;

  IF v_role = 'accountant'::public.app_role THEN
    IF (to_jsonb(NEW) - ARRAY['expense_verified', 'expense_verified_by', 'expense_verified_at'])
       IS DISTINCT FROM
       (to_jsonb(OLD) - ARRAY['expense_verified', 'expense_verified_by', 'expense_verified_at']) THEN
      RAISE EXCEPTION 'Accountants may only verify submitted visit expenses';
    END IF;
  ELSIF v_role <> 'admin'::public.app_role THEN
    RAISE EXCEPTION 'Visit records cannot be edited by this role';
  END IF;

  IF NEW.expense_verified IS DISTINCT FROM OLD.expense_verified THEN
    IF NEW.expense_verified THEN
      NEW.expense_verified_by := (SELECT auth.uid());
      NEW.expense_verified_at := now();
    ELSE
      NEW.expense_verified_by := NULL;
      NEW.expense_verified_at := NULL;
    END IF;
  ELSIF NEW.expense_verified_by IS DISTINCT FROM OLD.expense_verified_by
     OR NEW.expense_verified_at IS DISTINCT FROM OLD.expense_verified_at THEN
    RAISE EXCEPTION 'Expense verifier metadata is system controlled';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_visit_log_write ON public.daily_visit_logs;
CREATE TRIGGER guard_visit_log_write
BEFORE INSERT OR UPDATE ON public.daily_visit_logs
FOR EACH ROW
EXECUTE FUNCTION private.guard_visit_log_write();

-- Collections are submitted unverified; verification is a separate finance action.
CREATE OR REPLACE FUNCTION private.guard_collection_write()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_role public.app_role;
BEGIN
  IF CURRENT_USER IN ('postgres', 'supabase_admin', 'service_role') THEN
    RETURN NEW;
  END IF;

  v_role := (SELECT private.current_app_role());

  IF TG_OP = 'INSERT' THEN
    IF v_role NOT IN (
      'worker'::public.app_role,
      'accountant'::public.app_role,
      'admin'::public.app_role
    ) THEN
      RAISE EXCEPTION 'This role cannot submit collections';
    END IF;

    IF NEW.collected_by IS DISTINCT FROM (SELECT auth.uid()) THEN
      RAISE EXCEPTION 'Collection submitter must be the signed-in user';
    END IF;

    IF NEW.amount <= 0 THEN
      RAISE EXCEPTION 'Collection amount must be positive';
    END IF;

    NEW.verified := false;
    NEW.verified_by := NULL;
    NEW.verified_at := NULL;
    RETURN NEW;
  END IF;

  IF v_role = 'accountant'::public.app_role THEN
    IF (to_jsonb(NEW) - ARRAY['verified', 'verified_by', 'verified_at', 'updated_at'])
       IS DISTINCT FROM
       (to_jsonb(OLD) - ARRAY['verified', 'verified_by', 'verified_at', 'updated_at']) THEN
      RAISE EXCEPTION 'Accountants may only verify or unverify collection records';
    END IF;
  ELSIF v_role <> 'admin'::public.app_role THEN
    RAISE EXCEPTION 'Collections cannot be edited by this role';
  END IF;

  IF NEW.verified IS DISTINCT FROM OLD.verified THEN
    IF NEW.verified THEN
      NEW.verified_by := (SELECT auth.uid());
      NEW.verified_at := now();
    ELSE
      NEW.verified_by := NULL;
      NEW.verified_at := NULL;
    END IF;
  ELSIF NEW.verified_by IS DISTINCT FROM OLD.verified_by
     OR NEW.verified_at IS DISTINCT FROM OLD.verified_at THEN
    RAISE EXCEPTION 'Collection verifier metadata is system controlled';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_collection_write ON public.collections;
CREATE TRIGGER guard_collection_write
BEFORE INSERT OR UPDATE ON public.collections
FOR EACH ROW
EXECUTE FUNCTION private.guard_collection_write();

-- Assigned workers may complete their own task, but may not rewrite its assignment.
CREATE OR REPLACE FUNCTION private.guard_assigned_task_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_role public.app_role;
BEGIN
  IF CURRENT_USER IN ('postgres', 'supabase_admin', 'service_role') THEN
    RETURN NEW;
  END IF;

  v_role := (SELECT private.current_app_role());

  IF v_role = 'admin'::public.app_role THEN
    RETURN NEW;
  END IF;

  IF v_role <> 'worker'::public.app_role
     OR OLD.worker_id IS DISTINCT FROM (SELECT auth.uid()) THEN
    RAISE EXCEPTION 'Only the assigned worker or admin can update this task';
  END IF;

  IF (to_jsonb(NEW) - ARRAY['status', 'completed_at', 'latitude', 'longitude'])
     IS DISTINCT FROM
     (to_jsonb(OLD) - ARRAY['status', 'completed_at', 'latitude', 'longitude']) THEN
    RAISE EXCEPTION 'Workers cannot change task assignment or objective';
  END IF;

  IF OLD.status = 'Completed' OR NEW.status <> 'Completed' THEN
    RAISE EXCEPTION 'Workers may only complete a pending task once';
  END IF;

  NEW.completed_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_assigned_task_update ON public.assigned_tasks;
CREATE TRIGGER guard_assigned_task_update
BEFORE UPDATE ON public.assigned_tasks
FOR EACH ROW
EXECUTE FUNCTION private.guard_assigned_task_update();

-- Follow-up owners may close/reopen their own follow-ups, not reassign or rewrite them.
CREATE OR REPLACE FUNCTION private.guard_follow_up_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_role public.app_role;
BEGIN
  IF CURRENT_USER IN ('postgres', 'supabase_admin', 'service_role') THEN
    RETURN NEW;
  END IF;

  v_role := (SELECT private.current_app_role());

  IF v_role = 'admin'::public.app_role THEN
    RETURN NEW;
  END IF;

  IF v_role <> 'worker'::public.app_role
     OR OLD.staff_id IS DISTINCT FROM (SELECT auth.uid()) THEN
    RAISE EXCEPTION 'Only the follow-up owner or admin can update this follow-up';
  END IF;

  IF (to_jsonb(NEW) - ARRAY['status', 'completed_at', 'updated_at'])
     IS DISTINCT FROM
     (to_jsonb(OLD) - ARRAY['status', 'completed_at', 'updated_at']) THEN
    RAISE EXCEPTION 'Workers may only change follow-up completion state';
  END IF;

  IF NEW.status NOT IN ('Pending', 'Done') THEN
    RAISE EXCEPTION 'Invalid follow-up status';
  END IF;

  NEW.completed_at := CASE WHEN NEW.status = 'Done' THEN now() ELSE NULL END;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_follow_up_update ON public.follow_ups;
CREATE TRIGGER guard_follow_up_update
BEFORE UPDATE ON public.follow_ups
FOR EACH ROW
EXECUTE FUNCTION private.guard_follow_up_update();

-- Demo-kit workers can mark an asset returned, but cannot transfer/delete custody history.
CREATE OR REPLACE FUNCTION private.guard_demo_kit_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_role public.app_role;
BEGIN
  IF CURRENT_USER IN ('postgres', 'supabase_admin', 'service_role') THEN
    RETURN NEW;
  END IF;

  v_role := (SELECT private.current_app_role());

  IF v_role = 'admin'::public.app_role THEN
    RETURN NEW;
  END IF;

  IF v_role <> 'worker'::public.app_role
     OR OLD.staff_id IS DISTINCT FROM (SELECT auth.uid()) THEN
    RAISE EXCEPTION 'Only the assigned custodian or admin can update a demo kit';
  END IF;

  IF (to_jsonb(NEW) - ARRAY['status', 'returned_at', 'updated_at'])
     IS DISTINCT FROM
     (to_jsonb(OLD) - ARRAY['status', 'returned_at', 'updated_at']) THEN
    RAISE EXCEPTION 'Workers may only change demo-kit return status';
  END IF;

  IF NEW.status NOT IN ('Checked Out', 'Pending Follow-up', 'Returned') THEN
    RAISE EXCEPTION 'Invalid demo-kit status';
  END IF;

  NEW.returned_at := CASE WHEN NEW.status = 'Returned' THEN now() ELSE NULL END;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_demo_kit_update ON public.demo_kits;
CREATE TRIGGER guard_demo_kit_update
BEFORE UPDATE ON public.demo_kits
FOR EACH ROW
EXECUTE FUNCTION private.guard_demo_kit_update();

-- Leave requesters may edit only their own pending request fields.
CREATE OR REPLACE FUNCTION private.guard_staff_leave_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_role public.app_role;
BEGIN
  IF CURRENT_USER IN ('postgres', 'supabase_admin', 'service_role') THEN
    RETURN NEW;
  END IF;

  v_role := (SELECT private.current_app_role());

  IF v_role = 'admin'::public.app_role THEN
    RETURN NEW;
  END IF;

  IF v_role <> 'worker'::public.app_role
     OR OLD.staff_id IS DISTINCT FROM (SELECT auth.uid())
     OR OLD.status <> 'Pending' THEN
    RAISE EXCEPTION 'Only an admin may decide a leave request';
  END IF;

  IF (to_jsonb(NEW) - ARRAY['leave_type', 'duration_type', 'hours_needed', 'start_date', 'end_date', 'reason_notes', 'updated_at'])
     IS DISTINCT FROM
     (to_jsonb(OLD) - ARRAY['leave_type', 'duration_type', 'hours_needed', 'start_date', 'end_date', 'reason_notes', 'updated_at']) THEN
    RAISE EXCEPTION 'Workers may only edit their own pending leave details';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_staff_leave_update ON public.staff_leaves;
CREATE TRIGGER guard_staff_leave_update
BEFORE UPDATE ON public.staff_leaves
FOR EACH ROW
EXECUTE FUNCTION private.guard_staff_leave_update();

-- Append-only audit trail for financial, identity, assignment and custody events.
CREATE TABLE IF NOT EXISTS public.audit_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id uuid REFERENCES public.staff_profiles(id) ON DELETE SET NULL,
  event_type text NOT NULL CHECK (event_type IN ('INSERT', 'UPDATE', 'DELETE')),
  entity_table text NOT NULL,
  entity_id uuid NOT NULL,
  old_values jsonb NOT NULL DEFAULT '{}'::jsonb,
  new_values jsonb NOT NULL DEFAULT '{}'::jsonb,
  occurred_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS audit_events_entity_idx
  ON public.audit_events (entity_table, entity_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS audit_events_actor_idx
  ON public.audit_events (actor_id, occurred_at DESC);

ALTER TABLE public.audit_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.audit_events FROM anon, authenticated;
GRANT SELECT ON TABLE public.audit_events TO authenticated;
GRANT ALL ON TABLE public.audit_events TO service_role;

CREATE OR REPLACE FUNCTION private.write_audit_event()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_entity_id uuid;
  v_old jsonb := '{}'::jsonb;
  v_new jsonb := '{}'::jsonb;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_entity_id := OLD.id;
  ELSE
    v_entity_id := NEW.id;
  END IF;

  IF TG_TABLE_NAME = 'collections' THEN
    IF TG_OP <> 'INSERT' THEN
      v_old := jsonb_build_object(
        'invoice_id', OLD.invoice_id,
        'amount', OLD.amount,
        'collected_date', OLD.collected_date,
        'method', OLD.method,
        'collected_by', OLD.collected_by,
        'verified', OLD.verified,
        'verified_by', OLD.verified_by,
        'verified_at', OLD.verified_at
      );
    END IF;
    IF TG_OP <> 'DELETE' THEN
      v_new := jsonb_build_object(
        'invoice_id', NEW.invoice_id,
        'amount', NEW.amount,
        'collected_date', NEW.collected_date,
        'method', NEW.method,
        'collected_by', NEW.collected_by,
        'verified', NEW.verified,
        'verified_by', NEW.verified_by,
        'verified_at', NEW.verified_at
      );
    END IF;
  ELSIF TG_TABLE_NAME = 'invoices' THEN
    IF TG_OP <> 'INSERT' THEN
      v_old := jsonb_build_object(
        'invoice_number', OLD.invoice_number,
        'h_id', OLD.h_id,
        'amount', OLD.amount,
        'issued_date', OLD.issued_date,
        'due_date', OLD.due_date,
        'status', OLD.status
      );
    END IF;
    IF TG_OP <> 'DELETE' THEN
      v_new := jsonb_build_object(
        'invoice_number', NEW.invoice_number,
        'h_id', NEW.h_id,
        'amount', NEW.amount,
        'issued_date', NEW.issued_date,
        'due_date', NEW.due_date,
        'status', NEW.status
      );
    END IF;
  ELSIF TG_TABLE_NAME = 'daily_visit_logs' THEN
    IF TG_OP <> 'INSERT' THEN
      v_old := jsonb_build_object(
        'staff_id', OLD.staff_id,
        'h_id', OLD.h_id,
        'visit_date', OLD.visit_date,
        'expense_amount', OLD.expense_amount,
        'expense_category', OLD.expense_category,
        'expense_verified', OLD.expense_verified,
        'expense_verified_by', OLD.expense_verified_by,
        'expense_verified_at', OLD.expense_verified_at
      );
    END IF;
    IF TG_OP <> 'DELETE' THEN
      v_new := jsonb_build_object(
        'staff_id', NEW.staff_id,
        'h_id', NEW.h_id,
        'visit_date', NEW.visit_date,
        'expense_amount', NEW.expense_amount,
        'expense_category', NEW.expense_category,
        'expense_verified', NEW.expense_verified,
        'expense_verified_by', NEW.expense_verified_by,
        'expense_verified_at', NEW.expense_verified_at
      );
    END IF;
  ELSIF TG_TABLE_NAME = 'staff_profiles' THEN
    IF TG_OP <> 'INSERT' THEN
      v_old := jsonb_build_object('staff_name', OLD.staff_name, 'role', OLD.role, 'is_active', OLD.is_active);
    END IF;
    IF TG_OP <> 'DELETE' THEN
      v_new := jsonb_build_object('staff_name', NEW.staff_name, 'role', NEW.role, 'is_active', NEW.is_active);
    END IF;
  ELSIF TG_TABLE_NAME = 'assigned_tasks' THEN
    IF TG_OP <> 'INSERT' THEN
      v_old := jsonb_build_object(
        'assigned_by', OLD.assigned_by, 'worker_id', OLD.worker_id,
        'h_id', OLD.h_id, 'scheduled_date', OLD.scheduled_date, 'status', OLD.status
      );
    END IF;
    IF TG_OP <> 'DELETE' THEN
      v_new := jsonb_build_object(
        'assigned_by', NEW.assigned_by, 'worker_id', NEW.worker_id,
        'h_id', NEW.h_id, 'scheduled_date', NEW.scheduled_date, 'status', NEW.status
      );
    END IF;
  ELSIF TG_TABLE_NAME = 'follow_ups' THEN
    IF TG_OP <> 'INSERT' THEN
      v_old := jsonb_build_object(
        'staff_id', OLD.staff_id, 'h_id', OLD.h_id,
        'due_date', OLD.due_date, 'action_type', OLD.action_type, 'status', OLD.status
      );
    END IF;
    IF TG_OP <> 'DELETE' THEN
      v_new := jsonb_build_object(
        'staff_id', NEW.staff_id, 'h_id', NEW.h_id,
        'due_date', NEW.due_date, 'action_type', NEW.action_type, 'status', NEW.status
      );
    END IF;
  ELSIF TG_TABLE_NAME = 'demo_kits' THEN
    IF TG_OP <> 'INSERT' THEN
      v_old := jsonb_build_object(
        'staff_id', OLD.staff_id, 'h_id', OLD.h_id,
        'kit_name', OLD.kit_name, 'serial_number', OLD.serial_number,
        'due_date', OLD.due_date, 'status', OLD.status
      );
    END IF;
    IF TG_OP <> 'DELETE' THEN
      v_new := jsonb_build_object(
        'staff_id', NEW.staff_id, 'h_id', NEW.h_id,
        'kit_name', NEW.kit_name, 'serial_number', NEW.serial_number,
        'due_date', NEW.due_date, 'status', NEW.status
      );
    END IF;
  ELSIF TG_TABLE_NAME = 'h_master' THEN
    IF TG_OP <> 'INSERT' THEN
      v_old := jsonb_build_object('h_name', OLD.h_name, 'branch_area', OLD.branch_area, 'city', OLD.city);
    END IF;
    IF TG_OP <> 'DELETE' THEN
      v_new := jsonb_build_object('h_name', NEW.h_name, 'branch_area', NEW.branch_area, 'city', NEW.city);
    END IF;
  ELSIF TG_TABLE_NAME = 'h_contacts' THEN
    IF TG_OP <> 'INSERT' THEN
      v_old := jsonb_build_object('h_id', OLD.h_id, 'contact_name', OLD.contact_name, 'posting_designation', OLD.posting_designation);
    END IF;
    IF TG_OP <> 'DELETE' THEN
      v_new := jsonb_build_object('h_id', NEW.h_id, 'contact_name', NEW.contact_name, 'posting_designation', NEW.posting_designation);
    END IF;
  END IF;

  INSERT INTO public.audit_events (
    actor_id, event_type, entity_table, entity_id, old_values, new_values
  )
  VALUES (
    (SELECT auth.uid()), TG_OP, TG_TABLE_NAME, v_entity_id, v_old, v_new
  );

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.write_audit_event() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS audit_collections ON public.collections;
CREATE TRIGGER audit_collections AFTER INSERT OR UPDATE OR DELETE ON public.collections
FOR EACH ROW EXECUTE FUNCTION private.write_audit_event();

DROP TRIGGER IF EXISTS audit_invoices ON public.invoices;
CREATE TRIGGER audit_invoices AFTER INSERT OR UPDATE OR DELETE ON public.invoices
FOR EACH ROW EXECUTE FUNCTION private.write_audit_event();

DROP TRIGGER IF EXISTS audit_visit_logs ON public.daily_visit_logs;
CREATE TRIGGER audit_visit_logs AFTER INSERT OR UPDATE OR DELETE ON public.daily_visit_logs
FOR EACH ROW EXECUTE FUNCTION private.write_audit_event();

DROP TRIGGER IF EXISTS audit_staff_profiles ON public.staff_profiles;
CREATE TRIGGER audit_staff_profiles AFTER INSERT OR UPDATE OR DELETE ON public.staff_profiles
FOR EACH ROW EXECUTE FUNCTION private.write_audit_event();

DROP TRIGGER IF EXISTS audit_assigned_tasks ON public.assigned_tasks;
CREATE TRIGGER audit_assigned_tasks AFTER INSERT OR UPDATE OR DELETE ON public.assigned_tasks
FOR EACH ROW EXECUTE FUNCTION private.write_audit_event();

DROP TRIGGER IF EXISTS audit_follow_ups ON public.follow_ups;
CREATE TRIGGER audit_follow_ups AFTER INSERT OR UPDATE OR DELETE ON public.follow_ups
FOR EACH ROW EXECUTE FUNCTION private.write_audit_event();

DROP TRIGGER IF EXISTS audit_demo_kits ON public.demo_kits;
CREATE TRIGGER audit_demo_kits AFTER INSERT OR UPDATE OR DELETE ON public.demo_kits
FOR EACH ROW EXECUTE FUNCTION private.write_audit_event();

DROP TRIGGER IF EXISTS audit_h_master ON public.h_master;
CREATE TRIGGER audit_h_master AFTER INSERT OR UPDATE OR DELETE ON public.h_master
FOR EACH ROW EXECUTE FUNCTION private.write_audit_event();

DROP TRIGGER IF EXISTS audit_h_contacts ON public.h_contacts;
CREATE TRIGGER audit_h_contacts AFTER INSERT OR UPDATE OR DELETE ON public.h_contacts
FOR EACH ROW EXECUTE FUNCTION private.write_audit_event();

-- Replace all policies on the existing application tables so no permissive
-- legacy policy remains OR-ed with the new role-specific policies.
DO $$
DECLARE
  v_policy record;
BEGIN
  FOR v_policy IN
    SELECT schemaname, tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = ANY (ARRAY[
        'h_master', 'h_contacts', 'staff_profiles', 'daily_visit_logs',
        'assigned_tasks', 'follow_ups', 'weekly_plans', 'staff_leaves',
        'staff_locations', 'invoices', 'collections', 'demo_kits'
      ])
  LOOP
    EXECUTE format(
      'DROP POLICY %I ON %I.%I',
      v_policy.policyname, v_policy.schemaname, v_policy.tablename
    );
  END LOOP;
END;
$$;

-- Minimum grants. RLS below defines which rows/actions each custom role may use.
REVOKE ALL ON TABLE
  public.h_master, public.h_contacts, public.staff_profiles,
  public.daily_visit_logs, public.assigned_tasks, public.follow_ups,
  public.weekly_plans, public.staff_leaves, public.staff_locations,
  public.invoices, public.collections, public.demo_kits
FROM anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.h_master, public.h_contacts TO authenticated;
GRANT SELECT, UPDATE ON TABLE public.staff_profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.daily_visit_logs TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.assigned_tasks TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.follow_ups TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.weekly_plans, public.staff_leaves TO authenticated;
GRANT SELECT, INSERT ON TABLE public.staff_locations TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.invoices, public.collections, public.demo_kits TO authenticated;

-- Hospital and contact directory: all active staff can read; field staff can add;
-- only admins can edit/delete. Later phases can replace global read with assignments.
CREATE POLICY h_master_select_staff ON public.h_master
FOR SELECT TO authenticated
USING ((SELECT private.current_app_role()) IS NOT NULL);
CREATE POLICY h_master_insert_field_or_admin ON public.h_master
FOR INSERT TO authenticated
WITH CHECK ((SELECT private.current_app_role()) IN ('worker'::public.app_role, 'admin'::public.app_role));
CREATE POLICY h_master_update_admin ON public.h_master
FOR UPDATE TO authenticated
USING ((SELECT private.is_admin()))
WITH CHECK ((SELECT private.is_admin()));
CREATE POLICY h_master_delete_admin ON public.h_master
FOR DELETE TO authenticated
USING ((SELECT private.is_admin()));

CREATE POLICY h_contacts_select_staff ON public.h_contacts
FOR SELECT TO authenticated
USING ((SELECT private.current_app_role()) IS NOT NULL);
CREATE POLICY h_contacts_insert_field_or_admin ON public.h_contacts
FOR INSERT TO authenticated
WITH CHECK ((SELECT private.current_app_role()) IN ('worker'::public.app_role, 'admin'::public.app_role));
CREATE POLICY h_contacts_update_admin ON public.h_contacts
FOR UPDATE TO authenticated
USING ((SELECT private.is_admin()))
WITH CHECK ((SELECT private.is_admin()));
CREATE POLICY h_contacts_delete_admin ON public.h_contacts
FOR DELETE TO authenticated
USING ((SELECT private.is_admin()));

-- Profiles: user provisioning happens only through the Auth trigger.
CREATE POLICY staff_profiles_select_staff ON public.staff_profiles
FOR SELECT TO authenticated
USING (id = (SELECT auth.uid()) OR (SELECT private.current_app_role()) IS NOT NULL);
CREATE POLICY staff_profiles_update_self_or_admin ON public.staff_profiles
FOR UPDATE TO authenticated
USING (id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
WITH CHECK (id = (SELECT auth.uid()) OR (SELECT private.is_admin()));

-- Visits: own operational rows for field staff; team view and verification for finance/admin.
CREATE POLICY daily_visit_logs_select_scoped ON public.daily_visit_logs
FOR SELECT TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (
    staff_id = (SELECT auth.uid())
    OR (SELECT private.is_accountant_or_admin())
  )
);
CREATE POLICY daily_visit_logs_insert_own ON public.daily_visit_logs
FOR INSERT TO authenticated
WITH CHECK (
  staff_id = (SELECT auth.uid())
  AND (SELECT private.current_app_role()) IN ('worker'::public.app_role, 'admin'::public.app_role)
);
CREATE POLICY daily_visit_logs_update_finance_or_admin ON public.daily_visit_logs
FOR UPDATE TO authenticated
USING ((SELECT private.is_accountant_or_admin()))
WITH CHECK ((SELECT private.is_accountant_or_admin()));

-- Tasks: admin assigns; a worker sees/completes only their own.
CREATE POLICY assigned_tasks_select_own_or_admin ON public.assigned_tasks
FOR SELECT TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (worker_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
);
CREATE POLICY assigned_tasks_insert_admin ON public.assigned_tasks
FOR INSERT TO authenticated
WITH CHECK (
  (SELECT private.is_admin())
  AND assigned_by = (SELECT auth.uid())
);
CREATE POLICY assigned_tasks_update_owner_or_admin ON public.assigned_tasks
FOR UPDATE TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (worker_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
)
WITH CHECK (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (worker_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
);
CREATE POLICY assigned_tasks_delete_admin ON public.assigned_tasks
FOR DELETE TO authenticated
USING ((SELECT private.is_admin()));

-- Follow-ups: owner may create and complete; admin has team-wide control.
CREATE POLICY follow_ups_select_owner_or_admin ON public.follow_ups
FOR SELECT TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (staff_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
);
CREATE POLICY follow_ups_insert_owner ON public.follow_ups
FOR INSERT TO authenticated
WITH CHECK (
  staff_id = (SELECT auth.uid())
  AND (SELECT private.current_app_role()) IN ('worker'::public.app_role, 'admin'::public.app_role)
);
CREATE POLICY follow_ups_update_owner_or_admin ON public.follow_ups
FOR UPDATE TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (staff_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
)
WITH CHECK (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (staff_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
);

-- Weekly plans: staff read their own; admin creates/updates team plans.
CREATE POLICY weekly_plans_select_owner_or_admin ON public.weekly_plans
FOR SELECT TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (worker_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
);
CREATE POLICY weekly_plans_insert_admin ON public.weekly_plans
FOR INSERT TO authenticated
WITH CHECK ((SELECT private.is_admin()) AND created_by = (SELECT auth.uid()));
CREATE POLICY weekly_plans_update_admin ON public.weekly_plans
FOR UPDATE TO authenticated
USING ((SELECT private.is_admin()))
WITH CHECK ((SELECT private.is_admin()));

-- Leave requests: workers create/read/update their own pending request; admin decides.
CREATE POLICY staff_leaves_select_owner_or_admin ON public.staff_leaves
FOR SELECT TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (staff_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
);
CREATE POLICY staff_leaves_insert_owner ON public.staff_leaves
FOR INSERT TO authenticated
WITH CHECK (
  staff_id = (SELECT auth.uid())
  AND (SELECT private.current_app_role()) = 'worker'::public.app_role
);
CREATE POLICY staff_leaves_update_owner_pending_or_admin ON public.staff_leaves
FOR UPDATE TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (
    (staff_id = (SELECT auth.uid()) AND status = 'Pending')
    OR (SELECT private.is_admin())
  )
)
WITH CHECK (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (
    (staff_id = (SELECT auth.uid()) AND status = 'Pending')
    OR (SELECT private.is_admin())
  )
);

-- Location data is event-based, not continuous. Staff read own; admin can inspect team.
CREATE POLICY staff_locations_select_owner_or_admin ON public.staff_locations
FOR SELECT TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (staff_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
);
CREATE POLICY staff_locations_insert_owner ON public.staff_locations
FOR INSERT TO authenticated
WITH CHECK (
  staff_id = (SELECT auth.uid())
  AND (SELECT private.current_app_role()) IN ('worker'::public.app_role, 'admin'::public.app_role)
);

-- Workers need limited invoice context for collection capture; finance/admin manage mirrors.
-- Narrow this read scope further once hospital assignments are implemented.
CREATE POLICY invoices_select_staff ON public.invoices
FOR SELECT TO authenticated
USING ((SELECT private.current_app_role()) IS NOT NULL);
CREATE POLICY invoices_insert_finance_or_admin ON public.invoices
FOR INSERT TO authenticated
WITH CHECK (
  (SELECT private.is_accountant_or_admin())
  AND created_by = (SELECT auth.uid())
);
CREATE POLICY invoices_update_finance_or_admin ON public.invoices
FOR UPDATE TO authenticated
USING ((SELECT private.is_accountant_or_admin()))
WITH CHECK ((SELECT private.is_accountant_or_admin()));

-- Workers submit their own collections; accountant/admin can review all records.
CREATE POLICY collections_select_owner_or_finance ON public.collections
FOR SELECT TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (
    collected_by = (SELECT auth.uid())
    OR (SELECT private.is_accountant_or_admin())
  )
);
CREATE POLICY collections_insert_self ON public.collections
FOR INSERT TO authenticated
WITH CHECK (
  collected_by = (SELECT auth.uid())
  AND (SELECT private.current_app_role()) IN (
    'worker'::public.app_role,
    'accountant'::public.app_role,
    'admin'::public.app_role
  )
);
CREATE POLICY collections_update_finance_or_admin ON public.collections
FOR UPDATE TO authenticated
USING ((SELECT private.is_accountant_or_admin()))
WITH CHECK ((SELECT private.is_accountant_or_admin()));

-- Demo-kit custodian sees their own assets; admins manage inventory and custody.
CREATE POLICY demo_kits_select_owner_or_admin ON public.demo_kits
FOR SELECT TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (staff_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
);
CREATE POLICY demo_kits_insert_custodian_or_admin ON public.demo_kits
FOR INSERT TO authenticated
WITH CHECK (
  (staff_id = (SELECT auth.uid()) AND (SELECT private.current_app_role()) = 'worker'::public.app_role)
  OR ((SELECT private.is_admin()))
);
CREATE POLICY demo_kits_update_custodian_or_admin ON public.demo_kits
FOR UPDATE TO authenticated
USING (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (staff_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
)
WITH CHECK (
  (SELECT private.current_app_role()) IS NOT NULL
  AND (staff_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
);

-- No client-side insert/update/delete policy for the audit trail.
CREATE POLICY audit_events_select_admin_or_finance ON public.audit_events
FOR SELECT TO authenticated
USING (
  (SELECT private.is_admin())
  OR (
    (SELECT private.current_app_role()) = 'accountant'::public.app_role
    AND entity_table IN ('invoices', 'collections', 'daily_visit_logs')
  )
);

-- Lock down legacy helpers when upgrading an existing schema. A fresh install
-- may not contain these historical functions, so resolve them conditionally.
DO $$
DECLARE
  v_signature text;
BEGIN
  FOREACH v_signature IN ARRAY ARRAY[
    'public.has_role(uuid, public.app_role)',
    'public.handle_new_user()',
    'public.prevent_role_self_escalation()'
  ] LOOP
    IF to_regprocedure(v_signature) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', v_signature);
    END IF;
  END LOOP;
END
$$;

-- Keep trigger helper functions unavailable as direct RPCs.
REVOKE ALL ON FUNCTION private.guard_staff_profile_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_visit_log_write() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_collection_write() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_assigned_task_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_follow_up_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_demo_kit_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_staff_leave_update() FROM PUBLIC, anon, authenticated;

COMMIT;
