-- Migration: Dashboard statistics RPC functions
-- Provides two RPC functions for aggregated dashboard metrics:
--   1. api.get_dashboard_application_stats() -> application counts, weekly deadlines, active portfolio distribution, and non-archived case list
--   2. api.get_dashboard_revenue_stats() -> monthly revenue totals, previous month revenue totals, daily earnings trend, and peak day
-- Hardened with DMVault architecture:
--   * Functions split into private.*_impl (SECURITY DEFINER) and api.* (SECURITY INVOKER)
--   * Internal permission checks via private.has_permission(uid, 'dashboard.view')
--   * REVOKE ALL FROM PUBLIC / anon; GRANT EXECUTE to authenticated

-- ══════════════════════════════════════════════════════════════════════════════
-- 1. APPLICATION STATS RPC
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION private.get_dashboard_application_stats_impl()
RETURNS json
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
DECLARE
  v_caller_id uuid;
  v_today date := CURRENT_DATE;
  v_start_of_month date := date_trunc('month', v_today)::date;
  v_end_of_month date := (date_trunc('month', v_today) + interval '1 month - 1 day')::date;
  
  -- Monday of current week
  v_start_of_week date := (v_today - (extract(isodow from v_today)::integer - 1))::date;
  -- Sunday of current week
  v_end_of_week date := (v_start_of_week + 6)::date;

  v_new_this_month json;
  v_active_portfolio json;
  v_weekly_deadlines json;
  v_cases json;
BEGIN
  v_caller_id := (SELECT auth.uid());

  IF v_caller_id IS NULL OR NOT private.has_permission(v_caller_id, 'dashboard.view') THEN
    RAISE EXCEPTION 'Access denied: missing dashboard.view permission';
  END IF;

  -- 1. New Applications Filed This Month (grouped by type_of_invention)
  SELECT coalesce(
    json_agg(
      json_build_object(
        'type_name', t.name,
        'count', coalesce(c.count, 0)
      ) ORDER BY t.id
    ), '[]'::json
  ) INTO v_new_this_month
  FROM private.type_of_invention t
  LEFT JOIN (
    SELECT type_of_invention_id, count(*) AS count
    FROM private.ip_applications
    WHERE is_archived = false
      AND created_at >= v_start_of_month
      AND created_at <= (v_end_of_month + time '23:59:59')
    GROUP BY type_of_invention_id
  ) c ON t.id = c.type_of_invention_id;

  -- 2. Active Portfolio Distribution (all non-archived applications grouped by type_of_invention)
  SELECT coalesce(
    json_agg(
      json_build_object(
        'type_name', t.name,
        'count', coalesce(c.count, 0)
      ) ORDER BY t.id
    ), '[]'::json
  ) INTO v_active_portfolio
  FROM private.type_of_invention t
  LEFT JOIN (
    SELECT type_of_invention_id, count(*) AS count
    FROM private.ip_applications
    WHERE is_archived = false
    GROUP BY type_of_invention_id
  ) c ON t.id = c.type_of_invention_id;

  -- 3. Weekly Filing Deadlines (Monday through Sunday of current week)
  WITH week_days AS (
    SELECT generate_series(v_start_of_week, v_end_of_week, interval '1 day')::date AS d
  ),
  deadline_counts AS (
    SELECT 
      deadline,
      count(*) AS count
    FROM private.ip_applications
    WHERE is_archived = false
      AND deadline >= v_start_of_week
      AND deadline <= v_end_of_week
    GROUP BY deadline
  )
  SELECT coalesce(
    json_agg(
      json_build_object(
        'deadline_date', wd.d,
        'day_abbr', to_char(wd.d, 'Dy'),
        'full_day', to_char(wd.d, 'Day'),
        'count', coalesce(dc.count, 0),
        'is_today', (wd.d = v_today)
      ) ORDER BY wd.d
    ), '[]'::json
  ) INTO v_weekly_deadlines
  FROM week_days wd
  LEFT JOIN deadline_counts dc ON wd.d = dc.deadline;

  -- 4. Non-Archived Cases List (excluding Completed status)
  SELECT coalesce(
    json_agg(
      json_build_object(
        'application_id', a.application_id,
        'application_number', a.application_number,
        'title', a.title_of_invention,
        'client_id', a.client_id,
        'client_name', coalesce(c.company_name, trim(concat(c.first_name, ' ', c.last_name)), 'Unknown Client'),
        'type_name', coalesce(t.name, 'Patent'),
        'status', a.status,
        'deadline', a.deadline,
        'filing_date', coalesce(a.filling_date, a.created_at::date),
        'team_assigned', coalesce(a.team_assigned, 'Unassigned'),
        'remarks', a.remarks,
        'is_overdue', (
          a.deadline IS NOT NULL 
          AND a.deadline < v_today 
          AND a.status NOT IN ('Completed'::private.ip_application_status, 'Grant'::private.ip_application_status)
        )
      ) ORDER BY a.created_at DESC
    ), '[]'::json
  ) INTO v_cases
  FROM private.ip_applications a
  LEFT JOIN private.client_profiles c ON a.client_id = c.client_id
  LEFT JOIN private.type_of_invention t ON a.type_of_invention_id = t.id
  WHERE a.is_archived = false
    AND a.status != 'Completed'::private.ip_application_status;

  RETURN json_build_object(
    'new_this_month', v_new_this_month,
    'active_portfolio', v_active_portfolio,
    'weekly_deadlines', v_weekly_deadlines,
    'cases', v_cases
  );
END;
$$;

REVOKE ALL ON FUNCTION private.get_dashboard_application_stats_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_dashboard_application_stats_impl() TO authenticated;

CREATE OR REPLACE FUNCTION api.get_dashboard_application_stats()
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
AS $$
  SELECT private.get_dashboard_application_stats_impl();
$$;

REVOKE ALL ON FUNCTION api.get_dashboard_application_stats() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_dashboard_application_stats() TO authenticated;

-- ══════════════════════════════════════════════════════════════════════════════
-- 2. REVENUE STATS RPC
-- ══════════════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION private.get_dashboard_revenue_stats_impl()
RETURNS json
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
DECLARE
  v_caller_id uuid;
  v_today date := CURRENT_DATE;
  v_start_of_month date := date_trunc('month', v_today)::date;
  v_end_of_month date := (date_trunc('month', v_today) + interval '1 month - 1 day')::date;
  v_start_of_prev_month date := date_trunc('month', v_today - interval '1 month')::date;
  v_end_of_prev_month date := (v_start_of_month - interval '1 day')::date;

  v_monthly_total numeric(12,2);
  v_prev_month_total numeric(12,2);
  v_daily_earnings json;
  v_peak_day json;
BEGIN
  v_caller_id := (SELECT auth.uid());

  IF v_caller_id IS NULL OR NOT private.has_permission(v_caller_id, 'dashboard.view') THEN
    RAISE EXCEPTION 'Access denied: missing dashboard.view permission';
  END IF;

  -- 1. Monthly Total Payments
  SELECT coalesce(SUM(amount), 0.00)
  INTO v_monthly_total
  FROM private.invoice_payments
  WHERE payment_date >= v_start_of_month AND payment_date <= v_end_of_month;

  -- 2. Previous Month Total Payments
  SELECT coalesce(SUM(amount), 0.00)
  INTO v_prev_month_total
  FROM private.invoice_payments
  WHERE payment_date >= v_start_of_prev_month AND payment_date <= v_end_of_prev_month;

  -- 3. Daily Earnings Breakdown (Full Month Timeline)
  WITH month_days AS (
    SELECT generate_series(v_start_of_month, v_end_of_month, interval '1 day')::date AS d
  ),
  daily_sums AS (
    SELECT 
      payment_date,
      SUM(amount) AS day_total
    FROM private.invoice_payments
    WHERE payment_date >= v_start_of_month AND payment_date <= v_end_of_month
    GROUP BY payment_date
  )
  SELECT coalesce(
    json_agg(
      json_build_object(
        'date', md.d,
        'total', coalesce(ds.day_total, 0.00)
      ) ORDER BY md.d
    ), '[]'::json
  ) INTO v_daily_earnings
  FROM month_days md
  LEFT JOIN daily_sums ds ON md.d = ds.payment_date;

  -- 4. Peak Single Day in Current Month
  SELECT json_build_object(
    'date', payment_date,
    'total', SUM(amount)
  ) INTO v_peak_day
  FROM private.invoice_payments
  WHERE payment_date >= v_start_of_month AND payment_date <= v_end_of_month
  GROUP BY payment_date
  ORDER BY SUM(amount) DESC
  LIMIT 1;

  IF v_peak_day IS NULL THEN
    v_peak_day := json_build_object('date', NULL, 'total', 0.00);
  END IF;

  RETURN json_build_object(
    'monthly_total', v_monthly_total,
    'prev_month_total', v_prev_month_total,
    'daily_earnings', v_daily_earnings,
    'peak_day', v_peak_day
  );
END;
$$;

REVOKE ALL ON FUNCTION private.get_dashboard_revenue_stats_impl() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_dashboard_revenue_stats_impl() TO authenticated;

CREATE OR REPLACE FUNCTION api.get_dashboard_revenue_stats()
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
AS $$
  SELECT private.get_dashboard_revenue_stats_impl();
$$;

REVOKE ALL ON FUNCTION api.get_dashboard_revenue_stats() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_dashboard_revenue_stats() TO authenticated;
