import type { SupabaseClient } from '@supabase/supabase-js';

export type AuditSeverity = 'warning' | 'danger' | 'neutral' | 'notice';

export interface InsertAuditLogParams {
	actorId: string;
	details: string;
	changes?: Record<string, { old: unknown; new: unknown }> | null;
	severityLevel?: AuditSeverity;
	ipAddress?: string | null;
	eventType: string;
}

/**
 * Inserts an audit log entry via the `api.audit_logs` view.
 * RLS requires `actor_id` to equal the caller's own user id.
 */
export async function insertAuditLog(
	supabase: SupabaseClient,
	params: InsertAuditLogParams
): Promise<void> {
	const { error } = await supabase
		.schema('api')
		.from('audit_logs')
		.insert({
			actor_id: params.actorId,
			details: params.details,
			changes: params.changes ?? null,
			severity_level: params.severityLevel ?? 'neutral',
			ip_address: params.ipAddress ?? null,
			event_type: params.eventType
		});

	if (error) {
		console.error('Failed to insert audit log:', error);
	}
}
