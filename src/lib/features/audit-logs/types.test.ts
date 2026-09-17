import { describe, expect, it } from 'vitest';
import { AUDIT_ACTOR_SYSTEM, parseMulti, serializeMulti, AuditLogFilterSchema } from './types';

describe('parseMulti / serializeMulti', () => {
	it('splits, trims, drops empties, and de-duplicates while preserving order', () => {
		expect(parseMulti('danger, warning ,danger,,notice')).toEqual(['danger', 'warning', 'notice']);
	});

	it('returns an empty list for absent or blank input', () => {
		expect(parseMulti(null)).toEqual([]);
		expect(parseMulti(undefined)).toEqual([]);
		expect(parseMulti('')).toEqual([]);
		expect(parseMulti(' , , ')).toEqual([]);
	});

	it('joins a selection back into one param, or null when empty', () => {
		expect(serializeMulti([])).toBeNull();
		expect(serializeMulti(['danger'])).toBe('danger');
		expect(serializeMulti(['danger', 'warning'])).toBe('danger,warning');
	});

	it('round-trips an event-category selection containing spaces', () => {
		const values = ['Logged In', 'Failed Login'];
		expect(parseMulti(serializeMulti(values))).toEqual(values);
	});
});

describe('AuditLogFilterSchema defaults', () => {
	it('defaults to an unfiltered, unsorted-by-nothing page', () => {
		const parsed = AuditLogFilterSchema.parse({});
		expect(parsed.severities).toEqual([]);
		expect(parsed.eventTypes).toEqual([]);
		expect(parsed.actors).toEqual([]);
		expect(parsed.from).toBe('');
		expect(parsed.to).toBe('');
		expect(parsed.page).toBe(1);
		expect(parsed.sorts).toEqual([{ column: 'timestamp', dir: 'desc' }]);
	});

	it('rejects an unknown severity value', () => {
		expect(AuditLogFilterSchema.safeParse({ severities: ['super_danger'] }).success).toBe(false);
	});

	it('exposes the system actor sentinel', () => {
		expect(AUDIT_ACTOR_SYSTEM).toBe('system');
	});
});
