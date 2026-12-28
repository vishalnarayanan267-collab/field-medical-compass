#!/usr/bin/env bash
set -euo pipefail

: "${PGHOST:=127.0.0.1}"
: "${PGPORT:=5432}"
: "${PGUSER:=postgres}"
: "${PGDATABASE:=postgres}"
: "${PGPASSWORD:=postgres}"
export PGPASSWORD

psql -v ON_ERROR_STOP=1 <<'SQL'
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    CREATE ROLE service_role NOLOGIN BYPASSRLS;
  END IF;
END
$$;

CREATE SCHEMA IF NOT EXISTS auth;
CREATE TABLE IF NOT EXISTS auth.users (
  id uuid PRIMARY KEY,
  email text UNIQUE,
  raw_user_meta_data jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql
STABLE
AS $$
  SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
GRANT USAGE ON SCHEMA auth TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION auth.uid() TO anon, authenticated, service_role;
SQL

for migration in supabase/migrations/*.sql; do
  echo "Applying ${migration}"
  psql -v ON_ERROR_STOP=1 -f "${migration}"
done

psql -v ON_ERROR_STOP=1 <<'SQL'
DO $$
DECLARE
  v_missing text;
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_enum e
    JOIN pg_type t ON t.oid = e.enumtypid
    JOIN pg_namespace n ON n.oid = t.typnamespace
    WHERE n.nspname = 'public' AND t.typname = 'app_role' AND e.enumlabel = 'accountant'
  ) THEN
    RAISE EXCEPTION 'accountant role missing from public.app_role';
  END IF;

  SELECT string_agg(required.table_name, ', ')
  INTO v_missing
  FROM (VALUES
    ('h_master'), ('h_contacts'), ('staff_profiles'), ('daily_visit_logs'),
    ('assigned_tasks'), ('follow_ups'), ('weekly_plans'), ('staff_leaves'),
    ('staff_locations'), ('invoices'), ('collections'), ('demo_kits'), ('audit_events')
  ) AS required(table_name)
  LEFT JOIN pg_class c ON c.relname = required.table_name
  LEFT JOIN pg_namespace n ON n.oid = c.relnamespace AND n.nspname = 'public'
  WHERE c.oid IS NULL OR c.relrowsecurity IS DISTINCT FROM true;

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'RLS is missing or disabled for: %', v_missing;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'collections'
      AND policyname = 'collections_update_finance_or_admin'
  ) THEN
    RAISE EXCEPTION 'Expected collections update policy is missing';
  END IF;
END
$$;

INSERT INTO auth.users (id, email, raw_user_meta_data)
VALUES ('00000000-0000-0000-0000-000000000101', 'worker@example.invalid', '{"staff_name":"CI Worker"}')
ON CONFLICT (id) DO NOTHING;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.staff_profiles
    WHERE id = '00000000-0000-0000-0000-000000000101'
      AND role = 'worker'::public.app_role
      AND is_active = false
  ) THEN
    RAISE EXCEPTION 'New staff profile was not provisioned as inactive worker';
  END IF;
END
$$;
SQL


psql -v ON_ERROR_STOP=1 <<'SQL'
-- Verify the RLS boundary for an inactive newly provisioned user.
INSERT INTO auth.users (id, email, raw_user_meta_data)
VALUES ('00000000-0000-0000-0000-000000000102', 'inactive@example.invalid', '{"staff_name":"Inactive User"}')
ON CONFLICT (id) DO NOTHING;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000102', false);
DO $$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.h_master;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Inactive staff can read hospital records';
  END IF;
END
$$;
RESET ROLE;

-- Create two active workers and one admin for ownership and role-escalation tests.
INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
 ('00000000-0000-0000-0000-000000000103', 'worker-a@example.invalid', '{"staff_name":"Worker A"}'),
 ('00000000-0000-0000-0000-000000000104', 'worker-b@example.invalid', '{"staff_name":"Worker B"}'),
 ('00000000-0000-0000-0000-000000000105', 'admin@example.invalid', '{"staff_name":"CI Admin"}')
ON CONFLICT (id) DO NOTHING;
UPDATE public.staff_profiles SET is_active = true WHERE id IN (
 '00000000-0000-0000-0000-000000000103',
 '00000000-0000-0000-0000-000000000104',
 '00000000-0000-0000-0000-000000000105'
);
UPDATE public.staff_profiles SET role = 'admin'::public.app_role
WHERE id = '00000000-0000-0000-0000-000000000105';

INSERT INTO public.h_master (id, h_name, branch_area, city)
VALUES ('00000000-0000-0000-0000-000000000201', 'CI Hospital', 'Central', 'Madurai')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.daily_visit_logs (id, staff_id, h_id, purpose, outcome_notes, visit_date)
VALUES ('00000000-0000-0000-0000-000000000202',
 '00000000-0000-0000-0000-000000000104',
 '00000000-0000-0000-0000-000000000201',
 'Relationship Building', 'Private worker visit', CURRENT_DATE)
ON CONFLICT (id) DO NOTHING;

-- Worker A can see shared hospital directory, but not Worker B's visit.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000103', false);
DO $$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.h_master WHERE id = '00000000-0000-0000-0000-000000000201';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Active worker cannot read shared hospital directory'; END IF;
  SELECT count(*) INTO v_count FROM public.daily_visit_logs WHERE id = '00000000-0000-0000-0000-000000000202';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Worker can read another worker visit'; END IF;
END
$$;
RESET ROLE;

-- A worker cannot elevate their own role or activate their own account.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000103', false);
DO $$
BEGIN
  BEGIN
    UPDATE public.staff_profiles SET role = 'admin'::public.app_role
    WHERE id = '00000000-0000-0000-0000-000000000103';
    RAISE EXCEPTION 'Worker role self-escalation unexpectedly succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'Worker role self-escalation unexpectedly succeeded' THEN RAISE; END IF;
  END;
  BEGIN
    UPDATE public.staff_profiles SET is_active = false
    WHERE id = '00000000-0000-0000-0000-000000000103';
    RAISE EXCEPTION 'Worker self-deactivation unexpectedly succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'Worker self-deactivation unexpectedly succeeded' THEN RAISE; END IF;
  END;
END
$$;
RESET ROLE;

SQL

echo "Database migration smoke checks passed."
