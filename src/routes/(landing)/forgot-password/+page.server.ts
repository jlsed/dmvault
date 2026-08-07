import { forgotPasswordSchema } from '$lib/features/auth/types';
import { fail } from '@sveltejs/kit';
import { superValidate } from 'sveltekit-superforms';
import { zod4 as zod } from 'sveltekit-superforms/adapters';
import type { Actions, PageServerLoad } from './$types';

export const load = (async () => {
	return { form: await superValidate(zod(forgotPasswordSchema)) };
}) satisfies PageServerLoad;

export const actions = {
	forgotPassword: async ({ request, url, locals: { supabase } }) => {
		const form = await superValidate(request, zod(forgotPasswordSchema));
		if (!form.valid) return fail(400, { form });

		// Server-initiated recovery uses PKCE — the code verifier lives in the
		// SSR cookies, so the email link must land on the server-side
		// /auth/confirm endpoint (not the client-side /auth/callback page).
		const { error } = await supabase.auth.resetPasswordForEmail(form.data.email, {
			redirectTo: `${url.origin}/auth/confirm?type=recovery`
		});

		// Always report success — even for unknown emails or provider errors —
		// to prevent account enumeration.
		if (error) {
			console.error('Forgot password error:', error);
		}

		return { form };
	}
} satisfies Actions;
