import type { Actions, PageServerLoad } from './$types';
import { error, fail } from '@sveltejs/kit';
import { z } from 'zod';
import {
	fetchApplicationById,
	fetchInventionTypes,
	fetchOfficeActions,
	fetchProtectionStatuses,
	fetchTeamRoles
} from '$lib/server/queries/applications';
import { UpdateApplicationSchema } from '$lib/features/applications/types';
import {
	buildEditData,
	computeApplicationChanges,
	payloadToEditData
} from '$lib/features/applications/utils';
import { hasPermission } from '$lib/constants/permissions';
import { insertAuditLog } from '$lib/server/services/audit';
import { formatName } from '$lib/utils/formatter';

export const load = (async ({ params, depends, locals: { supabase } }) => {
	depends('db:application-detail');

	// UUID-only routing: application-number ids and the old 307 fallback are
	// deprecated — anything that is not a valid UUID is a plain 404.
	const parsedId = z.uuid().safeParse(params.id);
	if (!parsedId.success) error(404, 'Application not found.');
	const applicationId = parsedId.data;

	const [application, inventionTypes, protectionStatuses, officeActions, teamRoles] =
		await Promise.all([
			fetchApplicationById(supabase, applicationId),
			fetchInventionTypes(supabase),
			fetchProtectionStatuses(supabase),
			fetchOfficeActions(supabase),
			fetchTeamRoles(supabase)
		]);

	// Null means the row does not exist OR is hidden by team-scoped RLS — both
	// surface as 404 so other teams' application existence is never leaked.
	if (!application) error(404, 'Application not found.');

	return { application, inventionTypes, protectionStatuses, officeActions, teamRoles };
}) satisfies PageServerLoad;

export const actions = {
	saveApplication: async ({ request, locals: { supabase, safeGetSession }, getClientAddress }) => {
		const { session } = await safeGetSession();
		if (!session) return fail(401, { saveError: 'Unauthorized.' });

		// Effective permissions of the caller (RLS is the enforcement backstop)
		const { data: permissions } = await supabase.schema('api').rpc('get_my_permissions');
		if (!hasPermission(permissions ?? [], 'applications.edit')) {
			return fail(403, { saveError: 'You do not have permission to edit applications.' });
		}

		const formData = await request.formData();
		const parsedId = z.uuid().safeParse(formData.get('application_id'));
		if (!parsedId.success) return fail(400, { saveError: 'A valid application ID is required.' });
		const applicationId = parsedId.data;

		let rawPayload: unknown;
		try {
			rawPayload = JSON.parse(String(formData.get('payload') ?? ''));
		} catch {
			return fail(400, { saveError: 'Invalid update payload.' });
		}

		// Strict whitelist validation — the old project passed raw client JSON
		// straight into the UPDATE (mass-assignment). Unknown keys now 400.
		const parsedPayload = UpdateApplicationSchema.safeParse(rawPayload);
		if (!parsedPayload.success) {
			const issue = parsedPayload.error.issues[0];
			const field = issue?.path.join('.') || 'payload';
			return fail(400, { saveError: `Invalid ${field}: ${issue?.message ?? 'invalid value'}` });
		}
		const payload = parsedPayload.data;

		// team_assigned must reference a real team role (DB-driven registry)
		if (payload.team_assigned !== null) {
			const teamRoles = await fetchTeamRoles(supabase);
			if (!teamRoles.includes(payload.team_assigned)) {
				return fail(400, { saveError: 'Invalid team assignment.' });
			}
		}

		// Current row for the server-side audit diff (RLS: invisible → null)
		const current = await fetchApplicationById(supabase, applicationId);
		if (!current) return fail(404, { saveError: 'Application not found or not accessible.' });

		// The audit diff is computed on the server from trusted data — the
		// client never supplies the `changes` JSON (it could forge history).
		const [inventionTypes, protectionStatuses, officeActions] = await Promise.all([
			fetchInventionTypes(supabase),
			fetchProtectionStatuses(supabase),
			fetchOfficeActions(supabase)
		]);
		const changes = computeApplicationChanges(buildEditData(current), payloadToEditData(payload), {
			inventionTypes,
			protectionStatuses,
			officeActions
		});

		if (!changes) {
			// Payload normalized to the stored values — nothing to write
			return { success: true, changed: false };
		}

		// RLS-enforced write via the authenticating user's session client — no
		// service-role/admin client, so PostgreSQL policies decide what passes.
		const { data: updated, error: updateError } = await supabase
			.schema('api')
			.from('ip_applications')
			.update(payload)
			.eq('application_id', applicationId)
			.select('application_id, title_of_invention');

		if (updateError) {
			console.error('Save application error:', updateError);
			return fail(500, { saveError: 'Failed to save changes.' });
		}
		if (!updated || updated.length === 0) {
			// RLS silently filters rows the user cannot see/update
			return fail(404, { saveError: 'Application not found or not accessible.' });
		}

		const { data: currentProfile } = await supabase.schema('api').rpc('get_my_profile');

		let ipAddress = getClientAddress();
		if (ipAddress === '::1') ipAddress = '127.0.0.1';

		const profile = Array.isArray(currentProfile) ? currentProfile[0] : currentProfile;
		const actorName = profile
			? formatName(profile.first_name ?? '', profile.middle_name, profile.last_name ?? '')
			: (session.user.email ?? 'Unknown');

		await insertAuditLog(supabase, {
			actorId: session.user.id,
			details: `${actorName} edited application ${applicationId} (${updated[0].title_of_invention})`,
			changes,
			severityLevel: 'notice',
			ipAddress,
			eventType: 'Edited Application'
		});

		return { success: true, changed: true };
	}
} satisfies Actions;
