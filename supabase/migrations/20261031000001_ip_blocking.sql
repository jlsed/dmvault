-- Migration: IP blocking (app-layer soft gate)
--
-- `private.blocked_ips` is the denylist. `api.blocked_ips` is the read surface
-- used by the audit-log UI (blocked badge) and by the pre-auth cache in
-- `$lib/server/services/blocked-ip.ts`. `api.block_ip` is the write path:
-- a two-tier `private.block_ip_impl` (SECURITY DEFINER, explicit permission
-- guards, pinned search_path) + `api.block_ip` (SECURITY INVOKER wrapper).
--
-- SCOPE / THREAT MODEL: this is an app-layer UX gate only. The browser talks
-- to Supabase (GoTrue/PostgREST/Storage) directly with the anon key, so a
-- blocked IP can still reach those endpoints outside this SvelteKit app.
-- Account suspension (archive + GoTrue ban) remains the enforceable control
-- for authenticated actors. See memory-bank/systemPatterns.md.
--
-- PERMISSION: `security.ip_block` is seeded but granted to NO role. Only
-- System Admins see it through `private.has_permission()`'s System Admin
-- bypass. It can be granted per user on /users/[id]/permissions.
--
-- NO UNBAN PATH YET: this migration intentionally ships blocking only. The
-- unblock RPC/UI is the immediate follow-up. Until it ships, removal is a
-- documented SQL operation (delete the row in the Supabase SQL editor); the
-- pre-auth cache picks the change up within 30 seconds.

-- ─────────────────────────────────────────────────────────────────────────────
-- 1. Denylist table
-- ─────────────────────────────────────────────────────────────────────────────

CREATE TABLE private.blocked_ips (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ip_address    inet NOT NULL,
  reason        text NOT NULL DEFAULT '',
  blocked_by    uuid REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  source_log_id uuid REFERENCES private.audit_logs(log_id) ON DELETE SET NULL,
  created_at    timestamptz NOT NULL DEFAULT now(),
  expires_at    timestamptz,
  CONSTRAINT blocked_ips_ip_unique UNIQUE (ip_address),
  CONSTRAINT blocked_ips_reason_length CHECK (char_length(reason) <= 500),
  CONSTRAINT blocked_ips_expiry_after_creation CHECK (expires_at IS NULL OR expires_at > created_at)
);

ALTER TABLE private.blocked_ips ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_blocked_ips_expires_at
  ON private.blocked_ips (expires_at)
  WHERE expires_at IS NOT NULL;

CREATE POLICY blocked_ips_select ON private.blocked_ips
  FOR SELECT TO authenticated
  USING (private.has_permission((SELECT auth.uid()), 'security.ip_block'));

-- Writes go through the DEFINER RPC only. The security-invoker view below
-- needs SELECT for the caller, and the hook reads it with the service client.
GRANT SELECT ON private.blocked_ips TO authenticated, service_role;

-- ─────────────────────────────────────────────────────────────────────────────
-- 2. Read surface (active blocks only)
-- ─────────────────────────────────────────────────────────────────────────────

CREATE VIEW api.blocked_ips
  WITH (security_invoker = on) AS
SELECT
  id,
  host(ip_address) AS ip_address,
  reason,
  blocked_by,
  source_log_id,
  created_at,
  expires_at
FROM private.blocked_ips
WHERE expires_at IS NULL OR expires_at > now()
ORDER BY created_at DESC;

GRANT SELECT ON api.blocked_ips TO authenticated, service_role;

-- ─────────────────────────────────────────────────────────────────────────────
-- 3. Write path
-- ─────────────────────────────────────────────────────────────────────────────

CREATE FUNCTION private.block_ip_impl(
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
    'Banned IP Address',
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

REVOKE ALL ON FUNCTION private.block_ip_impl(uuid, inet, text, timestamptz) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.block_ip_impl(uuid, inet, text, timestamptz) TO authenticated;

CREATE FUNCTION api.block_ip(
  p_log_id uuid,
  p_actor_ip inet,
  p_reason text DEFAULT NULL,
  p_expires_at timestamptz DEFAULT NULL
)
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.block_ip_impl(p_log_id, p_actor_ip, p_reason, p_expires_at);
$$;

REVOKE ALL ON FUNCTION api.block_ip(uuid, inet, text, timestamptz) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.block_ip(uuid, inet, text, timestamptz) TO authenticated;

-- ─────────────────────────────────────────────────────────────────────────────
-- 4. Permission catalog
-- ─────────────────────────────────────────────────────────────────────────────

-- Seeded but deliberately granted to no role: System Admin resolves every key
-- through the has_permission bypass. Per-user grants remain available.
INSERT INTO private.permissions (key, label, description, category, sort_order)
VALUES (
  'security.ip_block',
  'Block IP Addresses',
  'Block IP addresses from accessing the application.',
  'Security',
  1200
)
ON CONFLICT (key) DO NOTHING;
