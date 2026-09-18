import { ROOT_ACCOUNT_LABEL, roleDisplayLabel } from './types';
import { describe, expect, it } from 'vitest';

describe('roleDisplayLabel', () => {
	it('labels the Root marker as "Root Account", not the stored role', () => {
		expect(roleDisplayLabel('System Admin', true)).toBe(ROOT_ACCOUNT_LABEL);
		expect(ROOT_ACCOUNT_LABEL).toBe('Root Account');
	});

	it('falls back to the stored role for a non-Root account', () => {
		expect(roleDisplayLabel('System Admin', false)).toBe('System Admin');
		expect(roleDisplayLabel('Copyright Team')).toBe('Copyright Team');
	});

	it('falls back to "User" for a missing or empty role', () => {
		expect(roleDisplayLabel(null)).toBe('User');
		expect(roleDisplayLabel(undefined)).toBe('User');
		expect(roleDisplayLabel('')).toBe('User');
	});
});
