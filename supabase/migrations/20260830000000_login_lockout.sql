-- =============================================================================
-- Login Lockout & Audit Hardening
-- Replaces the in-memory Map + simple log_failed_login with:
--   1. DB-persisted attempt tracking (survives restarts / multi-instance)
--   2. Escalating lockout: 1m → 5m → 15m → 60m → 24h (never permanent)
--   3. Rolling 15-minute window (idle reset)
--   4. Enumeration-safe: known-account threshold = 5, unknown = 3
--   5. Audit-log write happens inside process_failed_login at threshold
--   6. Successful login clears all attempts via reset_login_attempts
-- =============================================================================

-- 1. ─── login_attempts table ──────────────────────────────────────────────────

CREATE TABLE private.login_attempts (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email           text NOT NULL,
  ip_address      inet,
  is_known        boolean,                    -- NULL=unresolved, TRUE=exists in auth.users
  attempted_at    timestamptz NOT NULL DEFAULT now(),
  locked_until    timestamptz,                -- NULL = not locked
  lockout_tier    int NOT NULL DEFAULT 0      -- 0=no lockout, 1-5 escalation
);

CREATE INDEX idx_login_attempts_email_time
  ON private.login_attempts(email, attempted_at DESC);

ALTER TABLE private.login_attempts ENABLE ROW LEVEL SECURITY;

-- Deny-all RLS: accessed only via SECURITY INVOKER RPCs with service_role
CREATE POLICY login_attempts_deny_all ON private.login_attempts
  FOR ALL TO authenticated, anon
  USING (false);

GRANT SELECT, INSERT, UPDATE, DELETE ON private.login_attempts TO service_role;
-- 2. ─── pre_check_login_lockout ──────────────────────────────────────────────
-- Lightweight read: returns lockout status with NO side effects.
-- Called BEFORE signInWithPassword to avoid hammering Supabase Auth.

CREATE FUNCTION api.pre_check_login_lockout(p_email text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_locked boolean := false;
  v_locked_until timestamptz;
  v_lockout_tier int;
BEGIN
  SELECT la.locked_until, la.lockout_tier
  INTO v_locked_until, v_lockout_tier
  FROM private.login_attempts la
  WHERE la.email = p_email
    AND la.locked_until > now()
  ORDER BY la.locked_until DESC
  LIMIT 1;

  v_locked := v_locked_until IS NOT NULL;

  RETURN jsonb_build_object(
    'locked', v_locked,
    'locked_until', v_locked_until,
    'lockout_tier', COALESCE(v_lockout_tier, 0)
  );
END;
$$;

REVOKE ALL ON FUNCTION api.pre_check_login_lockout(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION api.pre_check_login_lockout(text) TO service_role;
-- 3. ─── process_failed_login ─────────────────────────────────────────────────
-- Called AFTER a failed signInWithPassword.
--  - Inserts a row into private.login_attempts
--  - Checks if account exists in auth.users → sets is_known
--  - Counts recent (15-min window) attempts per email
--  - If threshold reached (5 known / 3 unknown), applies escalating lockout
--    and writes to private.audit_logs
--  - Returns JSON with full status

CREATE FUNCTION api.process_failed_login(p_email text, p_ip_address text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_count int;
  v_is_locked boolean := false;
  v_locked_until timestamptz;
  v_lockout_tier int := 0;
  v_is_known boolean := false;
  v_actor_id uuid;
  v_actor_name text;
  v_details text;
  v_threshold int;
  v_email text := LEFT(p_email, 254);
  v_ip inet;
BEGIN
  -- Parse IP safely (invalid input → NULL)
  BEGIN
    IF p_ip_address IS NOT NULL AND p_ip_address <> '' THEN
      v_ip := LEFT(p_ip_address, 45)::inet;
    END IF;
  EXCEPTION WHEN OTHERS THEN
    v_ip := NULL;
  END;

  -- Check if account exists in auth.users (used ONLY internally, never exposed)
  SELECT au.id INTO v_actor_id
  FROM auth.users au
  WHERE au.email = v_email
  LIMIT 1;

  v_is_known := v_actor_id IS NOT NULL;
  v_threshold := CASE WHEN v_is_known THEN 5 ELSE 3 END;

  -- Insert this failed attempt
  INSERT INTO private.login_attempts (email, ip_address, is_known)
  VALUES (v_email, v_ip, v_is_known);

  -- Count attempts in the rolling 15-minute window (exclude locked-out rows)
  SELECT count(*) INTO v_count
  FROM private.login_attempts la
  WHERE la.email = v_email
    AND la.attempted_at > now() - interval '15 minutes'
    AND (la.locked_until IS NULL OR la.locked_until <= now());

  -- Check if threshold is reached
  IF v_count >= v_threshold THEN
    -- Determine escalation tier from previous lockouts
    SELECT COALESCE(MAX(la.lockout_tier), 0) + 1 INTO v_lockout_tier
    FROM private.login_attempts la
    WHERE la.email = v_email
      AND la.locked_until IS NOT NULL;

    IF v_lockout_tier > 5 THEN
      v_lockout_tier := 5;
    END IF;

    -- Escalating durations: 1m → 5m → 15m → 60m → 24h
    v_locked_until := CASE v_lockout_tier
      WHEN 1 THEN now() + interval '1 minute'
      WHEN 2 THEN now() + interval '5 minutes'
      WHEN 3 THEN now() + interval '15 minutes'
      WHEN 4 THEN now() + interval '60 minutes'
      WHEN 5 THEN now() + interval '24 hours'
    END;

    v_is_locked := true;

    -- Stamp the most recent attempt row with lockout metadata
    UPDATE private.login_attempts la
    SET locked_until = v_locked_until, lockout_tier = v_lockout_tier
    WHERE la.id = (
      SELECT la2.id FROM private.login_attempts la2
      WHERE la2.email = v_email
      ORDER BY la2.attempted_at DESC
      LIMIT 1
    );

    -- ── Build audit log entry ─────────────────────────────────────────────
    IF v_is_known THEN
      SELECT TRIM(
        COALESCE(LEFT(up.first_name, 1) || '. ', '') ||
        COALESCE(LEFT(up.middle_name, 1) || '. ', '') ||
        COALESCE(up.last_name, '')
      )
      INTO v_actor_name
      FROM private.user_profiles up
      WHERE up.user_id = v_actor_id;

      v_details := v_actor_name || ' Failed Login '
        || v_threshold || ' times (tier ' || v_lockout_tier || ')';
    ELSE
      v_details := 'Unknown Account tried to Login '
        || v_threshold || ' times';
    END IF;

    INSERT INTO private.audit_logs (actor_id, details, severity_level, ip_address, event_type)
    VALUES (v_actor_id, v_details, 'warning', v_ip, 'Failed Login');
  END IF;

  RETURN jsonb_build_object(
    'locked', v_is_locked,
    'is_known', v_is_known,
    'attempt_count', v_count,
    'lockout_tier', v_lockout_tier,
    'locked_until', v_locked_until
  );
END;
$$;

REVOKE ALL ON FUNCTION api.process_failed_login(text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION api.process_failed_login(text, text) TO service_role;

-- 4. ─── reset_login_attempts ─────────────────────────────────────────────────
-- Called on successful login. Clears ALL attempt history and lockout state.

CREATE FUNCTION api.reset_login_attempts(p_email text)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  DELETE FROM private.login_attempts WHERE email = p_email;
END;
$$;

REVOKE ALL ON FUNCTION api.reset_login_attempts(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION api.reset_login_attempts(text) TO service_role;

-- 5. ─── Drop old log_failed_login (replaced by process_failed_login) ──────────
DROP FUNCTION IF EXISTS api.log_failed_login(text, text);