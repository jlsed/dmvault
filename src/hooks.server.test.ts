import type { RequestEvent } from '@sveltejs/kit';
import type { Session } from '@supabase/supabase-js';
import { beforeEach, describe, expect, it, vi } from 'vitest';

const { mockedCreateServerClient, mockedGetAccountStatus, mockedVerifyStepUpCookie } = vi.hoisted(
	() => ({
		mockedCreateServerClient: vi.fn(),
		mockedGetAccountStatus: vi.fn(),
		mockedVerifyStepUpCookie: vi.fn()
	})
);

vi.mock('$lib/server/supabase/server', () => ({
	createServerClient: mockedCreateServerClient
}));
vi.mock('$lib/server/services/account-status', () => ({
	getAccountStatus: mockedGetAccountStatus
}));
vi.mock('$lib/server/services/step-up', () => ({
	verifyStepUpCookie: mockedVerifyStepUpCookie
}));

const { handle } = await import('./hooks.server');

const USER_ID = 'a47ac10b-58cc-4372-a567-0e02b2c3d499';

const SESSION = {
	access_token: 'access',
	refresh_token: 'refresh',
	token_type: 'bearer',
	expires_in: 3600,
	expires_at: 9999999999,
	user: { id: USER_ID, email: 'staff@example.com' }
} as unknown as Session;

function makeSupabase(session: Session | null) {
	const signOut = vi.fn().mockResolvedValue({ error: null });
	const getUser = vi.fn().mockResolvedValue({
		data: { user: session?.user ?? null },
		error: session ? null : { message: 'not authenticated' }
	});
	const getSession = vi.fn().mockResolvedValue({ data: { session } });
	const getAuthenticatorAssuranceLevel = vi.fn().mockResolvedValue({
		data: { nextLevel: 'aal2', currentLevel: 'aal2' }
	});

	return {
		supabase: {
			auth: {
				getUser,
				getSession,
				signOut,
				mfa: { getAuthenticatorAssuranceLevel }
			}
		},
		signOut,
		getAuthenticatorAssuranceLevel
	};
}

function makeEvent(pathname: string) {
	return {
		url: new URL(`https://dmvault.test${pathname}`),
		cookies: {
			getAll: vi.fn(() => []),
			get: vi.fn(),
			set: vi.fn(),
			delete: vi.fn(),
			serialize: vi.fn()
		},
		locals: {}
	} as unknown as RequestEvent;
}

async function run(pathname: string, session: Session | null) {
	const event = makeEvent(pathname);
	const fake = makeSupabase(session);
	mockedCreateServerClient.mockReturnValue(fake.supabase);
	const resolve = vi.fn().mockResolvedValue(new Response('ok'));

	return { event, fake, resolve, result: handle({ event, resolve }) };
}

beforeEach(() => {
	vi.clearAllMocks();
	mockedGetAccountStatus.mockResolvedValue({ status: 'active', profile: null });
	mockedVerifyStepUpCookie.mockReturnValue(true);
});

describe('handle - archived accounts', () => {
	it('redirects unauthenticated protected requests to /login', async () => {
		const { resolve, result } = await run('/dashboard', null);

		await expect(result).rejects.toMatchObject({ status: 303, location: '/login' });
		expect(resolve).not.toHaveBeenCalled();
	});

	it('signs out an archived session before the MFA gate on protected routes', async () => {
		mockedGetAccountStatus.mockResolvedValue({ status: 'archived', profile: null });
		const { fake, resolve, result } = await run('/dashboard', SESSION);

		await expect(result).rejects.toMatchObject({ status: 303, location: '/login' });
		expect(fake.signOut).toHaveBeenCalledTimes(1);
		expect(fake.getAuthenticatorAssuranceLevel).not.toHaveBeenCalled();
		expect(resolve).not.toHaveBeenCalled();
	});

	it('sends an archived session on an MFA route back to /login', async () => {
		mockedGetAccountStatus.mockResolvedValue({ status: 'archived', profile: null });
		const { resolve, result } = await run('/login/verify-2fa', SESSION);

		await expect(result).rejects.toMatchObject({ status: 303, location: '/login' });
		expect(resolve).not.toHaveBeenCalled();
	});

	it('lets the login page render after clearing an archived session', async () => {
		mockedGetAccountStatus.mockResolvedValue({ status: 'archived', profile: null });
		const { event, fake, resolve, result } = await run('/login', SESSION);

		await expect(result).resolves.toBeInstanceOf(Response);
		expect(fake.signOut).toHaveBeenCalledTimes(1);
		expect(resolve).toHaveBeenCalledTimes(1);
		expect(event.locals.session).toBeNull();
	});

	it('resolves an active protected request', async () => {
		const { fake, resolve, result } = await run('/dashboard', SESSION);

		await expect(result).resolves.toBeInstanceOf(Response);
		expect(fake.signOut).not.toHaveBeenCalled();
		expect(resolve).toHaveBeenCalledTimes(1);
	});

	it('fails open (and does not sign out) when the status lookup is unavailable', async () => {
		mockedGetAccountStatus.mockResolvedValue({ status: 'unavailable', profile: null });
		const { fake, resolve, result } = await run('/dashboard', SESSION);

		await expect(result).resolves.toBeInstanceOf(Response);
		expect(fake.signOut).not.toHaveBeenCalled();
		expect(resolve).toHaveBeenCalledTimes(1);
	});

	it('evicts an archived session through safeGetSession on an unguarded route', async () => {
		mockedGetAccountStatus.mockResolvedValue({ status: 'archived', profile: null });
		const event = makeEvent('/');
		const fake = makeSupabase(SESSION);
		mockedCreateServerClient.mockReturnValue(fake.supabase);

		let sessionResult: { session: Session | null } | undefined;
		const resolve = vi.fn(async (ev: RequestEvent) => {
			sessionResult = await ev.locals.safeGetSession();
			return new Response('ok');
		});

		await expect(handle({ event, resolve })).resolves.toBeInstanceOf(Response);

		expect(sessionResult).toEqual({ session: null });
		expect(fake.signOut).toHaveBeenCalledTimes(1);
	});
});
