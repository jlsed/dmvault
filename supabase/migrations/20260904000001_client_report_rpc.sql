-- Migration: Individual Client Report RPC
-- Adds a fourth two-tier report RPC powering the /reports "Client Report" view:
--   api.get_report_client(p_client_id, p_from, p_to) → single-client portfolio
--   aggregates (profile + filings + billing + deadlines) scoped to one client.
--
-- Follows the same hardened pattern as 20260804000005:
--   * private.get_report_client_impl (SECURITY DEFINER, SET search_path = '',
--     fully qualified refs) with internal permission guards
--   * api.get_report_client (SECURITY INVOKER wrapper, SET search_path = '')
--     — the only REST surface
--   * Aggregates + bounded summary lists only; no raw cross-module rows leak.
--   * Guards: reports.view AND clients.view (the entry point is the client
--     detail page, which already requires clients.view; this prevents a pure
--     reports.view holder from reading application-level detail).
--   * REVOKE ALL FROM PUBLIC/anon; GRANT EXECUTE to authenticated.

CREATE OR REPLACE FUNCTION private.get_report_client_impl(p_client_id uuid, p_from date, p_to date)
RETURNS json
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller_id uuid;
  v_company json;
  v_client json;
  v_total_filings integer;
  v_total_fees numeric(14, 2);
  v_by_type json;
  v_by_status json;
  v_total_invoiced numeric(14, 2);
  v_invoice_count integer;
  v_total_paid numeric(14, 2);
  v_outstanding numeric(14, 2);
  v_deadlines json;
  v_trend json;
BEGIN
  v_caller_id := (SELECT auth.uid());
  IF v_caller_id IS NULL OR NOT private.has_permission(v_caller_id, 'reports.view') THEN
    RAISE EXCEPTION 'Access denied: missing reports.view permission';
  END IF;
  IF NOT private.has_permission(v_caller_id, 'clients.view') THEN
    RAISE EXCEPTION 'Access denied: missing clients.view permission';
  END IF;

  IF p_client_id IS NULL THEN
    RAISE EXCEPTION 'Invalid client id';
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

  -- Client profile header (the report's subject)
  SELECT json_build_object(
    'client_id', c.client_id,
    'is_individual', c.is_individual,
    'first_name', c.first_name,
    'middle_name', c.middle_name,
    'last_name', c.last_name,
    'email', c.email,
    'mobile_number', c.mobile_number,
    'nationality', c.nationality,
    'company_name', c.company_name,
    'tin', c.tin,
    'business_style', c.business_style,
    'registered_address', c.registered_address,
    'created_at', c.created_at
  ) INTO v_client
  FROM private.client_profiles c
  WHERE c.client_id = p_client_id;

  IF v_client IS NULL THEN
    RAISE EXCEPTION 'Client not found';
  END IF;
  -- Current period filings grouped by IP type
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
    WHERE a.client_id = p_client_id
      AND a.filling_date >= p_from AND a.filling_date <= p_to
    GROUP BY t.name
  ) x;

  -- Current period filings grouped by pipeline status
  SELECT coalesce(
    json_agg(
      json_build_object('status', x.status, 'count', x.count)
      ORDER BY x.count DESC, x.status
    ),
    '[]'::json
  ) INTO v_by_status
  FROM (
    SELECT a.status::text AS status, count(*)::integer AS count
    FROM private.ip_applications a
    WHERE a.client_id = p_client_id
      AND a.filling_date >= p_from AND a.filling_date <= p_to
    GROUP BY a.status
  ) x;

  -- Total filings + fees for the period
  SELECT count(*)::integer, coalesce(sum(a.fees), 0)::numeric(14, 2)
  INTO v_total_filings, v_total_fees
  FROM private.ip_applications a
  WHERE a.client_id = p_client_id
    AND a.filling_date >= p_from AND a.filling_date <= p_to;

  -- Billing: total invoiced + invoice count for the period
  SELECT coalesce(sum(i.total_amount), 0)::numeric(14, 2), count(*)::integer
  INTO v_total_invoiced, v_invoice_count
  FROM private.invoices i
  WHERE i.client_id = p_client_id
    AND i.issue_date >= p_from AND i.issue_date <= p_to;

  -- Billing: payments received in the period (joined through invoices)
  SELECT coalesce(sum(p.amount), 0)::numeric(14, 2)
  INTO v_total_paid
  FROM private.invoice_payments p
  JOIN private.invoices i ON i.invoice_id = p.invoice_id
  WHERE i.client_id = p_client_id
    AND p.payment_date >= p_from AND p.payment_date <= p_to;

  -- Outstanding balance: open receivables (net of payments + EWT), all-time.
  -- Draft/Cancelled/Void are excluded and only positive balances count.
  SELECT coalesce(sum(i.total_amount - i.amount_paid - i.ewt_amount), 0)::numeric(14, 2)
  INTO v_outstanding
  FROM private.invoices i
  WHERE i.client_id = p_client_id
    AND i.status NOT IN ('Draft', 'Paid', 'Cancelled', 'Void')
    AND (i.total_amount - i.amount_paid - i.ewt_amount) > 0;

  -- Deadlines falling within the period (bounded summary list)
  SELECT coalesce(
    json_agg(
      json_build_object(
        'application_id', x.application_id,
        'application_number', x.application_number,
        'title_of_invention', x.title_of_invention,
        'type_of_invention', x.type_name,
        'status', x.status,
        'deadline', x.deadline
      )
      ORDER BY x.deadline, x.title_of_invention
    ),
    '[]'::json
  ) INTO v_deadlines
  FROM (
    SELECT a.application_id,
           a.application_number,
           a.title_of_invention,
           coalesce(t.name, 'Uncategorized') AS type_name,
           a.status::text AS status,
           a.deadline::text AS deadline
    FROM private.ip_applications a
    LEFT JOIN private.type_of_invention t ON t.id = a.type_of_invention_id
    WHERE a.client_id = p_client_id
      AND a.deadline >= p_from AND a.deadline <= p_to
    ORDER BY a.deadline, a.title_of_invention
    LIMIT 50
  ) x;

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
    WHERE a.client_id = p_client_id
      AND a.filling_date >= (date_trunc('month', p_to)::date - interval '5 months')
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
    'client', v_client,
    'range', json_build_object('from', p_from, 'to', p_to),
    'current', json_build_object(
      'total_filings', v_total_filings,
      'total_fees', v_total_fees,
      'by_type', v_by_type,
      'by_status', v_by_status
    ),
    'billing', json_build_object(
      'total_invoiced', v_total_invoiced,
      'total_paid', v_total_paid,
      'outstanding_balance', v_outstanding,
      'invoice_count', v_invoice_count
    ),
    'deadlines', v_deadlines,
    'trend', v_trend
  );
END;
$$;

REVOKE ALL ON FUNCTION private.get_report_client_impl(uuid, date, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_report_client_impl(uuid, date, date) TO authenticated;

CREATE OR REPLACE FUNCTION api.get_report_client(p_client_id uuid, p_from date, p_to date)
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT private.get_report_client_impl(p_client_id, p_from, p_to);
$$;

REVOKE ALL ON FUNCTION api.get_report_client(uuid, date, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION api.get_report_client(uuid, date, date) TO authenticated;

