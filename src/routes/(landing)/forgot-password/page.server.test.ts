import { beforeEach, describe, expect, it, vi } from 'vitest';
import { actions, load } from './+page.server';

const makeSupabase = () => {
	const resetPasswordForEmail = vi.fn().mockResolvedValue({ error: null });
	return { supabase: { auth: { resetPasswordForEmail } }, resetPasswordForEmail };
};

const makeRequest = (data: Record<string, string>) =>
	new Request('http://localhost/forgot-password', {
		method: 'POST',
		body: new URLSearchParams(data)
	});

const makeActionContext = (request: Request, supabase: unknown) => ({
	request,
	url: new URL('http://localhost/forgot-password'),
	locals: { supabase }
});

beforeEach(() => {
	vi.clearAllMocks();
});

describe('forgot-password load', () => {
	it('returns a blank superform', async () => {
		const result = await load();
		expect(result).toHaveProperty('form');
	});
});

describe('forgotPassword action', () => {
	it('rejects an invalid email before calling Supabase', async () => {
		const { supabase, resetPasswordForEmail } = makeSupabase();
		const result = await actions.forgotPassword(
			makeActionContext(makeRequest({ email: 'not-an-email' }), supabase) as never
		);

		expect(result).toMatchObject({ status: 400 });
		expect(resetPasswordForEmail).not.toHaveBeenCalled();
	});

	it('sends the reset email to the server-side confirm endpoint', async () => {
		const { supabase, resetPasswordForEmail } = makeSupabase();
		await actions.forgotPassword(
			makeActionContext(makeRequest({ email: 'user@example.com' }), supabase) as never
		);

		expect(resetPasswordForEmail).toHaveBeenCalledWith('user@example.com', {
			redirectTo: 'http://localhost/auth/confirm?type=recovery'
		});
	});

	it('still returns success when the provider errors (enumeration-safe)', async () => {
		const { supabase, resetPasswordForEmail } = makeSupabase();
		resetPasswordForEmail.mockResolvedValue({ error: { message: 'rate limited' } });

		const result = await actions.forgotPassword(
			makeActionContext(makeRequest({ email: 'user@example.com' }), supabase) as never
		);

		expect(result).toHaveProperty('form');
		expect(result).not.toHaveProperty('status');
	});
});
