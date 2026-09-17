-- Migration: Root account bootstrap — service-role-only write path (RC-4).
--
-- Delivers the DB half of RC-4 (I7 inert guard): the one-time handover runbook
-- (scripts/bootstrap-root.mjs) must create the singleton `private.root_accounts`
-- marker WITHOUT exposing that table to the Data API. `private` is unreachable
-- via PostgREST by design, and a plain `api` view would break D7 (Root
-- invisibility) by letting staff read the marker. So the marker write is a
-- service-role-only RPC pair:
--
--   * api.is_root_bootstrapped()  — inert-guard read (marker exists = Root live).
--   * api.bootstrap_root(...)     — atomic count guard + marker INSERT + the
--                                   `Root Bootstrap` / `Root Bootstrap Attempt
--                                   Blocked` audit entries (NULL actor).
--
-- The SECURITY DEFINER impl bodies write `private.root_accounts` and
-- `private.audit_logs` directly (postgres owns both tables, bypassing RLS);
-- the `api` wrappers are SECURITY INVOKER and granted to service_role ONLY
-- (REVOKE from PUBLIC / anon / authenticated), so no signed-in staff can
-- observe or invoke the bootstrap path (D7 preserved).

-- ─── 1. Inert read guard (impl) ──────────────────────────────────────────────

CREATE FUNCTION private.is_root_bootstrapped_impl()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (SELECT 1 FROM private.root_accounts);
$$;

REVOKE ALL ON FUNCTION private.is_root_bootstrapped_impl() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.is_root_bootstrapped_impl() TO service_role;

-- ─── 2. Atomic bootstrap (impl) — count guard + marker INSERT + audit ────────

CREATE FUNCTION private.bootstrap_root_impl(p_user_id uuid, p_email text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  -- I7: inert bootstrap — a second run is refused and audited, never replayed.
  -- The singleton index would reject the INSERT anyway; this gives a clean,
  -- audited refusal instead of a raw unique-violation.
  IF EXISTS (SELECT 1 FROM private.root_accounts) THEN
    INSERT INTO private.audit_logs (actor_id, details, severity_level, event_type)
    VALUES (
      NULL,
      'Root bootstrap attempt blocked: a Root account already exists (email ' || COALESCE(p_email, 'unknown') || ').',
      'warning',
      'Root Bootstrap Attempt Blocked'
    );
    RETURN false;
  END IF;

  INSERT INTO private.root_accounts (user_id) VALUES (p_user_id);

  INSERT INTO private.audit_logs (actor_id, details, severity_level, event_type)
  VALUES (
    NULL,
    'Root account bootstrapped (email ' || COALESCE(p_email, 'unknown') || '). Credentials and TOTP are set by Root via the normal invite/setup flows.',
    'danger',
    'Root Bootstrap'
  );

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION private.bootstrap_root_impl(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.bootstrap_root_impl(uuid, text) TO service_role;

-- ─── 3. API wrappers (service_role only) ─────────────────────────────────────

CREATE FUNCTION api.is_root_bootstrapped()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = private, public
AS $$
  SELECT private.is_root_bootstrapped_impl();
$$;

REVOKE ALL ON FUNCTION api.is_root_bootstrapped() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION api.is_root_bootstrapped() TO service_role;

CREATE FUNCTION api.bootstrap_root(p_user_id uuid, p_email text)
RETURNS boolean
LANGUAGE sql
SECURITY INVOKER
SET search_path = private, public
AS $$
  SELECT private.bootstrap_root_impl(p_user_id, p_email);
$$;

REVOKE ALL ON FUNCTION api.bootstrap_root(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION api.bootstrap_root(uuid, text) TO service_role;
