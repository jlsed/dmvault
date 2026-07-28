import { describe, expect, it } from 'vitest';
import { formatName } from './formatter';

describe('formatName', () => {
	it('formats a name with first, middle, and last names', () => {
		expect(formatName('John', 'Michael', 'Doe')).toBe('J. M. Doe');
	});

	it('omits a null middle name', () => {
		expect(formatName('John', null, 'Doe')).toBe('J. Doe');
	});

	it('supports a missing first name without adding extra whitespace', () => {
		expect(formatName('', 'Michael', 'Doe')).toBe('M. Doe');
	});

	it('returns the surname when both given names are empty', () => {
		expect(formatName('', null, 'Doe')).toBe('Doe');
	});
});
