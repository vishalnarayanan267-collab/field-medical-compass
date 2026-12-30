-- Keep the privileged implementation in the non-exposed private schema.
-- The public RPC is only an invoker wrapper and remains restricted to signed-in users.
BEGIN;

CREATE OR REPLACE FUNCTION private.claim_lifecare_admin_access()
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_email text;
  v_email_confirmed_at timestamptz;
  v_staff_name text;
BEGIN
  IF v_user_id IS NULL THEN
    RETURN false;
  END IF;

  SELECT lower(u.email), u.email_confirmed_at
    INTO v_email, v_email_confirmed_at
  FROM auth.users AS u
  WHERE u.id = v_user_id;

  IF v_email_confirmed_at IS NULL
     OR v_email NOT IN (
       'lifecaremedicalmdu@gmail.com',
       'vishalnarayanan267@gmail.com'
     ) THEN
    RETURN false;
  END IF;

  v_staff_name := CASE v_email
    WHEN 'lifecaremedicalmdu@gmail.com' THEN 'LifeCare Owner'
    WHEN 'vishalnarayanan267@gmail.com' THEN 'Technical Admin'
  END;

  INSERT INTO public.staff_profiles (id, staff_name, role, is_active)
  VALUES (v_user_id, v_staff_name, 'admin'::public.app_role, true)
  ON CONFLICT (id) DO UPDATE
    SET staff_name = EXCLUDED.staff_name,
        role = 'admin'::public.app_role,
        is_active = true;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION private.claim_lifecare_admin_access() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.claim_lifecare_admin_access() TO authenticated;

CREATE OR REPLACE FUNCTION public.claim_lifecare_admin_access()
RETURNS boolean
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.claim_lifecare_admin_access();
$$;

REVOKE ALL ON FUNCTION public.claim_lifecare_admin_access() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_lifecare_admin_access() TO authenticated;

COMMIT;
