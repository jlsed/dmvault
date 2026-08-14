import { afterEach, describe, expect, it, vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';
import { load } from './+page.server';

function createMockSupabase(
	permissions: string[] | null,
	queryData: unknown[] = [],
	queryCount = 0
) {
	const chain = {
		select: vi.fn().mockReturnThis(),
		or: vi.fn().mockReturnThis(),
		eq: vi.fn().mockReturnThis(),
		order: vi.fn().mockReturnThis(),
		range: vi.fn().mockResolvedValue({
			data: queryData,
			count: queryCount,
			error: null
		})
	};

	return {
		schema: vi.fn().mockReturnValue({
			rpc: vi.fn().mockImplementation((rpcName: string) => {
				if (rpcName === 'get_my_permissions') {
					return Promise.resolve({ data: permissions, error: null });
				}
				return Promise.resolve({ data: null, error: null });
			}),
			from: vi.fn().mockReturnValue(chain)
		})
	} as unknown as SupabaseClient;
}

describe('audit-logs page.server load', () => {
	afterEach(() => {
		vi.unstubAllGlobals();
	});

	it('throws 403 when user lacks audit_logs.view permission', async () => {
		const mockSupabase = createMockSupabase(['files.view']);
		const event = {
			url: new URL('http://localhost/audit-logs'),
			depends: vi.fn(),
			locals: { supabase: mockSupabase }
		};

		await expect(load(event as unknown as Parameters<typeof load>[0])).rejects.toMatchObject({
			status: 403,
			body: { message: 'Unauthorized access to audit logs' }
		});
	});

	it('loads audit logs when user has audit_logs.view permission', async () => {
		const mockLog = {
			log_id: '123e4567-e89b-12d3-a456-426614174000',
			actor_id: '987e6543-e21b-12d3-a456-426614174000',
			details: 'Updated settings',
			severity_level: 'notice',
			ip_address: '127.0.0.1',
			event_type: 'settings.update',
			changes: null,
			timestamp: '2026-07-31T08:00:00Z',
			user_profiles: { first_name: 'Alice', last_name: 'Smith', role: 'admin' }
		};

		const mockSupabase = createMockSupabase(['audit_logs.view'], [mockLog], 1);
		const dependsFn = vi.fn();
		const event = {
			url: new URL('http://localhost/audit-logs?q=settings&severity=notice&page=1&page_size=10'),
			depends: dependsFn,
			locals: { supabase: mockSupabase }
		};

		const res = await load(event as unknown as Parameters<typeof load>[0]);

		expect(dependsFn).toHaveBeenCalledWith('db:audit-logs');
		expect(res.totalCount).toBe(1);
		expect(res.logs).toHaveLength(1);
		expect(res.logs[0].log_id).toBe('123e4567-e89b-12d3-a456-426614174000');
		// Loopback IP resolves locally as a private network, no GeoIP call needed.
		expect(res.logs[0].ip_location).toBe('Private network');
		expect(res.permissions).toEqual(['audit_logs.view']);
		expect(res.filters.search).toBe('settings');
		expect(res.filters.severity).toBe('notice');
	});

	it('enriches public IPs with a GeoIP location label', async () => {
		const mockLog = {
			log_id: '123e4567-e89b-12d3-a456-426614174000',
			actor_id: '987e6543-e21b-12d3-a456-426614174000',
			details: 'Logged In',
			severity_level: 'notice',
			ip_address: '8.8.8.8',
			event_type: 'Logged In',
			changes: null,
			timestamp: '2026-07-31T08:00:00Z',
			user_profiles: null
		};

		vi.stubGlobal(
			'fetch',
			vi.fn().mockResolvedValue({
				ok: true,
				json: async () => ({
					success: true,
					city: 'Mountain View',
					region: 'California',
					country: 'United States'
				})
			})
		);

		const mockSupabase = createMockSupabase(['audit_logs.view'], [mockLog], 1);
		const event = {
			url: new URL('http://localhost/audit-logs'),
			depends: vi.fn(),
			locals: { supabase: mockSupabase }
		};

		const res = await load(event as unknown as Parameters<typeof load>[0]);
		expect(res.logs[0].ip_location).toBe('Mountain View, United States');
	});
});
