-- Migration: Reports module — aggregate report RPCs
-- Three two-tier RPCs powering the /reports page:
--   1. api.get_report_filings(p_from, p_to) → Monthly Filing Report aggregates
--   2. api.get_report_client_stats()        → Client Statistics Report aggregates
--   3. api.get_report_audit(p_from, p_to)   → Data Integrity & Security aggregates
-- Hardened with DMVault architecture:
--   * private.*_impl (SECURITY DEFINER, SET search_path = '', fully qualified refs)
--     with internal permission guards via private.has_permission()
--   * api.* (SECURITY INVOKER wrappers) — the only REST surface
--   * Aggregates only: no raw table rows cross the security boundary. This is what
--     allows report viewers (e.g. Finance Officer) to see cross-module report data
--     without widening any base-table RLS policy.
--   * The Data Integrity report additionally requires audit_logs.view (defense in
--     depth — user names, IPs, and security event details stay Auditor-only).
--   * REVOKE ALL FROM PUBLIC/anon; GRANT EXECUTE to authenticated.

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. MONTHLY FILING REPORT RPC
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION private.get_report_filings_impl(p_from date, p_to date)
RETURNS json
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller_id uuid;
  v_company json;
  v_by_type json;
  v_current_filings integer;
  v_current_revenue numeric(14, 2);
  v_prev_from date;
  v_prev_to date;
  v_prev_filings integer;
  v_prev_revenue numeric(14, 2);
  v_trend json;
BEGIN
  v_caller_id := (SELECT auth.uid());
  IF v_caller_id IS NULL OR NOT private.has_permission(v_caller_id, 'reports.view') THEN
    RAISE EXCEPTION 'Access denied: missing reports.view permission';
  END IF;

  IF p_from IS NULL OR p_to IS NULL OR p_from > p_to THEN
    RAISE EXCEPTION 'Invalid date range';
  END IF;
  IF (p_to - p_from) > 1862 THEN
    RAISE EXCEPTION 'Date range too large (max ~5 years)';
  END IF;

  -- Company header (singleton settings row; used for report header/footer)
  SELECT json_build_object(
    'company_name', s.company_name,
    'contact_info', s.contact_info,
    'registered_address', s.registered_address
  ) INTO v_company
  FROM private.company_settings s
  ORDER BY s.id
  LIMIT 1;

  -- Current period: filings grouped by IP type
  SELECT coalesce(
    json_agg(
      json_build_object('name', x.name, 'filings', x.filings)
      ORDER BY x.filings DESC, x.name
    ),
    '[]'::json
  ) INTO v_by_type
  FROM (
    SELECT coalesce(t.name, 'Uncategorized') AS name, count(*)::integer AS filings
    FROM private.ip_applications a
    LEFT JOIN private.type_of_invention t ON t.id = a.type_of_invention_id
    WHERE a.filling_date >= p_from AND a.filling_date <= p_to
    GROUP BY t.name
  ) x;

  SELECT count(*)::integer INTO v_current_filings
  FROM private.ip_applications a
  WHERE a.filling_date >= p_from AND a.filling_date <= p_to;

  SELECT coalesce(sum(p.amount), 0)::numeric(14, 2) INTO v_current_revenue
  FROM private.invoice_payments p
  WHERE p.payment_date >= p_from AND p.payment_date <= p_to;

  -- Previous comparison window: a full-calendar-month range compares against the
  -- previous calendar month; any other range compares against the immediately
  -- preceding window of equal length. (Fixes the legacy inconsistency where custom
  -- ranges still compared against the selected calendar month.)
  IF p_from = date_trunc('month', p_from)::date
     AND p_to = (date_trunc('month', p_from) + interval '1 month - 1 day')::date THEN
    v_prev_from := (date_trunc('month', p_from) - interval '1 month')::date;
    v_prev_to := p_from - 1;
  ELSE
    v_prev_from := p_from - (p_to - p_from + 1);
    v_prev_to := p_from - 1;
  END IF;

  SELECT count(*)::integer INTO v_prev_filings
  FROM private.ip_applications a
  WHERE a.filling_date >= v_prev_from AND a.filling_date <= v_prev_to;

  SELECT coalesce(sum(p.amount), 0)::numeric(14, 2) INTO v_prev_revenue
  FROM private.invoice_payments p
  WHERE p.payment_date >= v_prev_from AND p.payment_date <= v_prev_to;

  -- 6-month filing trend, anchored at the month containing p_to
  WITH months AS (
    SELECT generate_series(
      date_trunc('month', p_to)::date - interval '5 months',
      date_trunc('month', p_to)::date,
      interval '1 month'
    )::date AS month_start
  ),
  counts AS (
    SELECT date_trunc('month', a.filling_date)::date AS month_start, count(*)::integer AS filings
    FROM private.ip_applications a
    WHERE a.filling_date >= (date_trunc('month', p_to)::date - interval '5 months')
      AND a.filling_date <= p_to
    GROUP BY 1
  )
  SELECT coalesce(
    json_agg(
      json_build_object('month', m.month_start, 'filings', coalesce(c.filings, 0))
      ORDER BY m.month_start
    ),
    '[]'::json
  ) INTO v_trend
  FROM months m
  LEFT JOIN counts c USING (month_start);

  RETURN json_build_object(
    'company', v_company,
    'range', json_build_object('from', p_from, 'to', p_to),
    'previous_range', json_build_object('from', v_prev_from, 'to', v_prev_to),
    'current', json_build_object(
      'total_filings', v_current_filings,
      'total_revenue', v_current_revenue,
      'by_type', v_by_type
    ),
    'previous', json_build_object(
      'total_filings', v_prev_filings,
      'total_revenue', v_prev_revenue
    ),
    'trend', v_trend
  );
END;
$$;

REVOKE ALL ON FUNCTION private.get_report_filings_impl(date, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_report_filings_impl(date, date) TO authenticated;

CREATE OR REPLACE FUNCTION api.get_report_filings(p_from date, p_to date)
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
AS $$
  SELECT private.get_report_filings_impl(p_from, p_to);
$$;

REVOKE ALL ON FUNCTION api.get_report_filings(date, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_report_filings(date, date) TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. CLIENT STATISTICS REPORT RPC (all-time, period-independent)
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION private.get_report_client_stats_impl()
RETURNS json
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller_id uuid;
  v_company json;
  v_total_clients integer;
  v_individual_clients integer;
  v_company_clients integer;
  v_nationalities json;
  v_top_clients json;
  v_total_filings integer;
  v_individual_filings integer;
  v_company_filings integer;
BEGIN
  v_caller_id := (SELECT auth.uid());
  IF v_caller_id IS NULL OR NOT private.has_permission(v_caller_id, 'reports.view') THEN
    RAISE EXCEPTION 'Access denied: missing reports.view permission';
  END IF;

  SELECT json_build_object(
    'company_name', s.company_name,
    'contact_info', s.contact_info,
    'registered_address', s.registered_address
  ) INTO v_company
  FROM private.company_settings s
  ORDER BY s.id
  LIMIT 1;

  -- Client base totals (active clients only, matching api.client_profiles semantics)
  SELECT
    count(*)::integer,
    count(*) FILTER (WHERE c.is_individual)::integer,
    count(*) FILTER (WHERE NOT c.is_individual)::integer
  INTO v_total_clients, v_individual_clients, v_company_clients
  FROM private.client_profiles c
  WHERE c.is_archived = false;

  -- Nationality ranking (active clients)
  SELECT coalesce(
    json_agg(
      json_build_object('nationality', x.nationality, 'clients', x.clients)
      ORDER BY x.clients DESC, x.nationality
    ),
    '[]'::json
  ) INTO v_nationalities
  FROM (
    SELECT coalesce(nullif(btrim(c.nationality), ''), 'Not Specified') AS nationality,
           count(*)::integer AS clients
    FROM private.client_profiles c
    WHERE c.is_archived = false
    GROUP BY 1
  ) x;

  -- Top 10 clients by filing count (all-time historical; archived clients included)
  SELECT coalesce(
    json_agg(
      json_build_object('name', x.name, 'client_type', x.client_type, 'filings', x.filings)
      ORDER BY x.filings DESC, x.name
    ),
    '[]'::json
  ) INTO v_top_clients
  FROM (
    SELECT
      coalesce(
        CASE
          WHEN NOT c.is_individual AND nullif(btrim(c.company_name), '') IS NOT NULL
            THEN btrim(c.company_name)
          ELSE nullif(concat_ws(' ', c.first_name, c.last_name), '')
        END,
        'Unknown Client'
      ) AS name,
      CASE WHEN c.is_individual THEN 'Individual' ELSE 'Company' END AS client_type,
      count(a.application_id)::integer AS filings
    FROM private.ip_applications a
    JOIN private.client_profiles c ON c.client_id = a.client_id
    GROUP BY c.client_id, c.is_individual, c.company_name, c.first_name, c.last_name
    ORDER BY count(a.application_id) DESC
    LIMIT 10
  ) x;

  -- Filing split by client type (all-time historical)
  SELECT
    count(*)::integer,
    count(*) FILTER (WHERE c.is_individual)::integer,
    count(*) FILTER (WHERE NOT c.is_individual)::integer
  INTO v_total_filings, v_individual_filings, v_company_filings
  FROM private.ip_applications a
  JOIN private.client_profiles c ON c.client_id = a.client_id;

  RETURN json_build_object(
    'company', v_company,
    'total_clients', v_total_clients,
    'individual_clients', v_individual_clients,
    'company_clients', v_company_clients,
    'nationalities', v_nationalities,
    'top_clients', v_top_clients,
    'total_filings', v_total_filings,
    'individual_filings', v_individual_filings,
    'company_filings', v_company_filings
  );
END;
$$;

REVOKE ALL ON FUNCTION private.get_report_client_stats_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_report_client_stats_impl() TO authenticated;

CREATE OR REPLACE FUNCTION api.get_report_client_stats()
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
AS $$
  SELECT private.get_report_client_stats_impl();
$$;

REVOKE ALL ON FUNCTION api.get_report_client_stats() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_report_client_stats() TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- 3. DATA INTEGRITY & SECURITY REPORT RPC
--    Requires BOTH reports.view AND audit_logs.view (defense in depth).
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION private.get_report_audit_impl(p_from date, p_to date)
RETURNS json
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller_id uuid;
  v_company json;
  v_total integer;
  v_danger integer;
  v_warning integer;
  v_notice integer;
  v_neutral integer;
  v_unique_users integer;
  v_by_event json;
  v_top_users json;
  v_alerts json;
  v_trend json;
BEGIN
  v_caller_id := (SELECT auth.uid());
  IF v_caller_id IS NULL OR NOT private.has_permission(v_caller_id, 'reports.view') THEN
    RAISE EXCEPTION 'Access denied: missing reports.view permission';
  END IF;
  IF NOT private.has_permission(v_caller_id, 'audit_logs.view') THEN
    RAISE EXCEPTION 'Access denied: missing audit_logs.view permission';
  END IF;

  IF p_from IS NULL OR p_to IS NULL OR p_from > p_to THEN
    RAISE EXCEPTION 'Invalid date range';
  END IF;
  IF (p_to - p_from) > 1862 THEN
    RAISE EXCEPTION 'Date range too large (max ~5 years)';
  END IF;

  SELECT json_build_object(
    'company_name', s.company_name,
    'contact_info', s.contact_info,
    'registered_address', s.registered_address
  ) INTO v_company
  FROM private.company_settings s
  ORDER BY s.id
  LIMIT 1;

  -- Severity distribution + unique active users in range
  SELECT
    count(*)::integer,
    count(*) FILTER (WHERE l.severity_level::text = 'danger')::integer,
    count(*) FILTER (WHERE l.severity_level::text = 'warning')::integer,
    count(*) FILTER (WHERE l.severity_level::text = 'notice')::integer,
    count(*) FILTER (WHERE l.severity_level::text IS DISTINCT FROM 'danger'
                     AND l.severity_level::text IS DISTINCT FROM 'warning'
                     AND l.severity_level::text IS DISTINCT FROM 'notice')::integer,
    count(DISTINCT l.actor_id)::integer
  INTO v_total, v_danger, v_warning, v_notice, v_neutral, v_unique_users
  FROM private.audit_logs l
  WHERE l.timestamp >= p_from::timestamptz
    AND l.timestamp < (p_to + 1)::timestamptz;

  -- Event type breakdown
  SELECT coalesce(
    json_agg(
      json_build_object('event', x.event, 'count', x.count)
      ORDER BY x.count DESC, x.event
    ),
    '[]'::json
  ) INTO v_by_event
  FROM (
    SELECT coalesce(nullif(l.event_type, ''), 'Unknown') AS event, count(*)::integer AS count
    FROM private.audit_logs l
    WHERE l.timestamp >= p_from::timestamptz
      AND l.timestamp < (p_to + 1)::timestamptz
    GROUP BY 1
  ) x;

  -- Top 10 users by logged activity
  SELECT coalesce(
    json_agg(
      json_build_object('name', x.name, 'role', x.role, 'events', x.events)
      ORDER BY x.events DESC, x.name
    ),
    '[]'::json
  ) INTO v_top_users
  FROM (
    SELECT
      coalesce(nullif(concat_ws(' ', u.first_name, u.last_name), ''), 'Unknown User') AS name,
      coalesce(u.role, 'N/A') AS role,
      count(*)::integer AS events
    FROM private.audit_logs l
    LEFT JOIN private.user_profiles u ON u.user_id = l.actor_id
    WHERE l.actor_id IS NOT NULL
      AND l.timestamp >= p_from::timestamptz
      AND l.timestamp < (p_to + 1)::timestamptz
    GROUP BY l.actor_id, u.first_name, u.last_name, u.role
    ORDER BY count(*) DESC
    LIMIT 10
  ) x;

  -- Security alerts: 10 most recent danger/warning events
  SELECT coalesce(
    json_agg(
      json_build_object(
        'timestamp', x.ts,
        'severity', x.severity,
        'event_type', x.event_type,
        'details', x.details,
        'ip_address', x.ip
      )
      ORDER BY x.ts DESC
    ),
    '[]'::json
  ) INTO v_alerts
  FROM (
    SELECT
      l.timestamp AS ts,
      l.severity_level::text AS severity,
      coalesce(l.event_type, 'Unknown') AS event_type,
      coalesce(l.details, '') AS details,
      host(l.ip_address) AS ip
    FROM private.audit_logs l
    WHERE l.severity_level::text IN ('danger', 'warning')
      AND l.timestamp >= p_from::timestamptz
      AND l.timestamp < (p_to + 1)::timestamptz
    ORDER BY l.timestamp DESC
    LIMIT 10
  ) x;

  -- 6-month audit trail trend, anchored at the month containing p_to
  WITH months AS (
    SELECT generate_series(
      date_trunc('month', p_to)::date - interval '5 months',
      date_trunc('month', p_to)::date,
      interval '1 month'
    )::date AS month_start
  ),
  counts AS (
    SELECT date_trunc('month', l.timestamp)::date AS month_start, count(*)::integer AS events
    FROM private.audit_logs l
    WHERE l.timestamp >= (date_trunc('month', p_to)::date - interval '5 months')::timestamptz
      AND l.timestamp < (p_to + 1)::timestamptz
    GROUP BY 1
  )
  SELECT coalesce(
    json_agg(
      json_build_object('month', m.month_start, 'events', coalesce(c.events, 0))
      ORDER BY m.month_start
    ),
    '[]'::json
  ) INTO v_trend
  FROM months m
  LEFT JOIN counts c USING (month_start);

  RETURN json_build_object(
    'company', v_company,
    'range', json_build_object('from', p_from, 'to', p_to),
    'total_events', v_total,
    'danger_events', v_danger,
    'warning_events', v_warning,
    'notice_events', v_notice,
    'neutral_events', v_neutral,
    'unique_users', v_unique_users,
    'by_event_type', v_by_event,
    'top_users', v_top_users,
    'security_alerts', v_alerts,
    'trend', v_trend
  );
END;
$$;

REVOKE ALL ON FUNCTION private.get_report_audit_impl(date, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_report_audit_impl(date, date) TO authenticated;

CREATE OR REPLACE FUNCTION api.get_report_audit(p_from date, p_to date)
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
AS $$
  SELECT private.get_report_audit_impl(p_from, p_to);
$$;

REVOKE ALL ON FUNCTION api.get_report_audit(date, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_report_audit(date, date) TO authenticated;
