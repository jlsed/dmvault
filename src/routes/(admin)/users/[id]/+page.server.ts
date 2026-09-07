import { fail } from '@sveltejs/kit';
import { z } from 'zod';
import type { Actions, PageServerLoad } from './$types';
import type { SupabaseClient } from '@supabase/supabase-js';
import {
	UpdateUserSchema,
	getUserDisplayName,
	type RoleWithPermissions
} from '$lib/features/users/types';
import {
	buildUserEditData,
	canEditTargetRole,
	computeUserChanges,
	groupUserActivity
} from '$lib/features/users/profile';
import { hasPermission } from '$lib/constants/permissions';
import {
	fetchRolesWithPermissions,
	fetchUserActivity,
	fetchUserProfileDetail
} from '$lib/server/queries/users';
import { insertAuditLog } from '$lib/server/services/audit';
import { formatName } from '$lib/utils/formatter';
import { firstMarkupField } from '$lib/utils/input-injection';

const UserIdSchema = z.uuid();

/** Re-checks a permission inside every action (load's gates are not enough). */
async function callerHasPermission(
	supabase: SupabaseClient,
	key: Parameters<typeof hasPermission>[1]
): Promise<boolean> {
	const { data: permissions } = await supabase.schema('api').rpc('get_my_permissions');
	return hasPermission(permissions ?? [], key);
}

/** Caller display name for audit entries (falls back to the session email). */
async function resolveActorName(
	supabase: SupabaseClient,
	fallbackEmail: string | undefined
): Promise<{ name: string; role: string }> {
	const { data: actorRows } = await supabase.schema('api').rpc('get_my_profile');
	const actor = Array.isArray(actorRows) ? actorRows[0] : actorRows;
	return {
		name: actor
			? formatName(actor.first_name ?? '', actor.middle_name, actor.last_name ?? '')
			: (fallbackEmail ?? 'Unknown'),
		role: (actor?.role as string | undefined) ?? ''
	};
}

function clientIp(getClientAddress: () => string): string {
	const ip = getClientAddress();
	return ip === '::1' ? '127.0.0.1' : ip;
}

export const load = (async ({ params, parent, locals: { supabase } }) => {
	const { target, can } = await parent();

	// Role options for the edit form's Select. fetchRolesWithPermissions is
	// gated by users.create; users.edit holders without it fall back to the
	// target's current role only (they can't reassign roles anyway unless
	// they are System Admins, who hold every permission).
	let availableRoles: string[] = [target.role];
	try {
		const roles: RoleWithPermissions[] = await fetchRolesWithPermissions(supabase);
		if (roles.length > 0) availableRoles = roles.map((r) => r.name);
	} catch {
		// Fall back to current-role-only (documented above).
	}

	// Security summary: the target's own activity. RLS returns zero rows
	// without audit_logs.view, checked first so the UI can show a locked
	// state instead of a misleading empty feed.
	const activity = can.viewActivity
		? groupUserActivity(await fetchUserActivity(supabase, params.id))
		: null;

	return { availableRoles, activity };
}) satisfies PageServerLoad;

export const actions = {
	/**
	 * Saves profile edits. users.edit gate + strict zod (mass-assignment
	 * guard) + server-computed audit diff. Role rules (user decision):
	 * only System Admins may change ANY user's role, and a System Admin can
	 * never change their OWN role (self-demotion lockout guard). Status
	 * changes here are same-account; the dedicated setUserStatus action
	 * carries the self-archive guard.
	 */
	saveUser: async ({ params, request, locals: { supabase, safeGetSession }, getClientAddress }) => {
		const { session } = await safeGetSession();
		if (!session) return fail(401, { saveError: 'Unauthorized.' });
		if (!(await callerHasPermission(supabase, 'users.edit'))) {
			return fail(403, { saveError: 'You do not have permission to edit users.' });
		}

		const userId = UserIdSchema.safeParse(params.id);
		if (!userId.success) return fail(404, { saveError: 'User not found.' });

		const formData = await request.formData();
		let rawPayload: unknown;
		try {
			rawPayload = JSON.parse(String(formData.get('payload') ?? ''));
		} catch {
			return fail(400, { saveError: 'Invalid update payload format.' });
		}

		const parsedPayload = UpdateUserSchema.safeParse(rawPayload);
		if (!parsedPayload.success) {
			const issue = parsedPayload.error.issues[0];
			const field = issue?.path.join('.') || 'payload';
			return fail(400, { saveError: `Invalid ${field}: ${issue?.message ?? 'invalid value'}` });
		}
		const payload = parsedPayload.data;

		const target = await fetchUserProfileDetail(supabase, userId.data);
		if (!target) return fail(404, { saveError: 'User not found.' });

		const actor = await resolveActorName(supabase, session.user.email);
		const ipAddress = clientIp(getClientAddress);

		// Reject HTML/script markup before any database write (defense-in-depth on
		// top of Svelte auto-escaping); mirrors the account/settings, client,
		// application, users/add and invoices guards.
		const markupFields: Array<[string, string]> = [
			['first_name', payload.first_name],
			['middle_name', payload.middle_name ?? ''],
			['last_name', payload.last_name],
			['contact_number', payload.contact_number ?? ''],
			['address', payload.address ?? '']
		];
		const markup = firstMarkupField(markupFields);
		if (markup) {
			await insertAuditLog(supabase, {
				actorId: session.user.id,
				details: `${actor.name} attempted input injection (${markup.kind}) in "${markup.field}": "${markup.snippet}"`,
				severityLevel: 'warning',
				ipAddress,
				eventType: 'Input Injection Attempt'
			});
			return fail(400, { saveError: `"${markup.field}" contains disallowed HTML/script content.` });
		}

		// Role-change rules: System Admin only, never their own account.
		if (payload.role !== target.role) {
			if (!canEditTargetRole({ id: session.user.id, role: actor.role }, target.user_id)) {
				return fail(403, {
					saveError:
						session.user.id === target.user_id
							? 'You cannot change your own role.'
							: 'Only System Admins can change user roles.'
				});
			}
		}

		const changes = computeUserChanges(buildUserEditData(target), {
			first_name: payload.first_name,
			last_name: payload.last_name,
			middle_name: payload.middle_name ?? '',
			role: payload.role,
			contact_number: payload.contact_number ?? '',
			address: payload.address ?? '',
			is_active: payload.is_active
		});

		if (!changes) {
			return { success: true, changed: false };
		}

		// RLS-enforced write via the caller's own client (users.edit policy).
		const { error: updateError } = await supabase
			.schema('api')
			.from('user_profiles')
			.update({
				first_name: payload.first_name,
				last_name: payload.last_name,
				middle_name: payload.middle_name,
				role: payload.role,
				contact_number: payload.contact_number,
				address: payload.address,
				is_active: payload.is_active
			})
			.eq('user_id', userId.data);

		if (updateError) {
			console.error('Save user error:', updateError);
			return fail(500, { saveError: 'Failed to save user changes.' });
		}

		await insertAuditLog(supabase, {
			actorId: session.user.id,
			details: `${actor.name} edited account ${getUserDisplayName(target)} (${target.email ?? userId.data})`,
			changes,
			severityLevel: 'notice',
			ipAddress,
			eventType: 'Edited Account'
		});

		return { success: true, changed: true };
	},

	/**
	 * Archives or restores the account via the actions toolbar button.
	 * users.archive gate; an admin can never archive their OWN account
	 * (lockout guard). Audit-logged, the legacy system archived silently.
	 */
	setUserStatus: async ({
		params,
		request,
		locals: { supabase, safeGetSession },
		getClientAddress
	}) => {
		const { session } = await safeGetSession();
		if (!session) return fail(401, { statusError: 'Unauthorized.' });
		if (!(await callerHasPermission(supabase, 'users.archive'))) {
			return fail(403, { statusError: 'You do not have permission to archive users.' });
		}

		const userId = UserIdSchema.safeParse(params.id);
		if (!userId.success) return fail(404, { statusError: 'User not found.' });
		if (userId.data === session.user.id) {
			return fail(400, { statusError: 'You cannot archive your own account.' });
		}

		const formData = await request.formData();
		const parsedStatus = z.enum(['active', 'archived']).safeParse(formData.get('status'));
		if (!parsedStatus.success) return fail(400, { statusError: 'Invalid status.' });
		const isActive = parsedStatus.data === 'active';

		const target = await fetchUserProfileDetail(supabase, userId.data);
		if (!target) return fail(404, { statusError: 'User not found.' });
		if (target.is_active === isActive) {
			return { success: true, changed: false };
		}

		const { error: updateError } = await supabase
			.schema('api')
			.from('user_profiles')
			.update({ is_active: isActive })
			.eq('user_id', userId.data);

		if (updateError) {
			console.error('Set user status error:', updateError);
			return fail(500, {
				statusError: `Failed to ${isActive ? 'restore' : 'archive'} the account.`
			});
		}

		const actor = await resolveActorName(supabase, session.user.email);
		await insertAuditLog(supabase, {
			actorId: session.user.id,
			details: `${actor.name} ${isActive ? 'restored' : 'archived'} account ${getUserDisplayName(target)} (${target.email ?? userId.data})`,
			severityLevel: isActive ? 'notice' : 'warning',
			ipAddress: clientIp(getClientAddress),
			eventType: isActive ? 'Restored Account' : 'Archived Account',
			changes: {
				'Account Status': {
					old: target.is_active ? 'Active' : 'Archived',
					new: isActive ? 'Active' : 'Archived'
				}
			}
		});

		return { success: true, changed: true };
	}
} satisfies Actions;
