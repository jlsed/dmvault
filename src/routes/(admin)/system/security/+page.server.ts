import { isIP } from 'node:net';
import { error, fail } from '@sveltejs/kit';
import { superValidate } from 'sveltekit-superforms';
import { zod4 as zod } from 'sveltekit-superforms/adapters';
import type { Actions, PageServerLoad } from './$types';
import { hasPermission } from '$lib/constants/permissions';
import { UnblockIpSchema } from '$lib/features/security/types';
import { fetchBlockedIpEntries } from '$lib/server/queries/blocked-ips';
import { invalidateBlockedIpCache } from '$lib/server/services/blocked-ip';
import {
	PERMISSIONS_UNAVAILABLE_MESSAGE,
	verifyPermissions
} from '$lib/server/services/permissions';
import { normalizeIp } from '$lib/utils/ip';

export const load = (async ({ depends, locals: { supabase } }) => {
	depends('app:security');

	// 503 means "could not verify", 403 means "verified denial". RLS/RPC guards
	// remain the enforcement layer; this only chooses the page error.
	const check = await verifyPermissions(supabase);
	if (check.status === 'unavailable') error(503, PERMISSIONS_UNAVAILABLE_MESSAGE);
	if (!hasPermission(check.permissions, 'security.view')) {
		error(403, 'You do not have permission to view the Security page.');
	}

	const { entries, error: loadError } = await fetchBlockedIpEntries(supabase);

	return {
		entries,
		loadError,
		canUnban: hasPermission(check.permissions, 'security.ip_unban')
	};
}) satisfies PageServerLoad;

export const actions = {
	unblockIp: async ({ request, locals: { supabase, safeGetSession }, getClientAddress }) => {
		const check = await verifyPermissions(supabase);
		if (check.status === 'unavailable') {
			return fail(503, { message: PERMISSIONS_UNAVAILABLE_MESSAGE });
		}
		if (!hasPermission(check.permissions, 'security.ip_unban')) {
			return fail(403, { message: 'You do not have permission to unblock IP addresses.' });
		}

		const { session } = await safeGetSession();
		if (!session) {
			return fail(401, { message: 'Your session has expired. Sign in again.' });
		}

		const form = await superValidate(request, zod(UnblockIpSchema));
		if (!form.valid) {
			return fail(400, { message: 'Invalid unblock request.' });
		}

		let actorIp: string;
		try {
			actorIp = normalizeIp(getClientAddress());
		} catch {
			return fail(400, { message: 'Could not verify your IP address. Try again.' });
		}
		if (isIP(actorIp) === 0) {
			return fail(400, { message: 'Could not verify your IP address. Try again.' });
		}

		const { data, error: rpcError } = await supabase.schema('api').rpc('unblock_ip', {
			p_block_id: form.data.block_id,
			p_actor_ip: actorIp
		});

		if (rpcError) {
			console.error('Failed to unblock IP:', rpcError);
			return fail(500, { message: 'Failed to unblock IP address.' });
		}

		const status = (data as { status?: string } | null)?.status;
		switch (status) {
			case 'unblocked':
				invalidateBlockedIpCache();
				return { success: true, message: 'IP address unblocked.' };
			case 'not_found':
				return fail(404, { message: 'This blocked IP no longer exists.' });
			case 'actor_ip_unavailable':
				return fail(400, { message: 'Could not verify your IP address. Try again.' });
			default:
				console.error('Unexpected unblock_ip response:', data);
				return fail(500, { message: 'Failed to unblock IP address.' });
		}
	}
} satisfies Actions;
