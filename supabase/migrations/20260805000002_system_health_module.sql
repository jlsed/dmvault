-- Migration: System Health module — health_samples table, metrics/trends RPCs,
-- cron sample recorder, and the system.health permission seed.
-- Powers the /system/health page:
--   1. private.health_samples — 15-minute cron snapshots (query latency, active
--      connections, API ping RTT, storage probe) feeding the 24h/7d sparklines.
--      8-day rolling retention enforced inside record_health_sample().
--   2. api.health_ping() — trivial round-trip probe used to measure baseline
--      Vercel → Supabase REST latency (cron) and as the degraded-mode fallback.
--   3. api.get_system_metrics() — instantaneous DB/storage snapshot (ported from
--      novault's get_system_metrics, extended with storage aggregates).
--   4. api.get_health_trends() — 24h + 7d sample windows for the trend charts.
--   5. api.record_health_sample() — service_role-only writer for the cron
--      endpoint (same single-tier pattern as api.log_failed_login).
--   6. system.health permission seed (System Admin only) — gates the page.
--
-- Security notes:
--   * Read RPCs follow the two-tier lint-0029 pattern: private.*_impl()
--     SECURITY DEFINER (pinned search_path='') + api.* SECURITY INVOKER wrapper.
--   * Impl guards allow service_role (cron) OR an authenticated caller holding
--     system.health. EXECUTE is never granted to anon.
--   * health_samples RLS: SELECT gated by system.health; no client writes —
--     inserts flow exclusively through api.record_health_sample (service_role).

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. TABLE: private.health_samples
-- ══════════════════════════════════════════════════════════════════════════════

CREATE TABLE private.health_samples (
  id                 bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  sampled_at         timestamptz NOT NULL DEFAULT now(),
  -- Full api.get_system_metrics() round trip (network + real aggregate work).
  query_latency_ms   integer,
  active_connections integer,
  -- Baseline api.health_ping() round trip (network + gateway only).
  api_ping_ms        integer,
  -- False when the cron probe failed outright (metrics RPC unreachable).
  storage_ok         boolean NOT NULL DEFAULT true
);

CREATE INDEX health_samples_sampled_at_idx ON private.health_samples (sampled_at DESC);

ALTER TABLE private.health_samples ENABLE ROW LEVEL SECURITY;

-- Read-only for permission holders; writes happen via the service_role RPC below.
CREATE POLICY "health_samples_select" ON private.health_samples
FOR SELECT TO authenticated
USING (private.has_permission((SELECT auth.uid()), 'system.health'));

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. FUNCTION: api.health_ping() — baseline REST round-trip probe
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION api.health_ping()
RETURNS integer
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT 1;
$$;

REVOKE ALL ON FUNCTION api.health_ping() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.health_ping() TO authenticated, service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- 3. FUNCTION: api.get_system_metrics() — instantaneous DB/storage snapshot
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION private.get_system_metrics_impl()
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  db_size        bigint;
  active_conns   bigint;
  cache_hit      double precision;
  storage_bytes  bigint;
  files_count    bigint;
BEGIN
  -- service_role (cron sampler) or an authenticated system.health holder.
  IF current_setting('role', true) <> 'service_role'
     AND NOT private.has_permission((SELECT auth.uid()), 'system.health') THEN
    RAISE EXCEPTION 'access denied: missing permission system.health';
  END IF;

  SELECT pg_database_size(current_database()) INTO db_size;

  SELECT count(*) INTO active_conns FROM pg_stat_activity;

  SELECT
    CASE
      WHEN (sum(heap_blks_read) + sum(heap_blks_hit)) = 0 THEN 100.0
      ELSE (sum(heap_blks_hit)::double precision
            / (sum(heap_blks_read) + sum(heap_blks_hit))::double precision) * 100.0
    END INTO cache_hit
  FROM pg_statio_user_tables;

  SELECT COALESCE(sum(size), 0), count(*)
  INTO storage_bytes, files_count
  FROM private.file_metadata
  WHERE is_archived = false;

  RETURN json_build_object(
    'db_size_bytes',      db_size,
    'active_connections', active_conns,
    'cache_hit_ratio',    round(cache_hit::numeric, 2),
    'storage_size_bytes', storage_bytes,
    'total_files_count',  files_count
  );
END;
$$;

REVOKE ALL ON FUNCTION private.get_system_metrics_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_system_metrics_impl() TO authenticated, service_role;

CREATE OR REPLACE FUNCTION api.get_system_metrics()
RETURNS json
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.get_system_metrics_impl();
$$;

REVOKE ALL ON FUNCTION api.get_system_metrics() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_system_metrics() TO authenticated, service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- 4. FUNCTION: api.get_health_trends() — 24h + 7d sample windows
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION private.get_health_trends_impl()
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_setting('role', true) <> 'service_role'
     AND NOT private.has_permission((SELECT auth.uid()), 'system.health') THEN
    RAISE EXCEPTION 'access denied: missing permission system.health';
  END IF;

  RETURN json_build_object(
    'hours24', COALESCE((
      SELECT json_agg(row_to_json(s) ORDER BY s.sampled_at ASC)
      FROM (
        SELECT sampled_at, query_latency_ms, active_connections, api_ping_ms, storage_ok
        FROM private.health_samples
        WHERE sampled_at >= now() - interval '24 hours'
        ORDER BY sampled_at ASC
      ) s
    ), '[]'::json),
    'days7', COALESCE((
      SELECT json_agg(row_to_json(s) ORDER BY s.sampled_at ASC)
      FROM (
        SELECT sampled_at, query_latency_ms, active_connections, api_ping_ms, storage_ok
        FROM private.health_samples
        WHERE sampled_at >= now() - interval '7 days'
        ORDER BY sampled_at ASC
      ) s
    ), '[]'::json)
  );
END;
$$;

REVOKE ALL ON FUNCTION private.get_health_trends_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_health_trends_impl() TO authenticated, service_role;

CREATE OR REPLACE FUNCTION api.get_health_trends()
RETURNS json
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.get_health_trends_impl();
$$;

REVOKE ALL ON FUNCTION api.get_health_trends() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_health_trends() TO authenticated, service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- 5. FUNCTION: api.record_health_sample() — cron writer (service_role only)
--    Single-tier SECURITY DEFINER, same pattern as api.log_failed_login:
--    never executable by authenticated/anon, so lint-0029 does not apply.
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION api.record_health_sample(
  p_query_latency_ms   integer,
  p_active_connections integer,
  p_api_ping_ms        integer,
  p_storage_ok         boolean
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO private.health_samples
    (query_latency_ms, active_connections, api_ping_ms, storage_ok)
  VALUES
    (p_query_latency_ms, p_active_connections, p_api_ping_ms, p_storage_ok);

  -- Rolling 8-day retention (7d chart + 1 day of slack), amortized per sample.
  DELETE FROM private.health_samples
  WHERE sampled_at < now() - interval '8 days';
END;
$$;

REVOKE ALL ON FUNCTION api.record_health_sample(integer, integer, integer, boolean)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION api.record_health_sample(integer, integer, integer, boolean)
TO service_role;

-- ══════════════════════════════════════════════════════════════════════════════
-- 6. SEED: system.health permission (System Admin only)
-- ══════════════════════════════════════════════════════════════════════════════

INSERT INTO private.permissions (key, label, description, category, sort_order)
VALUES (
  'system.health',
  'View System Health',
  'Allows viewing the System Health page: infrastructure metrics, platform status, and site analytics.',
  'System',
  400
)
ON CONFLICT (key) DO NOTHING;

INSERT INTO private.role_permissions (role, permission_id)
SELECT 'System Admin', p.permission_id
FROM private.permissions p
WHERE p.key = 'system.health'
ON CONFLICT DO NOTHING;
