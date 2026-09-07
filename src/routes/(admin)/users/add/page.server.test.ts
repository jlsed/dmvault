import { beforeEach, describe, expect, it, vi } from 'vitest';
import { actions } from './+page.server';

const {
	superValidateMock,
	messageMock,
	insertAuditLogMock,
	fetchRolesMock,
	inviteUserByEmailMock
} = vi.hoisted(() => ({
	superValidateMock: vi.fn(),
	messageMock: vi.fn(),
	insertAuditLogMock: vi.fn(),
	fetchRolesMock: vi.fn(),
	inviteUserByEmailMock: vi.fn()
}));

vi.mock('sveltekit-superforms', () => ({
	superValidate: superValidateMock,
	message: messageMock
}));

vi.mock('sveltekit-superforms/adapters', () => ({
	zod4: (schema: unknown) => schema
}));

vi.mock('$lib/server/services/audit', () => ({ insertAuditLog: insertAuditLogMock }));
vi.mock('$lib/server/queries/users', () => ({ fetchRolesWithPermissions: fetchRolesMock }));
vi.mock('$lib/server/supabase/admin', () => ({
	createServiceClient: () => ({
		auth: { admin: { inviteUserByEmail: inviteUserByEmailMock } },
		schema: vi.fn(() => ({
			from: vi.fn(() => ({
				update: vi.fn(() => ({ eq: vi.fn().mockResolvedValue({ error: null }) }))
			}))
		}))
	})
}));

const ADMIN_ID = 'a47ac10b-58cc-4372-a567-0e02b2c3d499';
const ROLES = [{ name: 'Encoder', description: null, is_system: false, permissions: [] }];

const makeForm = (data: Record<string, string>) => ({ valid: true, data });

const makeSupabase = (permissions: string[] = ['users.create']) => {
	const rpc = vi.fn((fn: string) => {
		if (fn === 'get_my_permissions') return Promise.resolve({ data: permissions });
		if (fn === 'get_my_profile') {
			return Promise.resolve({
				data: {
					first_name: 'Grace',
					middle_name: null,
					last_name: 'Hopper',
					role: 'System Admin'
				}
			});
		}
		return Promise.resolve({ data: null });
	});
	const schema = vi.fn(() => ({ rpc }));
	return { supabase: { schema }, rpc };
};

const makeContext = (supabase: unknown, { session = true } = {}) => ({
	request: new Request('http://localhost/users/add', {
		method: 'POST',
		body: new URLSearchParams()
	}),
	url: new URL('http://localhost/users/add'),
	locals: {
		supabase,
		safeGetSession: async () => ({
			session: session ? { user: { id: ADMIN_ID, email: 'admin@example.com' } } : null
		})
	},
	getClientAddress: () => '127.0.0.1'
});

beforeEach(() => {
	vi.clearAllMocks();
	messageMock.mockImplementation(
		(form: unknown, text: string, opts?: { status?: number }) => ({
			form,
			message: text,
			status: opts?.status ?? 200
		})
	);
	fetchRolesMock.mockResolvedValue(ROLES);
});

describe('inviteUser action — input-injection guard', () => {
	it('rejects markup in a free-text field and audits the attempt', async () => {
		const { supabase } = makeSupabase();
		superValidateMock.mockResolvedValue(
			makeForm({
				first_name: 'Jane',
				middle_name: '',
				last_name: 'Doe',
				email: 'jane@dmv.ph',
				contact_number: '',
				address: '<script>alert(1)</script>',
				role: 'Encoder'
			})
		);

		const result = (await actions.inviteUser(makeContext(supabase) as never)) as {
			status: number;
		};

		expect(result.status).toBe(400);
		expect(insertAuditLogMock).toHaveBeenCalledWith(
			supabase,
			expect.objectContaining({
				eventType: 'Input Injection Attempt',
				severityLevel: 'warning',
				details: expect.stringContaining('address')
			})
		);
		expect(inviteUserByEmailMock).not.toHaveBeenCalled();
	});

	it('proceeds with the invite when all fields are clean', async () => {
		const { supabase } = makeSupabase();
		superValidateMock.mockResolvedValue(
			makeForm({
				first_name: 'Jane',
				middle_name: '',
				last_name: 'Doe',
				email: 'jane@dmv.ph',
				contact_number: '',
				address: '123 Main St',
				role: 'Encoder'
			})
		);
		inviteUserByEmailMock.mockResolvedValue({
			data: { user: { id: 'b47ac10b-58cc-4372-a567-0e02b2c3d401' } },
			error: null
		});

		const result = (await actions.inviteUser(makeContext(supabase) as never)) as {
			status: number;
		};

		expect(result.status).toBe(200);
		expect(inviteUserByEmailMock).toHaveBeenCalledWith('jane@dmv.ph', {
			redirectTo: 'http://localhost/auth/callback'
		});
		expect(insertAuditLogMock).toHaveBeenCalledWith(
			supabase,
			expect.objectContaining({ eventType: 'Added Account' })
		);
	});
});
