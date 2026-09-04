import type { SupabaseClient } from '@supabase/supabase-js';
import { z } from 'zod';
import {
	AuditReportSchema,
	ClientReportSchema,
	ClientStatsReportSchema,
	FilingsReportSchema,
	REPORT_TYPES,
	type AuditReport,
	type ClientReport,
	type ClientStatsReport,
	type FilingsReport,
	type ReportRange,
	type ReportType
} from '$lib/features/reports/types';
import { getPresetRange, REPORT_PRESETS, type ReportPreset } from '$lib/features/reports/presets';

export interface ReportQuery {
	report: ReportType;
	preset: ReportPreset;
	/** 'YYYY-MM' - only meaningful when preset = 'specific-month'. */
	month: string | null;
	/** Explicit bounds - only meaningful when preset = 'custom'. */
	from: string | null;
	to: string | null;
	/** Client UUID - only meaningful when report = 'client'. */
	client: string | null;
	/** Resolved effective range (falls back to this month on bad input). */
	range: ReportRange;
}

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const MONTH_RE = /^\d{4}-\d{2}$/;

/** Parses & validates the reports URL search params. Pure. */
export function parseReportQuery(searchParams: URLSearchParams, today: Date): ReportQuery {
	const rawReport = searchParams.get('report') ?? '';
	const report = (REPORT_TYPES as readonly string[]).includes(rawReport)
		? (rawReport as ReportType)
		: 'filings';

	const rawPreset = searchParams.get('preset') ?? '';
	const preset = (REPORT_PRESETS as readonly string[]).includes(rawPreset)
		? (rawPreset as ReportPreset)
		: 'this-month';

	const rawMonth = searchParams.get('month') ?? '';
	const month = MONTH_RE.test(rawMonth) ? rawMonth : null;

	const rawFrom = searchParams.get('from') ?? '';
	const from = DATE_RE.test(rawFrom) ? rawFrom : null;
	const rawTo = searchParams.get('to') ?? '';
	const to = DATE_RE.test(rawTo) ? rawTo : null;

	const rawClient = searchParams.get('client') ?? '';
	const client = z.uuid().safeParse(rawClient).success ? rawClient : null;

	const range =
		getPresetRange(preset, today, { monthKey: month, from, to }) ??
		// Unresolvable preset inputs (e.g. specific-month without a month) - fall
		// back to the default window rather than erroring the page.
		(getPresetRange('this-month', today) as ReportRange);

	return { report, preset, month, from, to, client, range };
}

/** Monthly Filing Report aggregates (gated by reports.view inside the RPC). */
export async function fetchFilingsReport(
	supabase: SupabaseClient,
	range: ReportRange
): Promise<FilingsReport> {
	const { data, error } = await supabase
		.schema('api')
		.rpc('get_report_filings', { p_from: range.from, p_to: range.to });
	if (error) throw new Error(error.message);
	return FilingsReportSchema.parse(data);
}

/** Client Statistics aggregates (all-time, period-independent). */
export async function fetchClientStatsReport(supabase: SupabaseClient): Promise<ClientStatsReport> {
	const { data, error } = await supabase.schema('api').rpc('get_report_client_stats');
	if (error) throw new Error(error.message);
	return ClientStatsReportSchema.parse(data);
}

/** Data Integrity & Security aggregates (reports.view + audit_logs.view). */
export async function fetchAuditReport(
	supabase: SupabaseClient,
	range: ReportRange
): Promise<AuditReport> {
	const { data, error } = await supabase
		.schema('api')
		.rpc('get_report_audit', { p_from: range.from, p_to: range.to });
	if (error) throw new Error(error.message);
	return AuditReportSchema.parse(data);
}

/** Individual Client Report (reports.view + clients.view, scoped to one client). */
export async function fetchClientReport(
	supabase: SupabaseClient,
	clientId: string,
	range: ReportRange
): Promise<ClientReport> {
	const { data, error } = await supabase.schema('api').rpc('get_report_client', {
		p_client_id: clientId,
		p_from: range.from,
		p_to: range.to
	});
	if (error) throw new Error(error.message);
	return ClientReportSchema.parse(data);
}
