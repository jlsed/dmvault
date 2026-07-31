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

export async function fetchAuditLogs(
	supabase: SupabaseClient,
	options: Partial<AuditLogQueryOptions> = {}
): Promise<FetchAuditLogsResult> {
	const opts: AuditLogQueryOptions = {
		...DEFAULT_AUDIT_LOG_OPTIONS,
		...options
	};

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

	const from = (opts.page - 1) * opts.pageSize;
	const to = opts.page * opts.pageSize - 1;
	query = query.range(from, to);

	const { data, count, error } = await query;

	if (error) {
		console.error('Failed to fetch audit logs:', error);
		return {
			logs: [],
			totalCount: 0,
			error: error.message || 'Failed to fetch audit logs'
		};
	}

	const logs: AuditLog[] = [];
	for (const row of data ?? []) {
		const parsed = AuditLogSchema.safeParse(row);
		if (parsed.success) {
			logs.push(parsed.data);
		} else {
			console.warn('Corrupted audit log record skipped:', parsed.error);
		}
	}

	return {
		logs,
		totalCount: count ?? 0,
		error: null
	};
}
