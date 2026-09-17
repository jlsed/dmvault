import { error } from '@sveltejs/kit';
import type { PageServerLoad } from './$types';
import { hasPermission } from '$lib/constants/permissions';
import {
	fetchAuditLogActors,
	fetchAuditLogEventTypes,
	fetchAuditLogs,
	parseAuditLogQuery
} from '$lib/server/queries/audit';
import { resolveIpLocations } from '$lib/server/services/geoip';

export interface AuditLogStats {
	total_events: number;
	security_alerts: number;
	system_warnings: number;
	verified_hashes: number;
}

export const load = (async ({ url, depends, locals: { supabase } }) => {
	depends('db:audit-logs');

	const { data: userPermissions, error: permError } = await supabase
		.schema('api')
		.rpc('get_my_permissions');

	// Distinguish "could not verify" from "verified: denied". A transport
	// failure (e.g. an undici ConnectTimeoutError on a Supabase blip) must not
	// surface as 403 — that reads as a permission decision and hides the real
	// cause. 503 is honest and retryable; RLS still gates the actual data.
	// (The `(admin)` layout guard is fail-open for the same reason.)
	if (permError) {
		console.error('Failed to load user permissions:', permError);
		error(
			503,
			'Could not verify your permissions because the audit service is temporarily unavailable. Please retry.'
		);
	}

	const permissions = userPermissions ?? [];
	if (!hasPermission(permissions, 'audit_logs.view')) {
		error(403, 'Unauthorized access to audit logs');
	}

	const parsedOptions = parseAuditLogQuery(url.searchParams);
	const [result, statsResult, eventTypeOptions, actorOptions] = await Promise.all([
		fetchAuditLogs(supabase, parsedOptions),
		supabase.schema('api').rpc('get_audit_log_stats'),
		// Filter vocabularies derived from the trail itself (audit_logs.view-gated).
		fetchAuditLogEventTypes(supabase),
		fetchAuditLogActors(supabase)
	]);

	// GeoIP enrichment is best-effort: each unique IP resolves via ipwho.is
	// with a hard timeout, so a slow lookup never blocks the page.
	const locations = await resolveIpLocations(result.logs.map((log) => log.ip_address));
	const logs = result.logs.map((log) => ({
		...log,
		ip_location: log.ip_address ? (locations.get(log.ip_address) ?? null) : null
	}));

	const stats: AuditLogStats = (statsResult.data as AuditLogStats) ?? {
		total_events: 0,
		security_alerts: 0,
		system_warnings: 0,
		verified_hashes: 0
	};

	return {
		logs,
		totalCount: result.totalCount,
		page: parsedOptions.page,
		pageSize: parsedOptions.pageSize,
		filters: parsedOptions,
		eventTypeOptions,
		actorOptions,
		permissions,
		stats,
		error: result.error
	};
}) satisfies PageServerLoad;
