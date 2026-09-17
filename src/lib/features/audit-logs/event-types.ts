/**
 * Root-governance audit event presentation (RC-7).
 *
 * RC-3 / RC-4 write dedicated event types for everything the Root account does
 * to another System Admin (or that the bootstrap runbook performs). These types
 * are deliberately distinct so the audit trail is the one place Root's
 * existence is surfaced (D5, D7). This module is the single source for
 * recognising and accentuating them in the `/audit-logs` UI.
 */

export const ROOT_GOVERNANCE_EVENT_TYPES = [
	'Root Bootstrap',
	'Root Bootstrap Attempt Blocked',
	'Root Demoted Account',
	'Root Archived Account',
	'Root Deleted Account'
] as const;

export type RootGovernanceEventType = (typeof ROOT_GOVERNANCE_EVENT_TYPES)[number];

const ROOT_GOVERNANCE_EVENT_SET = new Set<string>(ROOT_GOVERNANCE_EVENT_TYPES);

/** True when the event type belongs to the Root governance surface. */
export function isRootGovernanceEvent(eventType: string): boolean {
	return ROOT_GOVERNANCE_EVENT_SET.has(eventType);
}
