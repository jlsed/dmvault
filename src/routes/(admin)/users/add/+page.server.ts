import { error, fail } from '@sveltejs/kit';
import { message, superValidate } from 'sveltekit-superforms';
import { zod4 as zod } from 'sveltekit-superforms/adapters';
import type { Actions, PageServerLoad } from './$types';
import { AddUserFormSchema } from '$lib/features/users/types';
import { fetchRolesWithPermissions } from '$lib/server/queries/users';
import { createServiceClient } from '$lib/server/supabase/admin';
import { insertAuditLog } from '$lib/server/services/audit';
import { hasPermission } from '$lib/constants/permissions';
import { formatName } from '$lib/utils/formatter';

export const load = (async ({ locals: { supabase } }) => {
	// Only users.create holders may open the invite form (UI hides the entry
	// point too; this is the server-side backstop).
	const { data: permissions } = await supabase.schema('api').rpc('get_my_permissions');
	if (!hasPermission(permissions ?? [], 'users.create')) {
		error(403, 'You do not have permission to invite users.');
	}

	let roles = [];
	try {
		roles = await fetchRolesWithPermissions(supabase);
	} catch {
		// Role cards are required to submit — surface the failure loudly.
		error(500, 'Failed to load roles. Please try again later.');
	}

	return {
		roles,
		form: await superValidate(zod(AddUserFormSchema))
	};
}) satisfies PageServerLoad;

export const actions = {
	inviteUser: async ({ request, url, locals: { supabase, safeGetSession }, getClientAddress }) => {
		const { session } = await safeGetSession();
		if (!session) return fail(401, { error: 'Unauthorized.' });

		const { data: permissions } = await supabase.schema('api').rpc('get_my_permissions');
		if (!hasPermission(permissions ?? [], 'users.create')) {
			return fail(403, { error: 'You do not have permission to invite users.' });
		}

		const form = await superValidate(request, zod(AddUserFormSchema));
		if (!form.valid) return fail(400, { form });

		// Only System Admins may grant the System Admin role (mirrors the
		// legacy editRole restriction — prevents privilege escalation chains).
		if (form.data.role === 'System Admin') {
			const { data: callerProfile } = await supabase.schema('api').rpc('get_my_profile');
			const caller = Array.isArray(callerProfile) ? callerProfile[0] : callerProfile;
			if (caller?.role !== 'System Admin') {
				return message(form, 'You are not authorized to assign the System Admin role.', {
					status: 403
				});
			}
		}

		// The role must exist — otherwise the profile write fails on the FK.
		let roles;
		try {
			roles = await fetchRolesWithPermissions(supabase);
		} catch {
			return message(form, 'Failed to verify roles. Please try again.', { status: 500 });
		}
		if (!roles.some((r) => r.name === form.data.role)) {
			return message(form, 'The selected role no longer exists.', { status: 400 });
		}

		// Inviting is a privileged auth-admin operation; the service client is
		// required (no end-user credentials can call auth.admin).
		const admin = createServiceClient();
		const redirectTo = `${url.origin}/auth/callback`;
		const { data: authData, error: authError } = await admin.auth.admin.inviteUserByEmail(
			form.data.email,
			{ redirectTo }
		);

		if (authError) {
			console.error('Invite error:', authError);
			return message(form, authError.message, { status: 400 });
		}

		// Profile row is auto-created by the handle_new_user trigger; update it
		// with the invite payload. service_role bypasses RLS, which is required
		// here — the caller's own RLS grants only cover users.create inserts.
		const { error: profileError } = await admin
			.schema('api')
			.from('user_profiles')
			.update({
				first_name: form.data.first_name,
				middle_name: form.data.middle_name || null,
				last_name: form.data.last_name,
				role: form.data.role,
				contact_number: form.data.contact_number || null,
				address: form.data.address || null
			})
			.eq('user_id', authData.user.id);

		if (profileError) {
			console.error('Profile update error:', profileError);
			return message(form, 'User invited but profile update failed. Please edit the user.', {
				status: 500
			});
		}

		// Audit trail (RLS-enforced insert as the inviting actor)
		const { data: actorRows } = await supabase.schema('api').rpc('get_my_profile');
		const actor = Array.isArray(actorRows) ? actorRows[0] : actorRows;
		const actorName = actor
			? formatName(actor.first_name ?? '', actor.middle_name, actor.last_name ?? '')
			: (session.user.email ?? 'Unknown');

		let ipAddress = getClientAddress();
		if (ipAddress === '::1') ipAddress = '127.0.0.1';

		const newUserName = formatName(
			form.data.first_name,
			form.data.middle_name || null,
			form.data.last_name
		);

		await insertAuditLog(supabase, {
			actorId: session.user.id,
			details: `${actorName} added new account for ${newUserName} (${form.data.email})`,
			severityLevel: 'notice',
			ipAddress,
			eventType: 'Added Account'
		});

		return message(form, `Invitation sent to ${form.data.email}.`);
	}
} satisfies Actions;
