import { createServiceClient } from '$lib/server/supabase/admin';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { actions } from './+page.server';

vi.mock('$lib/server/supabase/admin', () => ({
	createServiceClient: vi.fn()
}));

const mockedCreateServiceClient = vi.mocked(createServiceClient);

beforeEach(() => {
	vi.clearAllMocks();
});

const makeRequest = (email: string, password: string) =>
	new Request('http://localhost/login', {
		method: 'POST',
		body: new URLSearchParams({ email, password })
	});

const makeContext = (request: Request, supabase: unknown) => ({
	request,
	locals: { supabase },
	getClientAddress: () => '::1'
});

describe('login action', () => {
	it('rejects invalid form data before calling Supabase', async () => {
		const signInWithPassword = vi.fn();
		const result = await actions.login(
			makeContext(makeRequest('not-an-email', 'short'), { auth: { signInWithPassword } }) as never
		);

		expect(result).toMatchObject({ status: 400 });
		expect(signInWithPassword).not.toHaveBeenCalled();
	});

	it('returns an authentication failure and normalizes the local IPv6 address', async () => {
		const signInWithPassword = vi
			.fn()
			.mockResolvedValue({ error: { message: 'Invalid credentials' } });
		const schema = vi.fn();
		const result = await actions.login(
			makeContext(makeRequest('failure@example.com', 'correct horse battery staple'), {
				auth: { signInWithPassword },
				schema
			}) as never
		);

		expect(result).toMatchObject({ status: 401 });
		expect(signInWithPassword).toHaveBeenCalledWith({
			email: 'failure@example.com',
			password: 'correct horse battery staple'
		});
		expect(schema).not.toHaveBeenCalled();
		expect(mockedCreateServiceClient).not.toHaveBeenCalled();
	});

	it('logs the fifth consecutive failed attempt through the service-role RPC', async () => {
		const email = 'repeated-failure@example.com';
		const signInWithPassword = vi
			.fn()
			.mockResolvedValue({ error: { message: 'Invalid credentials' } });
		const rpc = vi.fn().mockResolvedValue({ error: null });
		const schema = vi.fn().mockReturnValue({ rpc });
		mockedCreateServiceClient.mockReturnValue({ schema } as never);
		const supabase = { auth: { signInWithPassword } };

		for (let attempt = 0; attempt < 5; attempt += 1) {
			await actions.login(
				makeContext(makeRequest(email, 'correct horse battery staple'), supabase) as never
			);
		}

		expect(mockedCreateServiceClient).toHaveBeenCalledTimes(1);
		expect(schema).toHaveBeenCalledWith('api');
		expect(rpc).toHaveBeenCalledWith('log_failed_login', {
			p_email: email,
			p_ip_address: '127.0.0.1'
		});
	});

	it('redirects users with enrolled MFA factors to verification', async () => {
		const redirectingSupabase = {
			auth: {
				signInWithPassword: vi.fn().mockResolvedValue({ error: null }),
				mfa: {
					getAuthenticatorAssuranceLevel: vi.fn().mockResolvedValue({
						data: { nextLevel: 'aal2' }
					})
				}
			}
		};

		await expect(
			actions.login(
				makeContext(
					makeRequest('mfa@example.com', 'correct horse battery staple'),
					redirectingSupabase
				) as never
			)
		).rejects.toMatchObject({ status: 303, location: '/login/verify-2fa' });
	});

	it('redirects users without enrolled MFA factors to setup', async () => {
		const redirectingSupabase = {
			auth: {
				signInWithPassword: vi.fn().mockResolvedValue({ error: null }),
				mfa: {
					getAuthenticatorAssuranceLevel: vi.fn().mockResolvedValue({
						data: { nextLevel: 'aal1' }
					})
				}
			}
		};

		await expect(
			actions.login(
				makeContext(
					makeRequest('new-user@example.com', 'correct horse battery staple'),
					redirectingSupabase
				) as never
			)
		).rejects.toMatchObject({ status: 303, location: '/login/setup-2fa' });
	});
});
