import { loginSchema } from '$lib/features/auth/types';
import { createServiceClient } from '$lib/server/supabase/admin';
import { fail, redirect } from '@sveltejs/kit';
import { message, superValidate } from 'sveltekit-superforms';
import { zod4 as zod } from 'sveltekit-superforms/adapters';
import type { Actions, PageServerLoad } from './$types';

export const load = (async () => {
	return { form: await superValidate(zod(loginSchema)) };
}) satisfies PageServerLoad;

/** ponytail: in-memory map — resets on cold start; acceptable for failed-login tracking */
const failedAttempts = new Map<string, number>();

export const actions = {
	login: async ({ request, locals: { supabase }, getClientAddress }) => {
		const form = await superValidate(request, zod(loginSchema));
		if (!form.valid) return fail(400, { form });

		const email = form.data.email;
		let ipAddress = getClientAddress();
		if (ipAddress === '::1') ipAddress = '127.0.0.1';

		const { error } = await supabase.auth.signInWithPassword({
			email,
			password: form.data.password
		});

		if (error) {
			// Track failed attempts; log to audit trail after 5 consecutive failures
			const count = (failedAttempts.get(email) ?? 0) + 1;
			failedAttempts.set(email, count);

			if (count >= 5) {
				// Privileged RPC: service_role-only, and no user session exists here
				// anyway (login failed), so the user-context client cannot call it.
				const { error: rpcError } = await createServiceClient()
					.schema('api')
					.rpc('log_failed_login', {
						p_email: email,
						p_ip_address: ipAddress
					});
				failedAttempts.delete(email);
				if (rpcError) console.error('log_failed_login failed:', rpcError);
			}

			return message(form, `Login failed. ${error.message}`, { status: 401 });
		}

		failedAttempts.delete(email);

		// Check MFA assurance level to decide where to redirect
		const { data: aalData } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();

		if (aalData?.nextLevel === 'aal2') {
			// User has enrolled factors — needs to verify
			redirect(303, '/login/verify-2fa');
		}

		// No factors enrolled — needs to set up 2FA
		redirect(303, '/login/setup-2fa');
	}
} satisfies Actions;
