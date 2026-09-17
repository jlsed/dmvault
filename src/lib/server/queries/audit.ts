import type { SupabaseClient } from '@supabase/supabase-js';
import { z } from 'zod';
import {
	AuditLogSchema,
	AuditLogSeveritySchema,
	DEFAULT_AUDIT_SORTS,
	parseAuditSorts,
	type AuditLog,
	type AuditLogQueryOptions,
	type AuditLogSeverity
} from '$lib/features/audit-logs/types';

export const DEFAULT_AUDIT_LOG_OPTIONS: AuditLogQueryOptions = {
	search: '',
	severity: '',
	eventType: '',
	page: 1,
	pageSize: 10,
	sorts: DEFAULT_AUDIT_SORTS
};

export function sanitizeSearchTerm(term: string): string {
	return term
		.replace(/[%_,()."'\\]/g, ' ')
		.replace(/\s+/g, ' ')
		.trim();
}

export function parseAuditLogQuery(searchParams: URLSearchParams): AuditLogQueryOptions {
	const rawPage = Number.parseInt(searchParams.get('page') ?? '', 10);
	const page = Number.isFinite(rawPage) && rawPage > 0 ? rawPage : DEFAULT_AUDIT_LOG_OPTIONS.page;

	const rawPageSize = Number.parseInt(
		searchParams.get('page_size') ?? searchParams.get('pageSize') ?? '',
		10
	);
	const pageSize =
		Number.isFinite(rawPageSize) && rawPageSize > 0
			? rawPageSize
			: DEFAULT_AUDIT_LOG_OPTIONS.pageSize;

	const searchRaw = searchParams.get('q') ?? searchParams.get('search') ?? '';
	const search = searchRaw.slice(0, 100).trim();

	const rawSeverity = searchParams.get('severity') ?? '';
	const parsedSeverity = AuditLogSeveritySchema.safeParse(rawSeverity);
	const severity: AuditLogSeverity | '' = parsedSeverity.success ? parsedSeverity.data : '';

	const eventType = (searchParams.get('event_type') ?? searchParams.get('eventType') ?? '')
		.slice(0, 100)
		.trim();

	const sortRaw =
		searchParams.get('sort') ?? searchParams.get('sort_by') ?? searchParams.get('sortBy');
	const sorts = parseAuditSorts(sortRaw);

	return {
		search,
		severity,
		eventType,
		page,
		pageSize,
		sorts
	};
}

export interface FetchAuditLogsResult {
	logs: AuditLog[];
	totalCount: number;
	error: string | null;
}

export interface FetchAuditLogsExportResult {
	logs: AuditLog[];
	totalCount: number;
	truncated: boolean;
	error: string | null;
}

/** Hard ceiling for a single audit-trail export (keeps the response bounded). */
export const AUDIT_LOG_EXPORT_MAX_ROWS = 10_000;

/**
 * PostgREST caps one read at 1,000 rows, so an export pages through in chunks
 * of this size rather than issuing one oversized range.
 */
const AUDIT_LOG_EXPORT_CHUNK = 1_000;

interface AuditLogPageResult {
	rows: Record<string, unknown>[];
	count: number;
	error: { message?: string } | null;
}

/** Parses rows one-by-one; corrupt records are skipped and logged. */
function parseAuditLogRows(rows: readonly Record<string, unknown>[]): AuditLog[] {
	const logs: AuditLog[] = [];
	for (const row of rows) {
		const parsed = AuditLogSchema.safeParse(row);
		if (parsed.success) {
			logs.push(parsed.data);
		} else {
			console.warn('Corrupted audit log record skipped:', parsed.error);
		}
	}
	return logs;
}

/**
 * Builds and runs one filtered/sorted page of audit logs. Shared by the
 * paginated view (`fetchAuditLogs`) and the full export
 * (`fetchAuditLogsForExport`) so both honour identical filter semantics.
 */
async function runAuditLogPage(
	supabase: SupabaseClient,
	opts: AuditLogQueryOptions,
	from: number,
	to: number
): Promise<AuditLogPageResult> {
	let query = supabase
		.schema('api')
		.from('audit_logs')
		.select('*, user_profiles(first_name, last_name, role)', { count: 'exact' });

	const term = sanitizeSearchTerm(opts.search);
	if (term) {
		const searchParts = [`details.ilike.%${term}%`, `event_type.ilike.%${term}%`];
		if (z.string().uuid().safeParse(term).success) {
			searchParts.push(`log_id.eq.${term}`);
			searchParts.push(`actor_id.eq.${term}`);
		}
		query = query.or(searchParts.join(','));
	}

	if (opts.severity && opts.severity !== 'all') {
		query = query.eq('severity_level', opts.severity);
	}

	if (opts.eventType) {
		query = query.eq('event_type', opts.eventType);
	}

	const activeSorts = opts.sorts && opts.sorts.length > 0 ? opts.sorts : DEFAULT_AUDIT_SORTS;
	for (const s of activeSorts) {
		query = query.order(s.column, { ascending: s.dir === 'asc' });
	}

	const { data, count, error } = await query.range(from, to);
	if (error) {
		return { rows: [], count: 0, error };
	}
	return { rows: (data ?? []) as Record<string, unknown>[], count: count ?? 0, error: null };
}

export async function fetchAuditLogs(
	supabase: SupabaseClient,
	options: Partial<AuditLogQueryOptions> = {}
): Promise<FetchAuditLogsResult> {
	const opts: AuditLogQueryOptions = {
		...DEFAULT_AUDIT_LOG_OPTIONS,
		...options
	};

	const from = (opts.page - 1) * opts.pageSize;
	const to = opts.page * opts.pageSize - 1;
	const page = await runAuditLogPage(supabase, opts, from, to);

	if (page.error) {
		console.error('Failed to fetch audit logs:', page.error);
		return {
			logs: [],
			totalCount: 0,
			error: page.error.message || 'Failed to fetch audit logs'
		};
	}

	return {
		logs: parseAuditLogRows(page.rows),
		totalCount: page.count,
		error: null
	};
}

/**
 * Collects every audit log matching `options` (same filters + sort as the
 * paginated view) for export, paging internally and stopping at `maxRows`.
 * `truncated` is true when more rows matched than were collected.
 */
export async function fetchAuditLogsForExport(
	supabase: SupabaseClient,
	options: Partial<AuditLogQueryOptions> = {},
	maxRows: number = AUDIT_LOG_EXPORT_MAX_ROWS
): Promise<FetchAuditLogsExportResult> {
	const opts: AuditLogQueryOptions = {
		...DEFAULT_AUDIT_LOG_OPTIONS,
		...options
	};

	const logs: AuditLog[] = [];
	let totalCount = 0;
	let fetched = 0;

	while (fetched < maxRows) {
		const size = Math.min(AUDIT_LOG_EXPORT_CHUNK, maxRows - fetched);
		const page = await runAuditLogPage(supabase, opts, fetched, fetched + size - 1);

		if (page.error) {
			console.error('Failed to fetch audit logs for export:', page.error);
			return {
				logs: [],
				totalCount: 0,
				truncated: false,
				error: page.error.message || 'Failed to fetch audit logs'
			};
		}

		totalCount = page.count;
		// Defensive: never accept more rows than this chunk (or the cap) allowed,
		// so the export cap holds even if the backend over-returns.
		const rows = page.rows.slice(0, size);
		logs.push(...parseAuditLogRows(rows));
		fetched += rows.length;
		if (rows.length < size) break;
	}

	return {
		logs,
		totalCount,
		truncated: totalCount > fetched,
		error: null
	};
}
