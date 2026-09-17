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

/**
 * Freshness window for governance actions (RC-3/I5): Root may demote,
 * archive, or delete a System Admin only with a step-up cookie issued within
 * this window. A 12h cookie is still valid for ordinary route MFA, but is NOT
 * fresh enough to govern another admin.
 */
export const GOVERNANCE_STEP_UP_TTL_MS = 10 * 60 * 1000; // 10 minutes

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

interface ParsedStepUpCookie {
	userId: string;
	issuedAt: number;
	expiresAt: number;
}

/**
 * Parses and authenticates a step-up cookie's structure and HMAC without
 * applying any expiry/freshness policy. Returns null for a missing, malformed,
 * user-mismatched, or tampered cookie.
 */
function parseEmailMfaCookie(userId: string, cookies: Cookies): ParsedStepUpCookie | null {
	const value = cookies.get(EMAIL_MFA_COOKIE_NAME);
	if (!value) return null;

	const parts = value.split('.');
	if (parts.length !== 4) return null;

	const [storedUserId, issuedAtStr, expiresAtStr, sig] = parts;
	if (storedUserId !== userId) return null;

	const issuedAt = Number(issuedAtStr);
	const expiresAt = Number(expiresAtStr);
	if (!Number.isFinite(issuedAt) || !Number.isFinite(expiresAt)) return null;

	let expected: string;
	try {
		expected = sign(`${storedUserId}.${issuedAtStr}.${expiresAtStr}`);
	} catch {
		return null;
	}

	const received = Buffer.from(sig, 'hex');
	const computed = Buffer.from(expected, 'hex');
	if (received.length !== computed.length) return null;
	if (!timingSafeEqual(received, computed)) return null;

	return { userId: storedUserId, issuedAt, expiresAt };
}

/** Verifies a step-up cookie's authenticity, expiry, and user binding. */
export function verifyEmailMfaCookie(userId: string, cookies: Cookies): boolean {
	const parsed = parseEmailMfaCookie(userId, cookies);
	if (!parsed) return false;
	return Date.now() <= parsed.expiresAt;
}

/**
 * Verifies the step-up cookie AND that it was issued within `maxAgeMs`.
 * Used for governance actions (RC-3/I5) where a lingering Root session must
 * not suffice — the re-auth must be recent (default 10 minutes).
 */
export function verifyFreshEmailMfaCookie(
	userId: string,
	cookies: Cookies,
	maxAgeMs: number = GOVERNANCE_STEP_UP_TTL_MS
): boolean {
	const parsed = parseEmailMfaCookie(userId, cookies);
	if (!parsed) return false;
	if (Date.now() > parsed.expiresAt) return false;
	return Date.now() - parsed.issuedAt <= maxAgeMs;
}

export function clearEmailMfaCookie(cookies: Cookies): void {
	cookies.delete(EMAIL_MFA_COOKIE_NAME, { path: '/' });
}
