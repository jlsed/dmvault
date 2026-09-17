-- Migration: Root account foundation — System Admin immunity + Root marker.
--
-- Delivers RC-1 (D9/I10): nobody below Root can demote, archive, or delete a
-- System Admin, plus the `private.root_accounts` marker the Root exception
-- needs. Root itself is bootstrapped in RC-4; until then the immunity rule
-- means NO ONE can demote/archive/delete a System Admin (promotion to System
-- Admin is unchanged).
--
-- Design notes (see memory-bank/rootAccount.md):
--   * The marker is a singleton (partial unique index on a constant) so a
--     second row is impossible for ANY writer, service_role included.
--   * RLS SELECT is self-only (`user_id = auth.uid()`), doubling as the
--     server-side is-root oracle ("row exists => caller is Root").
--   * No INSERT/UPDATE/DELETE policies for `authenticated` — the marker is
--     written only by the RC-4 bootstrap runbook via service_role.
--   * System Admin immunity triggers exempt service_role / GoTrue contexts
--     (auth.uid() is NULL) because they cannot be distinguished server-side;
--     the hard-delete guard lives in the app action instead.

-- ─── 1. Root marker table ────────────────────────────────────────────────────

CREATE TABLE private.root_accounts (
  user_id    uuid        PRIMARY KEY REFERENCES private.user_profiles(user_id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.root_accounts ENABLE ROW LEVEL SECURITY;

-- Singleton guard: a second insert is impossible for ANY writer.
CREATE UNIQUE INDEX root_accounts_singleton ON private.root_accounts ((true));

-- Self-only SELECT doubles as the is-root oracle. No write policies: the
-- marker is immutable to app callers and set only by the runbook (service_role).
CREATE POLICY "root_accounts_select" ON private.root_accounts
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()));

-- Table-level grant so api.is_root() (SECURITY INVOKER) can run the self-only
-- SELECT on the caller's behalf; RLS still constrains it to the caller's row.
GRANT SELECT ON TABLE private.root_accounts TO authenticated;

-- ─── 2. is-root oracle RPC ───────────────────────────────────────────────────
-- True only for the signed-in Root (RLS self-only). Fail-closed for
-- service_role / a missing JWT (auth.uid() is NULL there).

CREATE FUNCTION api.is_root()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = private, public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM private.root_accounts
    WHERE user_id = (SELECT auth.uid())
  );
$$;

REVOKE ALL ON FUNCTION api.is_root() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.is_root() TO authenticated, service_role;

-- ─── 3. Governance guard triggers ────────────────────────────────────────────
-- Root immutability: the Root row itself can never be demoted or archived,
-- and the marker row can never be deleted.
-- System Admin immunity: an authenticated non-Root session can never demote,
-- archive, or delete a System Admin.

-- Does the current session belong to Root?
CREATE FUNCTION private.is_current_session_root()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM private.root_accounts
    WHERE user_id = (SELECT auth.uid())
  );
$$;

REVOKE ALL ON FUNCTION private.is_current_session_root() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.is_current_session_root() TO authenticated;

-- BEFORE UPDATE: reject demote/archive of the Root row (any caller), and
-- demote/archive of a System Admin by an authenticated non-Root session.
CREATE FUNCTION private.guard_user_governance()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_demote  boolean := (OLD.role = 'System Admin' AND NEW.role <> 'System Admin');
  v_archive boolean := (OLD.is_active = true AND NEW.is_active = false);
BEGIN
  -- Root row is immutable: never demote or archive the Root account.
  IF EXISTS (SELECT 1 FROM private.root_accounts WHERE user_id = NEW.user_id) THEN
    IF v_demote OR v_archive THEN
      RAISE EXCEPTION 'The Root account cannot be demoted or archived.';
    END IF;
  END IF;

  -- System Admin immunity: only Root may demote/archive a System Admin.
  IF OLD.role = 'System Admin' AND (v_demote OR v_archive) THEN
    IF (SELECT auth.uid()) IS NOT NULL
       AND NOT private.is_current_session_root() THEN
      RAISE EXCEPTION 'Only the Root account can demote or archive a System Admin.';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.guard_user_governance() FROM PUBLIC, anon;

CREATE TRIGGER user_profiles_guard_governance
  BEFORE UPDATE ON private.user_profiles
  FOR EACH ROW
  EXECUTE FUNCTION private.guard_user_governance();

-- BEFORE DELETE: reject deleting a System Admin profile by an authenticated
-- non-Root session. (Authenticated callers have no DELETE policy on
-- user_profiles today; this is defense-in-depth for any future delete path
-- that is not the GoTrue service-role cascade, where auth.uid() is NULL.)
CREATE FUNCTION private.guard_system_admin_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF OLD.role = 'System Admin' THEN
    IF (SELECT auth.uid()) IS NOT NULL
       AND NOT private.is_current_session_root() THEN
      RAISE EXCEPTION 'Only the Root account can delete a System Admin.';
    END IF;
  END IF;
  RETURN OLD;
END;
$$;

REVOKE ALL ON FUNCTION private.guard_system_admin_delete() FROM PUBLIC, anon;

CREATE TRIGGER user_profiles_guard_system_admin_delete
  BEFORE DELETE ON private.user_profiles
  FOR EACH ROW
  EXECUTE FUNCTION private.guard_system_admin_delete();

-- BEFORE DELETE on the marker itself: the Root marker row is immutable.
CREATE FUNCTION private.guard_root_account_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'The Root account marker cannot be deleted.';
END;
$$;

REVOKE ALL ON FUNCTION private.guard_root_account_delete() FROM PUBLIC, anon;

CREATE TRIGGER root_accounts_guard_delete
  BEFORE DELETE ON private.root_accounts
  FOR EACH ROW
  EXECUTE FUNCTION private.guard_root_account_delete();
