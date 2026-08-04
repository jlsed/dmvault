;-- Migration: Pin search_path on reports api wrappers
-- The SECURITY INVOKER api.* wrappers from 20260804000005 were flagged by the
-- Supabase Security Advisor (lint 0011 function_search_path_mutable). Pinning
-- SET search_path = '' clears all three warnings; the wrappers already reference
-- the impl functions with fully qualified names.

CREATE OR REPLACE FUNCTION api.get_report_filings(p_from date, p_to date)
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.get_report_filings_impl(p_from, p_to);
$$;

REVOKE ALL ON FUNCTION api.get_report_filings(date, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_report_filings(date, date) TO authenticated;

CREATE OR REPLACE FUNCTION api.get_report_client_stats()
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.get_report_client_stats_impl();
$$;

REVOKE ALL ON FUNCTION api.get_report_client_stats() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_report_client_stats() TO authenticated;

CREATE OR REPLACE FUNCTION api.get_report_audit(p_from date, p_to date)
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.get_report_audit_impl(p_from, p_to);
$$;

REVOKE ALL ON FUNCTION api.get_report_audit(date, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_report_audit(date, date) TO authenticated;
