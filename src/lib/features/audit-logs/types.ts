import { z } from 'zod';

export const AuditLogSeveritySchema = z.enum(['warning', 'danger', 'neutral', 'notice']);
export type AuditLogSeverity = z.infer<typeof AuditLogSeveritySchema>;

/** Standard successful-login event; also the source of login IP history. */
export const LOGGED_IN_EVENT_TYPE = 'Logged In';
/** Warning appended when a login IP differs from the account's previous login. */
export const NEW_IP_LOGIN_EVENT_TYPE = 'Login From New IP';

export const AuditLogSchema = z.object({
	log_id: z.string().uuid(),
	actor_id: z.string().uuid().nullable(),
	details: z.string(),
	severity_level: AuditLogSeveritySchema,
	ip_address: z.string().nullable(),
	/**
	 * GeoIP label for `ip_address` (e.g. "Seoul, South Korea"). Not a DB
	 * column — enriched server-side in the page load via ipwho.is.
	 */
	ip_location: z.string().nullable().optional(),
	event_type: z.string(),
	changes: z
		.record(
			z.string(),
			z.object({
				old: z.unknown(),
				new: z.unknown()
			})
		)
		.nullable()
		.optional(),
	timestamp: z.string(),
	user_profiles: z
		.object({
			first_name: z.string().nullable(),
			last_name: z.string().nullable(),
			role: z.string().nullable()
		})
		.nullable()
		.optional()
});

export type AuditLog = z.infer<typeof AuditLogSchema>;

/**
 * Realtime envelope pushed by the `private.broadcast_audit_log()` trigger
 * over the shared private channel (`audit-logs`). Slim by design, so no
 * `changes` diff (can be large); the page re-fetches rows through its
 * server load on arrival.
 */
export const AuditLogBroadcastSchema = z.object({
	event: z.literal('new_audit_log'),
	payload: z.object({
		log_id: z.string().uuid(),
		event_type: z.string(),
		severity_level: AuditLogSeveritySchema,
		details: z.string(),
		timestamp: z.string()
	})
});

export type AuditLogBroadcast = z.infer<typeof AuditLogBroadcastSchema>;

export const AUDIT_SORTABLE_COLUMNS = [
	'timestamp',
	'severity_level',
	'event_type',
	'details'
] as const;
export type AuditLogSortColumn = (typeof AUDIT_SORTABLE_COLUMNS)[number];
export type SortDirection = 'asc' | 'desc';

export interface AuditLogSort {
	column: AuditLogSortColumn;
	dir: SortDirection;
}

export const DEFAULT_AUDIT_SORTS: AuditLogSort[] = [{ column: 'timestamp', dir: 'desc' }];

export const AUDIT_SORTABLE_COLUMN_LABELS: Record<AuditLogSortColumn, string> = {
	timestamp: 'Timestamp',
	severity_level: 'Severity',
	event_type: 'Event Category',
	details: 'Description'
};

export function serializeAuditSorts(sorts: AuditLogSort[]): string | null {
	if (sorts.length === 0) return null;
	const serialized = sorts.map((s) => `${s.column}:${s.dir}`).join(',');
	const fallback = DEFAULT_AUDIT_SORTS.map((s) => `${s.column}:${s.dir}`).join(',');
	return serialized === fallback ? null : serialized;
}

export function parseAuditSorts(raw: string | null): AuditLogSort[] {
	if (!raw) return DEFAULT_AUDIT_SORTS;
	const parts = raw.split(',');
	const result: AuditLogSort[] = [];

	for (const part of parts) {
		const [columnRaw, dirRaw] = part.split(':');
		if (AUDIT_SORTABLE_COLUMNS.includes(columnRaw as AuditLogSortColumn)) {
			const dir: SortDirection = dirRaw === 'asc' ? 'asc' : 'desc';
			if (!result.some((s) => s.column === columnRaw)) {
				result.push({ column: columnRaw as AuditLogSortColumn, dir });
			}
		}
	}

	return result.length > 0 ? result : DEFAULT_AUDIT_SORTS;
}

// ─── Multi-value filter helpers ───────────────────────────────────────────────

/**
 * Sentinel `actor` value matching trail entries with no actor
 * (`actor_id IS NULL`) — automation, cron, and break-glass events.
 */
export const AUDIT_ACTOR_SYSTEM = 'system';

/** Joins a multi-value filter into one comma-separated param, or null when empty. */
export function serializeMulti(values: readonly string[]): string | null {
	return values.length > 0 ? values.join(',') : null;
}

/** Splits a comma-separated filter param into unique, trimmed, non-empty values. */
export function parseMulti(raw: string | null | undefined): string[] {
	if (!raw) return [];
	const values = raw
		.split(',')
		.map((value) => value.trim())
		.filter(Boolean);
	return [...new Set(values)];
}

/** Event-category option for the filter picker, sourced from the trail itself. */
export interface AuditLogEventTypeOption {
	event_type: string;
	event_count: number;
}

/** Actor option for the filter picker. `actor_id = null` renders as "System". */
export interface AuditLogActorOption {
	actor_id: string | null;
	full_name: string;
}

export const AuditLogFilterSchema = z.object({
	search: z.string().default(''),
	severities: z.array(AuditLogSeveritySchema).default([]),
	eventTypes: z.array(z.string()).default([]),
	actors: z.array(z.string()).default([]),
	from: z.string().default(''),
	to: z.string().default(''),
	page: z.number().int().positive().default(1),
	pageSize: z.number().int().positive().default(10),
	sorts: z.array(z.custom<AuditLogSort>()).default(DEFAULT_AUDIT_SORTS)
});

export type AuditLogFilter = z.infer<typeof AuditLogFilterSchema>;
export type AuditLogQueryOptions = AuditLogFilter;
