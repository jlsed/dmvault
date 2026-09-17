import { describe, expect, it } from 'vitest';
import { isRootGovernanceEvent, ROOT_GOVERNANCE_EVENT_TYPES } from './event-types';

describe('isRootGovernanceEvent', () => {
	it('recognises every Root governance event type', () => {
		for (const type of ROOT_GOVERNANCE_EVENT_TYPES) {
			expect(isRootGovernanceEvent(type)).toBe(true);
		}
	});

	it('does not flag ordinary audit events', () => {
		expect(isRootGovernanceEvent('Edited Account')).toBe(false);
		expect(isRootGovernanceEvent('Archived Account')).toBe(false);
		expect(isRootGovernanceEvent('Deleted Account')).toBe(false);
		expect(isRootGovernanceEvent('Restored Account')).toBe(false);
		expect(isRootGovernanceEvent('Logged In')).toBe(false);
	});

	it('matches exactly (case-sensitive, no substring)', () => {
		expect(isRootGovernanceEvent('root demoted account')).toBe(false);
		expect(isRootGovernanceEvent('Root')).toBe(false);
	});
});
