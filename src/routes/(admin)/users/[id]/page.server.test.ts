import { beforeEach, describe, expect, it, vi } from 'vitest';
import { actions } from './+page.server';

const { insertAuditLogMock, fetchUserProfileDetailMock } = vi.hoisted(() => ({
	insertAuditLogMock: vi.fn(),
	fetchUserProfileDetailMock: vi.fn()
}));

vi.mock('$lib/server/services/audit', () => ({ insertAuditLog: insertAuditLogMock }));
vi.mock('$lib/server/queries/users', () => ({
	fetchUserProfileDetail: fetchUserProfileDetailMock,
	fetchRolesWithPermissions: vi.fn(),
	fetchUserActivity: vi.fn()
}));

const ADMIN_ID = 'a47ac10b-58cc-4372-a567-0e02b2c3d499';
const USER_ID = 'c47ac10b-58cc-4372-a567-0e02b2c3d478';

const TARGET = {
	user_id: USER_ID,
	role: 'Case Manager',
	first_name: 'John',
	middle_name: null,
	last_name: 'Doe',
	is_active: true,
	contact_number: '+63 917 555 0101',
	address: '123 Taguig',
	created_at: '2026-01-01T00:00:00.000Z',
	email: 'john@example.com',
	has_secret: true,
	effective_permissions: []
};

function makeSupabase(permissions: string[]) {
	const rpc = vi.fn((fn: string) => {
		if (fn === 'get_my_permissions') return Promise.resolve({ data: permissions });
		if (fn === 'get_my_profile') {
			return Promise.resolve({
				data: { first_name: 'Grace', middle_name: null, last_name: 'Hopper' }
			});
		}
		return Promise.resolve({ data: null });
	});
	const update = vi.fn(() => ({
		eq: vi.fn().mockResolvedValue({ error: null })
	}));
	const from = vi.fn(() => ({ update }));
	const schema = vi.fn(() => ({ rpc, from }));
	return { supabase: { schema }, rpc, from };
}

function makeContext(supabase: unknown, formData: FormData) {
	return {
		params: { id: USER_ID },
		request: { formData: async () => formData },
		locals: {
			supabase,
			safeGetSession: async () => ({
				session: { user: { id: ADMIN_ID, email: 'admin@example.com' } }
			})
		},
		getClientAddress: () => '127.0.0.1'
	};
}

function formData(payload: unknown): FormData {
	const fd = new FormData();
	fd.set('payload', JSON.stringify(payload));
	return fd;
}

const VALID_PAYLOAD = {
	first_name: 'Jane',
	last_name: 'Doe',
	middle_name: null,
	role: 'Case Manager',
	contact_number: '+63 917 555 0101',
	address: '456 Makati',
	is_active: true
};

beforeEach(() => {
	vi.clearAllMocks();
	fetchUserProfileDetailMock.mockResolvedValue(TARGET);
});

describe('saveUser action — input-injection guard', () => {
	it('rejects markup in a name field and audits the attempt', async () => {
		const { supabase } = makeSupabase(['users.edit']);

		const result = (await actions.saveUser(
			makeContext(
				supabase,
				formData({ ...VALID_PAYLOAD, first_name: '<script>alert(1)</script>' })
			) as never
		)) as { status: number };

		expect(result.status).toBe(400);
		expect(insertAuditLogMock).toHaveBeenCalledWith(
			supabase,
			expect.objectContaining({
				eventType: 'Input Injection Attempt',
				severityLevel: 'warning',
				details: expect.stringContaining('first_name')
			})
		);
	});

	it('rejects markup in the address field and audits the attempt', async () => {
		const { supabase } = makeSupabase(['users.edit']);

		const result = (await actions.saveUser(
			makeContext(
				supabase,
				formData({ ...VALID_PAYLOAD, address: '<img src=x onerror=alert(1)>' })
			) as never
		)) as { status: number };

		expect(result.status).toBe(400);
		expect(insertAuditLogMock).toHaveBeenCalledWith(
			supabase,
			expect.objectContaining({
				eventType: 'Input Injection Attempt',
				details: expect.stringContaining('address')
			})
		);
	});

	it('proceeds past the guard and audits the edit for clean input', async () => {
		const { supabase } = makeSupabase(['users.edit']);

		await actions.saveUser(makeContext(supabase, formData(VALID_PAYLOAD)) as never);

		expect(insertAuditLogMock).toHaveBeenCalledWith(
			supabase,
			expect.objectContaining({ eventType: 'Edited Account' })
		);
		expect(insertAuditLogMock).not.toHaveBeenCalledWith(
			supabase,
			expect.objectContaining({ eventType: 'Input Injection Attempt' })
		);
	});
});
