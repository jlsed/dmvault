-- Migration: Lock down privileged API functions (fix advisor lint 0029)
-- Applied to remote via Supabase MCP on 2026-07-28; file mirrors applied SQL.
-- All statements are idempotent so a later `supabase db push` re-apply is safe.
--
-- Previously both functions were SECURITY DEFINER with EXECUTE granted to
-- `authenticated`, meaning any signed-in user could:
--   * call admin_create_user_profile() to overwrite ANY user's profile,
--     including setting role = 'System Admin' (privilege escalation), and
--   * call log_failed_login() to pollute the audit trail with forged entries.
-- Both are now restricted to service_role (server-side use only).

-- ─── admin_create_user_profile ───────────────────────────────────────────────
-- SECURITY DEFINER is unnecessary here: service_role bypasses RLS and already
-- has INSERT/UPDATE on private.user_profiles. SECURITY INVOKER makes RLS the
-- safety net if EXECUTE is ever mistakenly granted to a user role again.
CREATE OR REPLACE FUNCTION api.admin_create_user_profile(
  p_user_id uuid,
  p_first_name text,
  p_middle_name text,
  p_last_name text,
  p_role text DEFAULT 'User'
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = private, public
AS $$
BEGIN
  UPDATE private.user_profiles
  SET first_name  = p_first_name,
      middle_name = p_middle_name,
      last_name   = p_last_name,
      role        = p_role
  WHERE user_id = p_user_id;

  -- If trigger hasn't fired yet (edge case), insert instead
  IF NOT FOUND THEN
    INSERT INTO private.user_profiles (user_id, first_name, middle_name, last_name, role, is_active)
    VALUES (p_user_id, p_first_name, p_middle_name, p_last_name, p_role, true);
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION api.admin_create_user_profile(uuid, text, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION api.admin_create_user_profile(uuid, text, text, text, text) TO service_role;

-- ─── log_failed_login ────────────────────────────────────────────────────────
-- Must remain SECURITY DEFINER: it resolves email -> user_id via auth.users,
-- which the service_role role cannot read. Hardened instead:
--   * search_path = '' with fully qualified identifiers (no search_path hijack)
--   * input length caps (email 254, IPv6 max 45) to bound log bloat
CREATE OR REPLACE FUNCTION api.log_failed_login(p_email text, p_ip_address text DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid;
  v_actor_name text;
  v_details text;
  v_email text := LEFT(p_email, 254);
  v_ip text := LEFT(p_ip_address, 45);
BEGIN
  -- Resolve email to user_id via auth.users + user_profiles
  SELECT up.user_id INTO v_actor_id
  FROM private.user_profiles up
  JOIN auth.users au ON au.id = up.user_id
  WHERE au.email = v_email
  LIMIT 1;

  IF v_actor_id IS NOT NULL THEN
    SELECT TRIM(
      COALESCE(LEFT(up.first_name, 1) || '. ', '') ||
      COALESCE(LEFT(up.middle_name, 1) || '. ', '') ||
      COALESCE(up.last_name, '')
    )
    INTO v_actor_name
    FROM private.user_profiles up
    WHERE up.user_id = v_actor_id;

    v_details := v_actor_name || ' Failed Login 5 times';
  ELSE
    v_details := 'Unknown Account tried to Login 5 times';
  END IF;

  INSERT INTO private.audit_logs (actor_id, details, severity_level, ip_address, event_type)
  VALUES (v_actor_id, v_details, 'warning', v_ip::inet, 'Failed Login');
END;
$$;

REVOKE ALL ON FUNCTION api.log_failed_login(text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION api.log_failed_login(text, text) TO service_role;
