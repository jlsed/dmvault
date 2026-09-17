import type { Cookies } from '@sveltejs/kit';
import { verifyFreshEmailMfaCookie } from './step-up';

/**
 * Governance step-up guard (RC-3/I5).
 *
 * Root may demote, archive, or delete a System Admin through the ordinary
 * `/users` actions (the RC-1 root exception), but only with a *fresh*
 * email-OTP step-up — a step-up cookie issued within the last 10 minutes. A
 * lingering Root session alone is never enough to govern another System Admin.
 *
 * SERVER-ONLY: lives under `$lib/server`.
 */

/** Shown when a governance action is attempted without a fresh step-up. */
export const GOVERNANCE_STEP_UP_DENIAL =
	'Fresh verification is required to govern a System Admin account. Please sign in again to confirm your identity.';

/** True when the caller has a step-up cookie issued within the governance window. */
export function hasFreshGovernanceStepUp(userId: string, cookies: Cookies): boolean {
	return verifyFreshEmailMfaCookie(userId, cookies);
}
