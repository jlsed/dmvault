import { env } from '$env/dynamic/private';
import type { Cookies } from '@sveltejs/kit';
import { createHmac, timingSafeEqual } from 'node:crypto';

/**
 * Alternative second-factor "step-up" marker.
 *
 * Supabase only elevates a session to AAL2 for *native* TOTP/phone MFA factors.
 * Email-code verification is a custom factor, so a successful email-code check
 * issues a short-lived, HMAC-signed cookie that `hooks.server.ts` accepts in
 * addition to real AAL2. The marker is user-scoped and never stores secret data,
 * as it is an unguessable signature over `user_id + issuedAt + expiresAt`.
 *
 * SERVER-ONLY: lives under `$lib/server` (SvelteKit build-enforced).
 */

export const EMAIL_MFA_COOKIE_NAME = 'dmvault_email_mfa';

/** How long an email-verified step-up is honoured before re-prompting. */
const STEP_UP_TTL_MS = 12 * 60 * 60 * 1000; // 12 hours

function getSecret(): string {
	const secret = env.DMVAULT_MFA_SECRET;
	if (!secret) {
		throw new Error('DMVAULT_MFA_SECRET is not configured.');
	}
	return secret;
}

function sign(payload: string): string {
	return createHmac('sha256', getSecret()).update(payload).digest('hex');
}

/** Issues a signed step-up cookie bound to a single user id. */
export function issueEmailMfaCookie(userId: string, cookies: Cookies, secure: boolean): void {
	const issuedAt = Date.now();
	const expiresAt = issuedAt + STEP_UP_TTL_MS;
	const payload = `${userId}.${issuedAt}.${expiresAt}`;
	const value = `${payload}.${sign(payload)}`;

	cookies.set(EMAIL_MFA_COOKIE_NAME, value, {
		path: '/',
		httpOnly: true,
		secure,
		sameSite: 'lax',
		maxAge: Math.floor(STEP_UP_TTL_MS / 1000)
	});
}

/** Verifies a step-up cookie's authenticity, expiry, and user binding. */
export function verifyEmailMfaCookie(userId: string, cookies: Cookies): boolean {
	const value = cookies.get(EMAIL_MFA_COOKIE_NAME);
	if (!value) return false;

	const parts = value.split('.');
	if (parts.length !== 4) return false;

	const [storedUserId, issuedAtStr, expiresAtStr, sig] = parts;
	if (storedUserId !== userId) return false;

	const expiresAt = Number(expiresAtStr);
	if (!Number.isFinite(expiresAt) || Date.now() > expiresAt) return false;

	let expected: string;
	try {
		expected = sign(`${storedUserId}.${issuedAtStr}.${expiresAtStr}`);
	} catch {
		return false;
	}

	const received = Buffer.from(sig, 'hex');
	const computed = Buffer.from(expected, 'hex');
	if (received.length !== computed.length) return false;

	return timingSafeEqual(received, computed);
}

export function clearEmailMfaCookie(cookies: Cookies): void {
	cookies.delete(EMAIL_MFA_COOKIE_NAME, { path: '/' });
}
