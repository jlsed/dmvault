import type { PageServerLoad } from './$types';
import { error } from '@sveltejs/kit';
import { hasPermission } from '$lib/constants/permissions';
import { fetchSystemHealth } from '$lib/server/queries/system-health';
import { fetchSpeedVitals, fetchWebAnalytics } from '$lib/server/services/vercel-analytics';

const ANALYTICS_WINDOW_DAYS = 7;

export const load = (async ({ depends, locals: { supabase } }) => {
	depends('app:system-health');

	const { data: permissions } = await supabase.schema('api').rpc('get_my_permissions');
	if (!hasPermission(permissions ?? [], 'system.health')) {
		throw error(403, 'You do not have permission to view system health.');
	}

	const [health, analytics, vitals] = await Promise.all([
		fetchSystemHealth(supabase),
		fetchWebAnalytics(ANALYTICS_WINDOW_DAYS),
		fetchSpeedVitals(ANALYTICS_WINDOW_DAYS)
	]);

	return {
		health,
		analytics: { ...analytics, vitals }
	};
}) satisfies PageServerLoad;
