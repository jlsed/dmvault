import type { Actions, PageServerLoad } from './$types';
import { error, fail, redirect } from '@sveltejs/kit';
import { hasPermission } from '$lib/constants/permissions';
import { fetchInventionTypes, fetchTeamRoles } from '$lib/server/queries/applications';
import { ClientProfileSchema, type ClientProfile } from '$lib/features/clients/types';
import { IntakeSubmissionSchema } from '$lib/features/forms/types';
import { insertAuditLog } from '$lib/server/services/audit';
import { fetchUserIdsByRoles, insertNotificationBatch } from '$lib/server/services/notifications';
import { formatName } from '$lib/utils/formatter';

export const load = (async ({ locals: { supabase, safeGetSession } }) => {
	const { session } = await safeGetSession();
	if (!session) redirect(303, '/login');

	const { data: permissions } = await supabase.schema('api').rpc('get_my_permissions');
	if (!hasPermission(permissions ?? [], 'forms.view')) {
		error(403, 'You do not have permission to access intake forms.');
	}

	const [inventionTypes, teamRoles, profile, clientsResult] = await Promise.all([
		fetchInventionTypes(supabase),
		fetchTeamRoles(supabase),
		supabase.schema('api').rpc('get_my_profile').single<{ role: string }>(),
		supabase
			.schema('api')
			.from('client_profiles')
			.select(
				'client_id, is_individual, first_name, last_name, middle_name, email, mobile_number, nationality, company_name, company_address, tin, business_style, registered_address, is_archived, archived_at, created_at, updated_at'
			)
			.order('last_name', { ascending: true })
	]);

	const clients: ClientProfile[] = (clientsResult.data ?? []).flatMap((row) => {
		const parsed = ClientProfileSchema.safeParse(row);
		if (parsed.success) return [parsed.data];
		console.warn('Skipping malformed client_profiles row:', row);
		return [];
	});

	return {
		inventionTypes,
		teamRoles,
		clients,
		viewerRole: profile.data?.role ?? ''
	};
}) satisfies PageServerLoad;

export const actions = {
	submit: async ({ request, locals: { supabase, safeGetSession }, getClientAddress }) => {
		const { session } = await safeGetSession();
		if (!session) return fail(401, { message: 'Unauthorized.' });

		const { data: permissions } = await supabase.schema('api').rpc('get_my_permissions');
		if (!hasPermission(permissions ?? [], 'forms.submit')) {
			return fail(403, { message: 'You do not have permission to submit intake forms.' });
		}

		const formData = await request.formData();
		let rawPayload: unknown;
		try {
			rawPayload = JSON.parse(String(formData.get('payload') ?? ''));
		} catch {
			return fail(400, { message: 'Invalid submission payload.' });
		}

		// Strict whitelist — unknown keys and malformed values are rejected here
		// (mass-assignment guard) before any database write is attempted.
		const parsed = IntakeSubmissionSchema.safeParse(rawPayload);
		if (!parsed.success) {
			const issue = parsed.error.issues[0];
			const field = issue?.path.join('.') || 'payload';
			return fail(400, { message: `Invalid ${field}: ${issue?.message ?? 'invalid value'}` });
		}
		const payload = parsed.data;

		// team_assigned must be a real team role — and RLS additionally requires
		// it to be the caller's own role unless they are a System Admin.
		const teamRoles = await fetchTeamRoles(supabase);
		if (!teamRoles.includes(payload.application.team_assigned)) {
			return fail(400, { message: 'Invalid team assignment.' });
		}

		// ── Client record ────────────────────────────────────────────────────
		let clientId = payload.client_id;
		if (!clientId) {
			const newClient = payload.new_client;
			if (!newClient) return fail(400, { message: 'Missing client information.' });

			// RLS-enforced insert (clients.edit policy decides what passes).
			const { data: insertedClient, error: clientError } = await supabase
				.schema('api')
				.from('client_profiles')
				.insert({
					is_individual: newClient.is_individual,
					first_name: newClient.first_name.trim(),
					middle_name: newClient.middle_name.trim() || null,
					last_name: newClient.last_name.trim(),
					email: newClient.email.trim(),
					mobile_number: newClient.mobile_number.trim(),
					nationality: newClient.nationality.trim(),
					company_name: newClient.company_name.trim() || null,
					company_address: newClient.company_address.trim() || null
				})
				.select('client_id')
				.single();

			if (clientError || !insertedClient) {
				console.error('Client insert failed:', clientError);
				return fail(500, {
					message:
						'Failed to save the client profile. You may lack the clients.edit permission required to register new clients.'
				});
			}
			clientId = insertedClient.client_id;
		}

		// ── Application record ───────────────────────────────────────────────
		const { data: insertedApp, error: appError } = await supabase
			.schema('api')
			.from('ip_applications')
			.insert({
				client_id: clientId,
				title_of_invention: payload.application.title_of_invention,
				type_of_invention_id: payload.application.type_of_invention_id,
				status: 'Client Intake',
				inventor_names: payload.application.inventor_names,
				contact_details: payload.application.contact_details,
				remarks: payload.application.remarks,
				team_assigned: payload.application.team_assigned
			})
			.select('application_id')
			.single();

		if (appError || !insertedApp) {
			console.error('Application insert failed:', appError);
			return fail(500, {
				message:
					'Failed to save the application. Applications can only be assigned to your own team unless you are a System Admin.'
			});
		}

		const applicationId = insertedApp.application_id;

		// ── Audit + notifications (best effort, never blocks the response) ───
		let ipAddress = getClientAddress();
		if (ipAddress === '::1') ipAddress = '127.0.0.1';

		const { data: currentProfile } = await supabase.schema('api').rpc('get_my_profile');
		const profile = Array.isArray(currentProfile) ? currentProfile[0] : currentProfile;
		const actorName = profile
			? formatName(profile.first_name ?? '', profile.middle_name, profile.last_name ?? '')
			: (session.user.email ?? 'Unknown');

		await insertAuditLog(supabase, {
			actorId: session.user.id,
			details: `${actorName} submitted application ${applicationId} (${payload.application.title_of_invention})`,
			severityLevel: 'notice',
			ipAddress,
			eventType: 'Submitted Application'
		});

		try {
			const recipientIds = await fetchUserIdsByRoles(
				supabase,
				[payload.application.team_assigned, 'System Admin'],
				session.user.id
			);
			await insertNotificationBatch(supabase, recipientIds, {
				actorId: session.user.id,
				title: 'New Application Assigned',
				message: `${actorName} assigned your team a new application: ${payload.application.title_of_invention}`,
				link: `/application/${applicationId}`
			});
		} catch (notificationError) {
			console.error('Failed to send assignment notifications:', notificationError);
		}

		return { success: true, applicationId };
	}
} satisfies Actions;
