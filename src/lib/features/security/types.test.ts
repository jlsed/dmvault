import { describe, expect, it } from 'vitest';
import { BlockedIpEntrySchema, UnblockIpSchema } from './types';

const BLOCK_ID = '123e4567-e89b-12d3-a456-426614174000';
const USER_ID = 'a47ac10b-58cc-4372-a567-0e02b2c3d499';

describe('UnblockIpSchema', () => {
	it('accepts a UUID block id', () => {
		expect(UnblockIpSchema.parse({ block_id: BLOCK_ID })).toEqual({ block_id: BLOCK_ID });
	});

	it('rejects a malformed block id', () => {
		expect(UnblockIpSchema.safeParse({ block_id: 'not-a-uuid' }).success).toBe(false);
	});

	it('rejects extra keys', () => {
		expect(
			UnblockIpSchema.safeParse({ block_id: BLOCK_ID, ip_address: '203.0.113.9' }).success
		).toBe(false);
	});
});

describe('BlockedIpEntrySchema', () => {
	const ENTRY = {
		id: BLOCK_ID,
		ip_address: '203.0.113.9',
		reason: 'Blocked from audit log: Failed Login',
		blocked_by: USER_ID,
		blocked_by_name: 'J. D. Smith',
		source_log_id: null,
		created_at: '2026-10-31T08:00:00Z',
		expires_at: null
	};

	it('accepts a permanent block with nullable fields', () => {
		expect(BlockedIpEntrySchema.parse(ENTRY)).toEqual(ENTRY);
	});

	it('accepts a temporary block', () => {
		expect(
			BlockedIpEntrySchema.safeParse({
				...ENTRY,
				source_log_id: '987e6543-e21b-12d3-a456-426614174000',
				expires_at: '2026-11-07T08:00:00Z'
			}).success
		).toBe(true);
	});

	it('rejects a malformed row', () => {
		expect(BlockedIpEntrySchema.safeParse({ ...ENTRY, id: 'nope' }).success).toBe(false);
		expect(BlockedIpEntrySchema.safeParse({ ...ENTRY, blocked_by_name: 42 }).success).toBe(false);
	});
});
