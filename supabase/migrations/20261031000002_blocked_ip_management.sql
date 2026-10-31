-- Migration: Blocked-IP management page (unblock path + security permissions)
-- Applied 2026-10-31
--
-- Adds the management surface for the existing app-layer IP denylist
-- (`private.blocked_ips`, created by 20261031000001_ip_blocking.sql):
--
--   1. `security.view` + `security.ip_unban` permission seeds (Security
--      category; no role grants — System Admin resolves every key through the
--      has_permission bypass, and admins can grant them per role/user).
--   2. `api.list_blocked_ips()` — the page read surface. Unlike the
--      `api.blocked_ips` view (scoped to `security.ip_block` for the audit-log
--      badge), this DEFINER impl is gated on `security.view` and resolves the
--      blocker's display name so the page never needs `users.view`.
--   3. `api.unblock_ip()` — the write path. Deletes one block by id and writes
--      an `Unblocked IP Address` audit entry atomically. Gated on
--      `security.ip_unban`.
--   4. `private.block_ip_impl` is re-created only to rename its audit event
--      from `Banned IP Address` to `Blocked IP Address`. Historical audit rows
--      are append-only and remain untouched.
--
-- Pattern: private.<fn>_impl() SECURITY DEFINER (explicit has_permission
-- guard, pinned search_path) + api.<fn>() SECURITY INVOKER wrapper — keeps
-- Supabase Security Advisor lint 0029 at zero.

-- ─────────────────────────────────────────────────────────────────────────────
-- 1. Permission catalog
-- ─────────────────────────────────────────────────────────────────────────────

INSERT INTO private.permissions (key, label, description, category, sort_order)
VALUES
  (
    'security.view',
    'View Security',
    'Access the Security page and view blocked IP addresses.',
    'Security',
    1198
  ),
  (
    'security.ip_unban',
    'Unblock IP Addresses',
    'Remove IP addresses from the blocklist and restore their access.',
    'Security',
    1201
  )
ON CONFLICT (key) DO NOTHING;

-- ─────────────────────────────────────────────────────────────────────────────
-- 2. Read surface — active blocks, with blocker display names
-- ─────────────────────────────────────────────────────────────────────────────

CREATE FUNCTION private.list_blocked_ips_impl()
RETURNS TABLE (
  id              uuid,
  ip_address      text,
  reason          text,
  blocked_by      uuid,
  blocked_by_name text,
  source_log_id   uuid,
  created_at      timestamptz,
  expires_at      timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.has_permission((SELECT auth.uid()), 'security.view') THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    b.id,
    host(b.ip_address) AS ip_address,
    b.reason,
    b.blocked_by,
    COALESCE(
      NULLIF(concat_ws(' ', up.first_name, up.middle_name, up.last_name), ''),
      au.email::text,
      'System'
    ) AS blocked_by_name,
    b.source_log_id,
    b.created_at,
    b.expires_at
  FROM private.blocked_ips b
  LEFT JOIN private.user_profiles up ON up.user_id = b.blocked_by
  LEFT JOIN auth.users au ON au.id = b.blocked_by
  WHERE b.expires_at IS NULL OR b.expires_at > now()
  ORDER BY b.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION private.list_blocked_ips_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.list_blocked_ips_impl() TO authenticated;

CREATE FUNCTION api.list_blocked_ips()
RETURNS TABLE (
  id              uuid,
  ip_address      text,
  reason          text,
  blocked_by      uuid,
  blocked_by_name text,
  source_log_id   uuid,
  created_at      timestamptz,
  expires_at      timestamptz
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT * FROM private.list_blocked_ips_impl();
$$;

REVOKE ALL ON FUNCTION api.list_blocked_ips() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.list_blocked_ips() TO authenticated;

-- ─────────────────────────────────────────────────────────────────────────────
-- 3. Write path — unblock
-- ─────────────────────────────────────────────────────────────────────────────

CREATE FUNCTION private.unblock_ip_impl(
  p_block_id uuid,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor      uuid := (SELECT auth.uid());
  v_ip         inet;
  v_reason     text;
  v_expires_at timestamptz;
  v_rows       integer;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT private.has_permission(v_actor, 'security.ip_unban') THEN
    RAISE EXCEPTION 'Access denied: missing security.ip_unban permission';
  END IF;

  IF p_actor_ip IS NULL THEN
    RETURN jsonb_build_object('status', 'actor_ip_unavailable');
  END IF;

  IF p_block_id IS NULL THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  SELECT ip_address, reason, expires_at
    INTO v_ip, v_reason, v_expires_at
    FROM private.blocked_ips
   WHERE id = p_block_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  DELETE FROM private.blocked_ips WHERE id = p_block_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;

  -- A concurrent unblock may have removed the row after the SELECT. Only the
  -- request that actually deleted it writes the audit entry.
  IF v_rows = 0 THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  INSERT INTO private.audit_logs (
    actor_id,
    details,
    severity_level,
    ip_address,
    event_type,
    changes
  )
  VALUES (
    v_actor,
    format(
      'Unblocked IP %s (%s)',
      host(v_ip),
      COALESCE(NULLIF(btrim(v_reason), ''), 'no reason recorded')
    ),
    'notice',
    p_actor_ip,
    'Unblocked IP Address',
    jsonb_build_object(
      'ip_address', jsonb_build_object('old', host(v_ip), 'new', NULL),
      'reason', jsonb_build_object('old', v_reason, 'new', NULL),
      'expires_at', jsonb_build_object('old', v_expires_at, 'new', NULL)
    )
  );

  RETURN jsonb_build_object('status', 'unblocked', 'ip_address', host(v_ip));
END;
$$;

REVOKE ALL ON FUNCTION private.unblock_ip_impl(uuid, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.unblock_ip_impl(uuid, inet) TO authenticated;

CREATE FUNCTION api.unblock_ip(
  p_block_id uuid,
  p_actor_ip inet
)
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.unblock_ip_impl(p_block_id, p_actor_ip);
$$;

REVOKE ALL ON FUNCTION api.unblock_ip(uuid, inet) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.unblock_ip(uuid, inet) TO authenticated;

-- ─────────────────────────────────────────────────────────────────────────────
-- 4. Rename the block audit event (future entries only)
-- ─────────────────────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION private.block_ip_impl(
  p_log_id uuid,
  p_actor_ip inet,
  p_reason text,
  p_expires_at timestamptz
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor uuid := (SELECT auth.uid());
  v_ip inet;
  v_event_type text;
  v_reason text;
  v_details text;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  -- Both keys: reading the source audit entry requires audit_logs.view, and
  -- the write itself requires security.ip_block.
  IF NOT private.has_permission(v_actor, 'audit_logs.view')
     OR NOT private.has_permission(v_actor, 'security.ip_block') THEN
    RAISE EXCEPTION 'Access denied: missing security.ip_block permission';
  END IF;

  IF p_actor_ip IS NULL THEN
    RETURN jsonb_build_object('status', 'actor_ip_unavailable');
  END IF;

  IF p_expires_at IS NOT NULL AND p_expires_at <= now() THEN
    RETURN jsonb_build_object('status', 'invalid_expiry');
  END IF;

  IF p_reason IS NOT NULL AND char_length(p_reason) > 500 THEN
    RETURN jsonb_build_object('status', 'invalid_reason');
  END IF;

  SELECT ip_address, event_type
    INTO v_ip, v_event_type
    FROM private.audit_logs
   WHERE log_id = p_log_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'not_found');
  END IF;

  IF v_ip IS NULL THEN
    RETURN jsonb_build_object('status', 'no_ip');
  END IF;

  -- Compare host() on both sides so IPv4-mapped IPv6 and the ::1/127.0.0.1
  -- loopback pair cannot slip past the self-block guard.
  IF host(v_ip) = host(p_actor_ip) THEN
    RETURN jsonb_build_object('status', 'self_ip');
  END IF;

  IF host(v_ip) IN ('127.0.0.1', '::1') THEN
    RETURN jsonb_build_object('status', 'invalid_ip');
  END IF;

  -- Recycle expired rows so the unique constraint cannot turn a legitimate
  -- re-block into a false "already blocked".
  DELETE FROM private.blocked_ips
   WHERE expires_at IS NOT NULL AND expires_at <= now();

  IF EXISTS (SELECT 1 FROM private.blocked_ips WHERE ip_address = v_ip) THEN
    RETURN jsonb_build_object('status', 'already_blocked');
  END IF;

  v_reason := left(
    COALESCE(NULLIF(btrim(p_reason), ''), 'Blocked from audit log: ' || v_event_type),
    500
  );
  v_details := format(
    'Blocked IP %s (%s) until %s',
    host(v_ip),
    v_reason,
    COALESCE(p_expires_at::text, 'permanent')
  );

  BEGIN
    INSERT INTO private.blocked_ips (ip_address, reason, blocked_by, source_log_id, expires_at)
    VALUES (v_ip, v_reason, v_actor, p_log_id, p_expires_at);
  EXCEPTION WHEN unique_violation THEN
    RETURN jsonb_build_object('status', 'already_blocked');
  END;

  INSERT INTO private.audit_logs (
    actor_id,
    details,
    severity_level,
    ip_address,
    event_type,
    changes
  )
  VALUES (
    v_actor,
    v_details,
    'warning',
    p_actor_ip,
    'Blocked IP Address',
    jsonb_build_object(
      'ip_address', jsonb_build_object('old', NULL, 'new', host(v_ip)),
      'reason', jsonb_build_object('old', NULL, 'new', v_reason),
      'expires_at', jsonb_build_object('old', NULL, 'new', p_expires_at)
    )
  );

  RETURN jsonb_build_object(
    'status', 'blocked',
    'ip_address', host(v_ip),
    'expires_at', p_expires_at
  );
END;
$$;
