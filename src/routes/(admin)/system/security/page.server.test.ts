import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';

const { fetchBlockedIpEntriesMock, invalidateBlockedIpCacheMock } = vi.hoisted(() => ({
	fetchBlockedIpEntriesMock: vi.fn(),
	invalidateBlockedIpCacheMock: vi.fn()
}));

vi.mock('$lib/server/queries/blocked-ips', () => ({
	fetchBlockedIpEntries: fetchBlockedIpEntriesMock
}));

vi.mock('$lib/server/services/blocked-ip', () => ({
	invalidateBlockedIpCache: invalidateBlockedIpCacheMock
}));

import { actions, load } from './+page.server';

const BLOCK_ID = '123e4567-e89b-12d3-a456-426614174000';
const USER_ID = 'a47ac10b-58cc-4372-a567-0e02b2c3d499';

/** The shape supabase-js produces for a failed fetch (undici timeout). */
const TRANSPORT_ERROR = {
	message: 'TypeError: fetch failed',
	details: 'ConnectTimeoutError: Connect Timeout Error',
	hint: '',
	code: ''
};

const ENTRY = {
	id: BLOCK_ID,
	ip_address: '203.0.113.9',
	reason: 'Blocked from audit log: Failed Login',
	blocked_by: null,
	blocked_by_name: 'System',
	source_log_id: null,
	created_at: '2026-10-31T08:00:00Z',
	expires_at: null
};

interface ActionFailure {
	status: number;
	data: { message: string };
}

interface ActionSuccess {
	success: boolean;
	message: string;
}

function makeSupabase(
	permissions: string[] | null,
	permissionError: unknown = null,
	unblockResult: { data: unknown; error: unknown } = { data: null, error: null }
) {
	const rpc = vi.fn((fn: string) => {
		if (fn === 'get_my_permissions') {
			return Promise.resolve({ data: permissions, error: permissionError });
		}
		if (fn === 'unblock_ip') {
			return Promise.resolve(unblockResult);
		}
		return Promise.resolve({ data: null, error: null });
	});
	return {
		supabase: { schema: vi.fn().mockReturnValue({ rpc }) } as unknown as SupabaseClient,
		rpc
	};
}

function makeLoadEvent(supabase: SupabaseClient) {
	return { depends: vi.fn(), locals: { supabase } };
}

function makeActionEvent(
	supabase: SupabaseClient,
	options: {
		fields?: Record<string, string>;
		address?: string;
		addressFails?: boolean;
		session?: unknown;
	} = {}
) {
	const body = new URLSearchParams({ block_id: BLOCK_ID, ...options.fields });
	const request = new Request('http://localhost/system/security?/unblockIp', {
		method: 'POST',
		headers: { 'content-type': 'application/x-www-form-urlencoded' },
		body
	});
	const safeGetSession = vi.fn().mockResolvedValue({
		session:
			options.session === undefined
				? { user: { id: USER_ID } }
				: (options.session as { user: { id: string } } | null)
	});
	const getClientAddress = vi.fn(() => {
		if (options.addressFails) throw new Error('no address');
		return options.address ?? '::1';
	});

	return {
		request,
		locals: { supabase, safeGetSession },
		getClientAddress
	} as unknown as Parameters<typeof actions.unblockIp>[0];
}

describe('system/security load', () => {
	beforeEach(() => {
		fetchBlockedIpEntriesMock.mockReset();
		invalidateBlockedIpCacheMock.mockReset();
		fetchBlockedIpEntriesMock.mockResolvedValue({ entries: [], error: null });
	});

	afterEach(() => {
		vi.restoreAllMocks();
	});

	it('403 when the permission check verified a denial', async () => {
		const { supabase } = makeSupabase(['security.ip_unban']);

		await expect(load(makeLoadEvent(supabase) as never)).rejects.toMatchObject({ status: 403 });
		expect(fetchBlockedIpEntriesMock).not.toHaveBeenCalled();
	});

	it('503 when the permission check cannot be reached', async () => {
		const errorSpy = vi.spyOn(console, 'error').mockImplementation(() => undefined);
		const { supabase } = makeSupabase(null, TRANSPORT_ERROR);

		await expect(load(makeLoadEvent(supabase) as never)).rejects.toMatchObject({ status: 503 });
		expect(errorSpy).toHaveBeenCalledWith(
			'Failed to load user permissions:',
			expect.objectContaining({ message: 'TypeError: fetch failed' })
		);
	});

	it('loads active blocks and canUnban for security.view + security.ip_unban', async () => {
		fetchBlockedIpEntriesMock.mockResolvedValue({ entries: [ENTRY], error: null });
		const { supabase } = makeSupabase(['security.view', 'security.ip_unban']);
		const event = makeLoadEvent(supabase);

		const result = await load(event as never);

		expect(event.depends).toHaveBeenCalledWith('app:security');
		expect(result).toEqual({
			entries: [ENTRY],
			loadError: null,
			canUnban: true
		});
	});

	it('keeps the list read-only with only security.view', async () => {
		fetchBlockedIpEntriesMock.mockResolvedValue({ entries: [ENTRY], error: null });
		const { supabase } = makeSupabase(['security.view']);

		const result = await load(makeLoadEvent(supabase) as never);

		expect(result.canUnban).toBe(false);
	});

	it('surfaces a blocked-list query failure without hiding it as an empty list', async () => {
		fetchBlockedIpEntriesMock.mockResolvedValue({
			entries: [],
			error: 'Failed to load blocked IP addresses.'
		});
		const { supabase } = makeSupabase(['security.view']);

		const result = await load(makeLoadEvent(supabase) as never);

		expect(result).toEqual({
			entries: [],
			loadError: 'Failed to load blocked IP addresses.',
			canUnban: false
		});
	});
});

describe('system/security unblockIp action', () => {
	beforeEach(() => {
		fetchBlockedIpEntriesMock.mockReset();
		invalidateBlockedIpCacheMock.mockReset();
	});

	afterEach(() => {
		vi.restoreAllMocks();
	});

	it('unblocks the selected block and invalidates the pre-auth cache', async () => {
		const { supabase, rpc } = makeSupabase(['security.ip_unban'], null, {
			data: { status: 'unblocked', ip_address: '203.0.113.9' },
			error: null
		});

		const result = (await actions.unblockIp(makeActionEvent(supabase))) as unknown as ActionSuccess;

		expect(result).toEqual({ success: true, message: 'IP address unblocked.' });
		expect(rpc).toHaveBeenCalledWith('unblock_ip', {
			p_block_id: BLOCK_ID,
			p_actor_ip: '127.0.0.1'
		});
		expect(invalidateBlockedIpCacheMock).toHaveBeenCalledTimes(1);
	});

	it('normalizes an IPv4-mapped caller address before the audit write', async () => {
		const { supabase, rpc } = makeSupabase(['security.ip_unban'], null, {
			data: { status: 'unblocked' },
			error: null
		});

		await actions.unblockIp(makeActionEvent(supabase, { address: '::ffff:198.51.100.7' }));

		expect(rpc).toHaveBeenCalledWith('unblock_ip', {
			p_block_id: BLOCK_ID,
			p_actor_ip: '198.51.100.7'
		});
	});

	it('denies callers without security.ip_unban', async () => {
		const { supabase, rpc } = makeSupabase(['security.view']);

		const result = (await actions.unblockIp(makeActionEvent(supabase))) as unknown as ActionFailure;

		expect(result.status).toBe(403);
		expect(rpc).not.toHaveBeenCalledWith('unblock_ip', expect.anything());
		expect(invalidateBlockedIpCacheMock).not.toHaveBeenCalled();
	});

	it('returns 503 when the permission check is unavailable', async () => {
		const errorSpy = vi.spyOn(console, 'error').mockImplementation(() => undefined);
		const { supabase } = makeSupabase(null, TRANSPORT_ERROR);

		const result = (await actions.unblockIp(makeActionEvent(supabase))) as unknown as ActionFailure;

		expect(result.status).toBe(503);
		expect(errorSpy).toHaveBeenCalled();
	});

	it('returns 401 without a session', async () => {
		const { supabase } = makeSupabase(['security.ip_unban']);

		const result = (await actions.unblockIp(
			makeActionEvent(supabase, { session: null })
		)) as unknown as ActionFailure;

		expect(result.status).toBe(401);
	});

	it('rejects an invalid block id before the RPC', async () => {
		const { supabase, rpc } = makeSupabase(['security.ip_unban']);

		const result = (await actions.unblockIp(
			makeActionEvent(supabase, { fields: { block_id: 'not-a-uuid' } })
		)) as unknown as ActionFailure;

		expect(result.status).toBe(400);
		expect(rpc).not.toHaveBeenCalledWith('unblock_ip', expect.anything());
	});

	it('rejects an unverifiable client address', async () => {
		const { supabase, rpc } = makeSupabase(['security.ip_unban']);

		const result = (await actions.unblockIp(
			makeActionEvent(supabase, { addressFails: true })
		)) as unknown as ActionFailure;

		expect(result.status).toBe(400);
		expect(rpc).not.toHaveBeenCalledWith('unblock_ip', expect.anything());
	});

	it('reports a block that no longer exists', async () => {
		const { supabase } = makeSupabase(['security.ip_unban'], null, {
			data: { status: 'not_found' },
			error: null
		});

		const result = (await actions.unblockIp(makeActionEvent(supabase))) as unknown as ActionFailure;

		expect(result).toMatchObject({
			status: 404,
			data: { message: 'This blocked IP no longer exists.' }
		});
	});

	it('reports an unavailable caller IP from the RPC', async () => {
		const { supabase } = makeSupabase(['security.ip_unban'], null, {
			data: { status: 'actor_ip_unavailable' },
			error: null
		});

		const result = (await actions.unblockIp(makeActionEvent(supabase))) as unknown as ActionFailure;

		expect(result.status).toBe(400);
	});

	it('returns 500 when the RPC fails', async () => {
		const errorSpy = vi.spyOn(console, 'error').mockImplementation(() => undefined);
		const { supabase } = makeSupabase(['security.ip_unban'], null, {
			data: null,
			error: { message: 'boom' }
		});

		const result = (await actions.unblockIp(makeActionEvent(supabase))) as unknown as ActionFailure;

		expect(result.status).toBe(500);
		expect(errorSpy).toHaveBeenCalled();
		expect(invalidateBlockedIpCacheMock).not.toHaveBeenCalled();
	});
});
