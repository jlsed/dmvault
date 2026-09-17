import { CsvReportBuilder, type CsvCell } from '$lib/features/reports/csv/builder';
import type { AuditLog } from './types';

/**
 * Audit-trail CSV export.
 *
 * Pure, dependency-free serialization shared by the export endpoint (server)
 * and its tests. Kept in the audit-logs feature so the export shape lives next
 * to the type it serializes.
 */

/** Column order of the exported data table (header row). */
export const AUDIT_TRAIL_CSV_COLUMNS = [
	'Timestamp',
	'Event Category',
	'Severity',
	'Actor',
	'Actor Role',
	'Details',
	'IP Address',
	'Location',
	'Changes'
] as const;

export interface AuditTrailExportMeta {
	/** Human-readable generation timestamp (server-side, e.g. "9/17/2026, 3:04:11 PM"). */
	generatedAt: string;
	/** Summary of the active filters, or '' for the unfiltered view. */
	filterSummary: string;
	/** Rows written to the file. */
	rowCount: number;
	/** Rows that matched the filters (>= rowCount when truncated). */
	totalCount: number;
	/** True when more rows matched than `rowCount` captured. */
	truncated: boolean;
}

/** Actor display name from the joined profile, e.g. "Alice Smith". Pure. */
export function formatActor(profile: AuditLog['user_profiles']): string {
	if (!profile) return 'Unknown';
	const name = [profile.first_name, profile.last_name].filter(Boolean).join(' ').trim();
	return name || 'Unknown';
}

/** Actor role label from the joined profile, or '' when absent. Pure. */
export function formatActorRole(profile: AuditLog['user_profiles']): string {
	return profile?.role?.trim() ?? '';
}

/**
 * Flattens a `changes` diff into one cell: `Field: "old" → "new"` entries
 * joined by ` ; `. Strings are quoted, scalars printed raw, and non-scalars
 * JSON-encoded so nothing is lost. Pure.
 */
export function formatChanges(changes: AuditLog['changes']): string {
	if (!changes) return '';
	return Object.entries(changes)
		.map(([field, diff]) => `${field}: ${scalarize(diff.old)} → ${scalarize(diff.new)}`)
		.join(' ; ');
}

function scalarize(value: unknown): string {
	if (value === null || value === undefined) return '';
	if (typeof value === 'string') return `"${value}"`;
	if (typeof value === 'number' || typeof value === 'boolean') return String(value);
	return JSON.stringify(value);
}

/** Human-readable filter summary for the preamble + audit entry. Pure. */
export function describeAuditFilters(opts: {
	search: string;
	severity: string;
	eventType: string;
}): string {
	const parts: string[] = [];
	if (opts.search) parts.push(`search "${opts.search}"`);
	if (opts.severity && opts.severity !== 'all') parts.push(`severity ${opts.severity}`);
	if (opts.eventType) parts.push(`event "${opts.eventType}"`);
	return parts.join(', ');
}

/** `dmvault-audit-trail-<YYYY-MM-DD>-<HHmmss>.csv` for a given moment. Pure. */
export function auditTrailFilename(date: Date): string {
	const pad = (value: number): string => String(value).padStart(2, '0');
	const stamp =
		`${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}` +
		`-${pad(date.getHours())}${pad(date.getMinutes())}${pad(date.getSeconds())}`;
	return `dmvault-audit-trail-${stamp}.csv`;
}

/**
 * Serializes the filtered audit trail to an RFC 4180 CSV string: a
 * reports-style preamble (title + provenance) followed by the data table, and
 * a trailing note when the export hit its row cap.
 */
export function buildAuditTrailCsv(logs: readonly AuditLog[], meta: AuditTrailExportMeta): string {
	const csv = new CsvReportBuilder();

	// Preamble: provenance before the machine-parseable table.
	csv.addRow(['Audit Trail Export']);
	csv.addRow(['Generated', meta.generatedAt]);
	csv.addRow(['Filters', meta.filterSummary || 'None (all events)']);
	csv.addRow(['Rows', `${meta.rowCount} of ${meta.totalCount}`]);
	csv.addBlank();

	// Data table: one row per event.
	csv.addRow([...AUDIT_TRAIL_CSV_COLUMNS]);
	for (const log of logs) {
		const cells: CsvCell[] = [
			log.timestamp,
			log.event_type,
			log.severity_level,
			formatActor(log.user_profiles),
			formatActorRole(log.user_profiles),
			log.details,
			log.ip_address ?? '',
			log.ip_location ?? '',
			formatChanges(log.changes)
		];
		csv.addRow(cells);
	}

	if (meta.truncated) {
		csv.addBlank();
		csv.addRow([
			`Export truncated at ${meta.rowCount} of ${meta.totalCount} matching events. ` +
				'Narrow the filters to capture the remainder.'
		]);
	}

	return csv.serialize();
}
