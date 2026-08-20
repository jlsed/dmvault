-- Migration: Email OTP second factor (alternative login verification)
-- Adds an "Other way to verify" (email code) path that sits alongside the
-- mandatory TOTP factor. The SvelteKit server generates a 6-digit code and
-- stores only its SHA-256 hash; the DB never sees the plaintext code.
--
-- Security posture (mirrors `log_failed_login`):
--   * `private.email_otp_codes` lives behind RLS and is unreachable via PostgREST.
--   * Both RPCs are SECURITY INVOKER (run as service_role, which bypasses RLS) and
--     are granted to `service_role` exclusively; `authenticated`/`anon` get nothing.
--   * Codes are 5-minute, single-use, throttle issuance (60s) and cap at 5 attempts.

-- --- Table: one outstanding code per user at a time ---------------------------

CREATE TABLE IF NOT EXISTS private.email_otp_codes (
  id          uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     uuid        NOT NULL REFERENCES private.user_profiles(user_id) ON DELETE CASCADE,
  code_hash   text        NOT NULL,
  expires_at  timestamptz NOT NULL,
  attempts    integer     NOT NULL DEFAULT 0,
  consumed_at timestamptz,
  created_at  timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.email_otp_codes ENABLE ROW LEVEL SECURITY;

-- The RPCs run as service_role (SECURITY INVOKER); grant it the minimal table
-- privileges needed to issue + verify codes. authenticated/anon get nothing
-- (the deny-all RLS policy below is belt-and-suspenders).
GRANT SELECT, INSERT, UPDATE ON private.email_otp_codes TO service_role;

CREATE INDEX IF NOT EXISTS idx_email_otp_codes_user_created
  ON private.email_otp_codes (user_id, created_at DESC);

-- No direct client access: the table is reachable only through the
-- service_role-only RPCs below. An explicit deny-all policy keeps the
-- "policies on every table" invariant without ever permitting a row.
DROP POLICY IF EXISTS email_otp_codes_deny_all ON private.email_otp_codes;
CREATE POLICY email_otp_codes_deny_all ON private.email_otp_codes
  FOR ALL
  TO authenticated
  USING (false)
  WITH CHECK (false);

-- --- issue_email_otp ----------------------------------------------------------
-- Stores a fresh 64-hex SHA-256 hash with a 5-minute expiry. Invalidates any
-- prior outstanding code and refuses to issue more than once per 60 seconds.

CREATE OR REPLACE FUNCTION api.issue_email_otp(p_user_id uuid, p_code_hash text)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_recent bigint;
BEGIN
  SELECT count(*) INTO v_recent
  FROM private.email_otp_codes
  WHERE user_id = p_user_id
    AND created_at > now() - interval '60 seconds';

  IF v_recent > 0 THEN
    RAISE EXCEPTION 'EMAIL_OTP_RATE_LIMITED';
  END IF;

  UPDATE private.email_otp_codes
  SET consumed_at = now()
  WHERE user_id = p_user_id
    AND consumed_at IS NULL;

  INSERT INTO private.email_otp_codes (user_id, code_hash, expires_at)
  VALUES (p_user_id, LEFT(p_code_hash, 128), now() + interval '5 minutes');
END;
$$;

REVOKE ALL ON FUNCTION api.issue_email_otp(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.issue_email_otp(uuid, text) TO service_role;

-- --- verify_email_otp ---------------------------------------------------------
-- Compares the caller-supplied hash against the latest outstanding code. Each
-- call increments the attempt counter; the 5th failed attempt consumes the code.

CREATE OR REPLACE FUNCTION api.verify_email_otp(p_user_id uuid, p_code_hash text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_id uuid;
  v_attempts integer;
BEGIN
  SELECT id, attempts
    INTO v_id, v_attempts
  FROM private.email_otp_codes
  WHERE user_id = p_user_id
    AND consumed_at IS NULL
    AND expires_at > now()
  ORDER BY created_at DESC
  LIMIT 1;

  IF v_id IS NULL THEN
    RETURN false;
  END IF;

  UPDATE private.email_otp_codes
  SET attempts = attempts + 1
  WHERE id = v_id;

  IF (SELECT code_hash FROM private.email_otp_codes WHERE id = v_id) = LEFT(p_code_hash, 128) THEN
    UPDATE private.email_otp_codes
    SET consumed_at = now()
    WHERE user_id = p_user_id
      AND consumed_at IS NULL;
    RETURN true;
  END IF;

  IF v_attempts + 1 >= 5 THEN
    UPDATE private.email_otp_codes
    SET consumed_at = now()
    WHERE id = v_id;
  END IF;

  RETURN false;
END;
$$;

REVOKE ALL ON FUNCTION api.verify_email_otp(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.verify_email_otp(uuid, text) TO service_role;