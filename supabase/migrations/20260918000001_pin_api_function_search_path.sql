-- Migration: Pin search_path on the last three api.* functions (advisor lint 0011)
-- Applied 2026-09-18
--
-- Supabase Security Advisor (lint 0011 function_search_path_mutable) flagged
-- three functions in the REST-exposed `api` schema as having a role-mutable
-- search_path:
--   1. api.get_audit_log_stats
--   2. api.get_dashboard_application_stats
--   3. api.get_dashboard_revenue_stats
--
-- All three are SECURITY INVOKER, so an attacker-controlled caller search_path
-- could have changed which objects their unqualified names resolved to. Every
-- object referenced in their bodies is already fully qualified, so pinning
-- `SET search_path = ''` is behaviour-preserving. Same remedy as
-- 20260804000006_reports_wrapper_search_path.sql (lint 0011 on the reports
-- wrappers).
--
-- Why each one was mutable:
--   * the two dashboard wrappers were created in 20260801000002 without a
--     SET clause (only their private.*_impl halves were pinned);
--   * api.get_audit_log_stats was created directly against the database when
--     the /audit-logs module shipped and was never captured in a migration.
--     This file therefore also reconciles that drift — the full definition is
--     reproduced from the live catalog so a from-scratch rebuild no longer
--     loses the RPC the /audit-logs stat cards depend on.
--
-- api.get_audit_log_stats stays SECURITY INVOKER on purpose: its counts read
-- `api.audit_logs` (a SECURITY INVOKER view), so private.audit_logs RLS remains
-- the enforcement layer — holders of `audit_logs.view` see the whole trail,
-- everyone else only their own actor_id rows (policy `audit_logs_select_own`).
-- No explicit has_permission() guard is needed here, unlike the audit-log
-- filter RPCs in 20260917000004, whose impls are SECURITY DEFINER and thus
-- bypass RLS.

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. api.get_audit_log_stats() — /audit-logs stat cards (24h window)
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION api.get_audit_log_stats()
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT json_build_object(
    'total_events', (
      SELECT COUNT(*)
      FROM api.audit_logs
      WHERE timestamp >= NOW() - INTERVAL '24 hours'
    ),
    'security_alerts', (
      SELECT COUNT(*)
      FROM api.audit_logs
      WHERE severity_level = 'danger'
        AND timestamp >= NOW() - INTERVAL '24 hours'
    ),
    'system_warnings', (
      SELECT COUNT(*)
      FROM api.audit_logs
      WHERE severity_level = 'warning'
        AND timestamp >= NOW() - INTERVAL '24 hours'
    ),
    'verified_hashes', (
      SELECT COUNT(*)
      FROM api.audit_logs
      WHERE severity_level = 'notice'
        AND timestamp >= NOW() - INTERVAL '24 hours'
    )
  );
$$;

-- This one still carried PUBLIC EXECUTE from its out-of-band creation; revoke
-- it so the grant surface matches every other api.* RPC (rule #4).
REVOKE ALL ON FUNCTION api.get_audit_log_stats() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_audit_log_stats() TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. api.get_dashboard_application_stats() — dashboard application metrics
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION api.get_dashboard_application_stats()
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.get_dashboard_application_stats_impl();
$$;

REVOKE ALL ON FUNCTION api.get_dashboard_application_stats() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_dashboard_application_stats() TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- 3. api.get_dashboard_revenue_stats() — dashboard revenue metrics
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION api.get_dashboard_revenue_stats()
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.get_dashboard_revenue_stats_impl();
$$;

REVOKE ALL ON FUNCTION api.get_dashboard_revenue_stats() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_dashboard_revenue_stats() TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- Post-flight: pg_proc.proconfig for each of the three must read
--   {search_path=}
-- and Security Advisor must report zero function_search_path_mutable findings.
-- ═════════════════════════════════════════════════════════════════════════════