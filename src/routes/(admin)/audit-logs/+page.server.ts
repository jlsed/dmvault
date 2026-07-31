import { error } from '@sveltejs/kit';
import type { PageServerLoad } from './$types';
import { hasPermission } from '$lib/constants/permissions';
import { fetchAuditLogs, parseAuditLogQuery } from '$lib/server/queries/audit';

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

	if (permError) {
		console.error('Failed to load user permissions:', permError);
	}

	const permissions = userPermissions ?? [];
	if (!hasPermission(permissions, 'audit_logs.view')) {
		error(403, 'Unauthorized access to audit logs');
	}

	const parsedOptions = parseAuditLogQuery(url.searchParams);
	const [result, statsResult] = await Promise.all([
		fetchAuditLogs(supabase, parsedOptions),
		supabase.schema('api').rpc('get_audit_log_stats')
	]);

	const stats: AuditLogStats = (statsResult.data as AuditLogStats) ?? {
		total_events: 0,
		security_alerts: 0,
		system_warnings: 0,
		verified_hashes: 0
	};

	return {
		logs: result.logs,
		totalCount: result.totalCount,
		page: parsedOptions.page,
		pageSize: parsedOptions.pageSize,
		filters: parsedOptions,
		permissions,
		stats,
		error: result.error
	};
}) satisfies PageServerLoad;
