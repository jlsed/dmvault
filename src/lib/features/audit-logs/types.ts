import { z } from 'zod';

export const AuditLogSeveritySchema = z.enum(['warning', 'danger', 'neutral', 'notice']);
export type AuditLogSeverity = z.infer<typeof AuditLogSeveritySchema>;

export const AuditLogSchema = z.object({
	log_id: z.string().uuid(),
	actor_id: z.string().uuid().nullable(),
	details: z.string(),
	severity_level: AuditLogSeveritySchema,
	ip_address: z.string().nullable(),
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

export const AuditLogFilterSchema = z.object({
	search: z.string().optional().default(''),
	severity: z
		.union([AuditLogSeveritySchema, z.literal('all'), z.literal('')])
		.optional()
		.default(''),
	eventType: z.string().optional().default(''),
	page: z.number().int().positive().default(1),
	pageSize: z.number().int().positive().default(10),
	sorts: z.array(z.custom<AuditLogSort>()).default(DEFAULT_AUDIT_SORTS)
});

export type AuditLogFilter = z.infer<typeof AuditLogFilterSchema>;
export type AuditLogQueryOptions = AuditLogFilter;
