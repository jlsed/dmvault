import { loginSchema } from '$lib/features/auth/types';
import { createServiceClient } from '$lib/server/supabase/admin';
import { fail, redirect } from '@sveltejs/kit';
import { message, superValidate } from 'sveltekit-superforms';
import { zod4 as zod } from 'sveltekit-superforms/adapters';
import type { Actions, PageServerLoad } from './$types';

export const load = (async () => {
	return { form: await superValidate(zod(loginSchema)) };
}) satisfies PageServerLoad;

export const actions = {
	login: async ({ request, locals: { supabase }, getClientAddress }) => {
		const form = await superValidate(request, zod(loginSchema));
		if (!form.valid) return fail(400, { form });

		const email = form.data.email;
		let ipAddress = getClientAddress();
		if (ipAddress === '::1') ipAddress = '127.0.0.1';

		const serviceClient = createServiceClient();

		// 1. Check lockout status — skip signIn if already locked (DoS guard)
		const { data: lockStatus } = await serviceClient
			.schema('api')
			.rpc('pre_check_login_lockout', { p_email: email });

		if (lockStatus?.locked) {
			return message(form, 'Invalid email or password.', { status: 401 });
		}

		// 2. Attempt sign-in via Supabase Auth
		const { error } = await supabase.auth.signInWithPassword({
			email,
			password: form.data.password
		});

		// 3. On success — reset attempts, clear lockout, proceed to MFA
		if (!error) {
			await serviceClient
				.schema('api')
				.rpc('reset_login_attempts', { p_email: email });

			// Check MFA assurance level to decide where to redirect
			const { data: aalData } =
				await supabase.auth.mfa.getAuthenticatorAssuranceLevel();

			if (aalData?.nextLevel === 'aal2') {
				redirect(303, '/login/verify-2fa');
			}

			redirect(303, '/login/setup-2fa');
		}

		// 4. On failure — record attempt, check threshold, write audit log if needed
		const { data: failStatus } = await serviceClient
			.schema('api')
			.rpc('process_failed_login', {
				p_email: email,
				p_ip_address: ipAddress
			});

		// Always generic error — enumeration-safe
		return message(form, 'Invalid email or password.', { status: 401 });
	}
} satisfies Actions;
