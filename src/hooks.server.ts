import { authRoutes, mfaRoutes, protectedRoutes } from '$lib/constants/routes';
import { createServerClient } from '$lib/server/supabase/server';
import { verifyEmailMfaCookie } from '$lib/server/services/step-up';
import type { Session } from '@supabase/supabase-js';
import { type Handle, redirect } from '@sveltejs/kit';

/**
 * SvelteKit server hook - runs on **every** server request.
 *
 * ### Auth strategy (two tiers)
 *
 * 1. **Fast path (route guarding)** - reads the JWT from cookies via
 *    `getSession()`. Local operation, zero network overhead; sufficient
 *    for redirect decisions.
 *
 * 2. **Verified path (on-demand)** - `safeGetSession()` calls `getUser()`
 *    which verifies the JWT with the Supabase Auth server. Lazy: only runs
 *    when a loader or action explicitly calls it. Cached per-request so
 *    multiple callers trigger a single round-trip.
 */
export const handle: Handle = async ({ event, resolve }) => {
	// Skip auth entirely for static assets and SvelteKit internals
	if (event.url.pathname.startsWith('/_app') || event.url.pathname === '/favicon.ico') {
		return resolve(event);
	}

	// ── 1. Build the server client (reads & writes cookies) ──
	const supabase = createServerClient(event);
	event.locals.supabase = supabase;

	// ── 2. Lazy, cached safeGetSession helper ──
	let cachedSession: { session: Session | null } | null = null;

	event.locals.safeGetSession = async () => {
		if (cachedSession) return cachedSession;

		const UNAUTHENTICATED = { session: null };

		// Verify the token with the Auth server (network call)
		const {
			data: { user },
			error
		} = await supabase.auth.getUser();

		if (error || !user) {
			cachedSession = UNAUTHENTICATED;
			return UNAUTHENTICATED;
		}

		// Only if valid, retrieve the session (which contains the tokens)
		const {
			data: { session }
		} = await supabase.auth.getSession();

		if (!session) {
			cachedSession = UNAUTHENTICATED;
			return UNAUTHENTICATED;
		}

		// Override the insecure user proxy inside the session with the verified user object
		session.user = user;

		cachedSession = { session };
		event.locals.session = session;
		return cachedSession;
	};

	// ── 3. Fast route guard using local JWT only (no network call) ──
	const {
		data: { session: localSession }
	} = await supabase.auth.getSession();

	const { pathname } = event.url;
	const isProtected = protectedRoutes.some((route) => pathname.startsWith(route));
	const isAuthRoute = authRoutes.some((route) => pathname.startsWith(route));
	const isMfaRoute = mfaRoutes.some((route) => pathname.startsWith(route));

	// Redirect unauthenticated users away from protected pages
	if (isProtected && !localSession) {
		redirect(303, '/login');
	}

	// Redirect authenticated users away from auth pages (login)
	// but NOT away from MFA pages (setup-2fa, verify-2fa) which are sub-routes of /login
	if (isAuthRoute && !isMfaRoute && localSession) {
		redirect(303, '/dashboard');
	}

	// ── 3b. MFA enforcement on protected routes ──
	// ponytail: only check MFA factors if user has a session and wants
	// a protected route. MFA routes themselves are exempt to avoid loops.
	if (isProtected && localSession && !isMfaRoute) {
		// Alternative email-code step-up: a valid signed cookie counts as
		// second-factor-satisfied, so we skip the native TOTP/AAL2 gate.
		const satisfiedViaEmailOtp = verifyEmailMfaCookie(localSession.user.id, event.cookies);

		if (!satisfiedViaEmailOtp) {
			const { data: aalData } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();

			if (aalData) {
				if (aalData.nextLevel === 'aal2' && aalData.currentLevel !== 'aal2') {
					// Has enrolled factors but session not yet elevated, so verify
					redirect(303, '/login/verify-2fa');
				}
				if (aalData.nextLevel === 'aal1' && aalData.currentLevel === 'aal1') {
					// No factors enrolled, so must set up 2FA
					redirect(303, '/login/setup-2fa');
				}
			}
		}
	}

	// ── 4. Resolve the request ──
	// safeGetSession() is intentionally NOT called here; loaders/actions
	// invoke it explicitly to avoid auth server round-trips on preloads.
	return resolve(event, {
		filterSerializedResponseHeaders(name) {
			return name === 'content-range' || name === 'x-supabase-api-version';
		}
	});
};
