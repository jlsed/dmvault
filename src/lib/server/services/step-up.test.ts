import {
	EMAIL_MFA_COOKIE_NAME,
	clearEmailMfaCookie,
	issueEmailMfaCookie,
	verifyEmailMfaCookie,
	verifyFreshEmailMfaCookie
} from './step-up';
import type { Cookies } from '@sveltejs/kit';
import { afterEach, describe, expect, it, vi } from 'vitest';

vi.mock('$env/dynamic/private', () => ({
	env: { DMVAULT_MFA_SECRET: 'test-secret' }
}));

function makeCookies(initial: Record<string, string> = {}) {
	const store = new Map(Object.entries(initial));
	const cookies = {
		get: (name: string) => store.get(name),
		set: vi.fn((name: string, value: string) => {
			store.set(name, value);
		}),
		delete: vi.fn((name: string) => {
			store.delete(name);
		})
	};
	return { cookies: cookies as unknown as Cookies, store };
}

describe('email step-up cookie', () => {
	afterEach(() => {
		vi.useRealTimers();
	});

	it('issues a cookie that verifies for the bound user', () => {
		const { cookies } = makeCookies();
		issueEmailMfaCookie('user-1', cookies, false);
		expect(verifyEmailMfaCookie('user-1', cookies)).toBe(true);
	});

	it('rejects the cookie for a different user', () => {
		const { cookies } = makeCookies();
		issueEmailMfaCookie('user-1', cookies, false);
		expect(verifyEmailMfaCookie('user-2', cookies)).toBe(false);
	});

	it('rejects a tampered signature', () => {
		const { cookies, store } = makeCookies();
		issueEmailMfaCookie('user-1', cookies, false);

		const original = store.get(EMAIL_MFA_COOKIE_NAME) as string;
		const parts = original.split('.');
		parts[3] = 'deadbeef'.repeat(8);
		store.set(EMAIL_MFA_COOKIE_NAME, parts.join('.'));

		expect(verifyEmailMfaCookie('user-1', cookies)).toBe(false);
	});

	it('rejects an expired cookie', () => {
		vi.useFakeTimers();
		vi.setSystemTime(new Date('2026-01-01T00:00:00Z'));

		const { cookies } = makeCookies();
		issueEmailMfaCookie('user-1', cookies, false);

		vi.setSystemTime(new Date('2026-01-02T00:00:00Z')); // > 12 hours later
		expect(verifyEmailMfaCookie('user-1', cookies)).toBe(false);
	});

	it('accepts a cookie as fresh within the governance window', () => {
		vi.useFakeTimers();
		vi.setSystemTime(new Date('2026-01-01T00:00:00Z'));

		const { cookies } = makeCookies();
		issueEmailMfaCookie('user-1', cookies, false);

		vi.setSystemTime(new Date('2026-01-01T00:09:59Z')); // < 10 minutes later
		expect(verifyFreshEmailMfaCookie('user-1', cookies)).toBe(true);
	});

	it('rejects a cookie as stale past the governance window', () => {
		vi.useFakeTimers();
		vi.setSystemTime(new Date('2026-01-01T00:00:00Z'));

		const { cookies } = makeCookies();
		issueEmailMfaCookie('user-1', cookies, false);

		vi.setSystemTime(new Date('2026-01-01T00:10:01Z')); // > 10 minutes later
		expect(verifyFreshEmailMfaCookie('user-1', cookies)).toBe(false);
	});

	it('rejects a fresh check for a mismatched user', () => {
		const { cookies } = makeCookies();
		issueEmailMfaCookie('user-1', cookies, false);
		expect(verifyFreshEmailMfaCookie('user-2', cookies)).toBe(false);
	});

	it('clearing the cookie invalidates it', () => {
		const { cookies } = makeCookies();
		issueEmailMfaCookie('user-1', cookies, false);
		clearEmailMfaCookie(cookies);
		expect(verifyEmailMfaCookie('user-1', cookies)).toBe(false);
	});
});
