-- Ensure clean installs have the accountant role before the security migration references it.
-- Keep this in its own migration because PostgreSQL enum values cannot be used
-- until the transaction that adds them has committed.
ALTER TYPE public.app_role ADD VALUE IF NOT EXISTS 'accountant';
