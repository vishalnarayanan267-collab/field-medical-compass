-- FieldReach Connect baseline schema.
-- Creates the application tables required by the security-hardening migration.
-- This migration is intended for a fresh, isolated FieldReach Supabase project.

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace WHERE n.nspname='public' AND t.typname='app_role') THEN
    CREATE TYPE public.app_role AS ENUM ('admin', 'worker');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace WHERE n.nspname='public' AND t.typname='visit_purpose') THEN
    CREATE TYPE public.visit_purpose AS ENUM ('Product Demo', 'New Order Taking', 'Payment Collection', 'Relationship Building');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace WHERE n.nspname='public' AND t.typname='leave_duration') THEN
    CREATE TYPE public.leave_duration AS ENUM ('Full Day', 'Half Day', 'Hourly');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace WHERE n.nspname='public' AND t.typname='leave_status') THEN
    CREATE TYPE public.leave_status AS ENUM ('Pending', 'Approved', 'Rejected');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace WHERE n.nspname='public' AND t.typname='leave_type') THEN
    CREATE TYPE public.leave_type AS ENUM ('Sick Leave', 'Personal Work Leave', 'Mid-Day Offsite');
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.staff_profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  staff_name text NOT NULL,
  role public.app_role NOT NULL DEFAULT 'worker',
  created_at timestamptz NOT NULL DEFAULT now(),
  is_active boolean NOT NULL DEFAULT true
);

CREATE TABLE IF NOT EXISTS public.h_master (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  h_name text NOT NULL,
  branch_area text NOT NULL,
  city text NOT NULL,
  product_category text,
  purchase_status text NOT NULL DEFAULT 'Unknown',
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.h_contacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  h_id uuid NOT NULL REFERENCES public.h_master(id) ON DELETE CASCADE,
  contact_name text NOT NULL,
  salutation text NOT NULL DEFAULT '',
  posting_designation text NOT NULL,
  phone_number text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.daily_visit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  staff_id uuid NOT NULL REFERENCES public.staff_profiles(id),
  h_id uuid NOT NULL REFERENCES public.h_master(id),
  contact_met_id uuid REFERENCES public.h_contacts(id) ON DELETE SET NULL,
  purpose public.visit_purpose NOT NULL,
  outcome_notes text NOT NULL,
  product_notes text,
  date date NOT NULL DEFAULT CURRENT_DATE,
  visit_date date NOT NULL DEFAULT CURRENT_DATE,
  travel_expense numeric(12,2) NOT NULL DEFAULT 0 CHECK (travel_expense >= 0),
  food_expense numeric(12,2) NOT NULL DEFAULT 0 CHECK (food_expense >= 0),
  lodge_expense numeric(12,2) NOT NULL DEFAULT 0 CHECK (lodge_expense >= 0),
  expense_amount numeric(12,2) NOT NULL DEFAULT 0 CHECK (expense_amount >= 0),
  expense_category text,
  expense_custom_reason text,
  expense_remarks text,
  expense_verified boolean NOT NULL DEFAULT false,
  expense_verified_by uuid REFERENCES public.staff_profiles(id) ON DELETE SET NULL,
  expense_verified_at timestamptz,
  latitude double precision,
  longitude double precision,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.assigned_tasks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  worker_id uuid NOT NULL REFERENCES public.staff_profiles(id),
  assigned_by uuid NOT NULL REFERENCES public.staff_profiles(id),
  h_id uuid NOT NULL REFERENCES public.h_master(id),
  scheduled_date date NOT NULL,
  task_notes text NOT NULL,
  status text NOT NULL DEFAULT 'Pending',
  completed_at timestamptz,
  latitude double precision,
  longitude double precision,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.follow_ups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  staff_id uuid NOT NULL REFERENCES public.staff_profiles(id),
  h_id uuid NOT NULL REFERENCES public.h_master(id),
  contact_id uuid REFERENCES public.h_contacts(id) ON DELETE SET NULL,
  visit_log_id uuid REFERENCES public.daily_visit_logs(id) ON DELETE SET NULL,
  action_type text NOT NULL,
  due_date date NOT NULL,
  notes text,
  status text NOT NULL DEFAULT 'Pending',
  completed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.weekly_plans (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  worker_id uuid NOT NULL REFERENCES public.staff_profiles(id),
  created_by uuid REFERENCES public.staff_profiles(id) ON DELETE SET NULL,
  week_start date NOT NULL,
  goal_notes text NOT NULL,
  route_plan text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT weekly_plans_worker_week_unique UNIQUE (worker_id, week_start)
);

CREATE TABLE IF NOT EXISTS public.staff_leaves (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  staff_id uuid NOT NULL REFERENCES public.staff_profiles(id),
  leave_type public.leave_type NOT NULL,
  duration_type public.leave_duration NOT NULL,
  hours_needed numeric(5,2),
  start_date date NOT NULL,
  end_date date NOT NULL,
  reason_notes text NOT NULL,
  status public.leave_status NOT NULL DEFAULT 'Pending',
  reviewed_by uuid REFERENCES public.staff_profiles(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT staff_leaves_date_order CHECK (end_date >= start_date),
  CONSTRAINT staff_leaves_hours_positive CHECK (hours_needed IS NULL OR hours_needed > 0)
);

CREATE TABLE IF NOT EXISTS public.staff_locations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  staff_id uuid NOT NULL REFERENCES public.staff_profiles(id),
  latitude double precision NOT NULL,
  longitude double precision NOT NULL,
  accuracy double precision,
  source text NOT NULL,
  related_id uuid,
  captured_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.invoices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  h_id uuid NOT NULL REFERENCES public.h_master(id),
  invoice_number text NOT NULL,
  amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (amount >= 0),
  issued_date date NOT NULL DEFAULT CURRENT_DATE,
  due_date date,
  status text NOT NULL DEFAULT 'Unpaid',
  notes text,
  created_by uuid REFERENCES public.staff_profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT invoices_due_date_order CHECK (due_date IS NULL OR due_date >= issued_date)
);

CREATE TABLE IF NOT EXISTS public.collections (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_id uuid NOT NULL REFERENCES public.invoices(id),
  amount numeric(14,2) NOT NULL CHECK (amount > 0),
  collected_date date NOT NULL DEFAULT CURRENT_DATE,
  method text,
  reference_note text,
  collected_by uuid REFERENCES public.staff_profiles(id) ON DELETE SET NULL,
  verified boolean NOT NULL DEFAULT false,
  verified_by uuid REFERENCES public.staff_profiles(id) ON DELETE SET NULL,
  verified_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.demo_kits (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  h_id uuid NOT NULL REFERENCES public.h_master(id),
  staff_id uuid NOT NULL REFERENCES public.staff_profiles(id),
  contact_id uuid REFERENCES public.h_contacts(id) ON DELETE SET NULL,
  visit_log_id uuid REFERENCES public.daily_visit_logs(id) ON DELETE SET NULL,
  kit_name text NOT NULL,
  serial_number text,
  checked_out_date date NOT NULL DEFAULT CURRENT_DATE,
  due_date date NOT NULL,
  returned_at timestamptz,
  status text NOT NULL DEFAULT 'Checked Out',
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT demo_kits_due_date_order CHECK (due_date >= checked_out_date)
);

CREATE INDEX IF NOT EXISTS h_contacts_h_id_idx ON public.h_contacts(h_id);
CREATE INDEX IF NOT EXISTS daily_visit_logs_staff_date_idx ON public.daily_visit_logs(staff_id, visit_date DESC);
CREATE INDEX IF NOT EXISTS daily_visit_logs_hospital_date_idx ON public.daily_visit_logs(h_id, visit_date DESC);
CREATE INDEX IF NOT EXISTS assigned_tasks_worker_date_idx ON public.assigned_tasks(worker_id, scheduled_date DESC);
CREATE INDEX IF NOT EXISTS follow_ups_staff_due_idx ON public.follow_ups(staff_id, due_date, status);
CREATE INDEX IF NOT EXISTS staff_leaves_staff_date_idx ON public.staff_leaves(staff_id, start_date DESC);
CREATE INDEX IF NOT EXISTS staff_locations_staff_captured_idx ON public.staff_locations(staff_id, captured_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS invoices_invoice_number_unique ON public.invoices(invoice_number);
CREATE INDEX IF NOT EXISTS invoices_hospital_issued_idx ON public.invoices(h_id, issued_date DESC);
CREATE INDEX IF NOT EXISTS collections_invoice_date_idx ON public.collections(invoice_id, collected_date DESC);
CREATE INDEX IF NOT EXISTS demo_kits_staff_status_idx ON public.demo_kits(staff_id, status);

-- RLS is enabled here; the following security migration installs scoped policies.
ALTER TABLE public.staff_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.h_master ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.h_contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.daily_visit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.assigned_tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.follow_ups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.weekly_plans ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff_leaves ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.collections ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.demo_kits ENABLE ROW LEVEL SECURITY;

-- The security migration replaces these starter policies with role-scoped policies.
CREATE POLICY staff_profiles_select_self_or_admin ON public.staff_profiles
FOR SELECT TO authenticated USING (id = (SELECT auth.uid()));
CREATE POLICY h_master_select_authenticated ON public.h_master
FOR SELECT TO authenticated USING (true);
CREATE POLICY h_contacts_select_authenticated ON public.h_contacts
FOR SELECT TO authenticated USING (true);

COMMIT;
