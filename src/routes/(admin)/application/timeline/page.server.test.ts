import { beforeEach, describe, expect, it, vi } from 'vitest';
import { actions } from './+page.server';

const { insertAuditLogMock } = vi.hoisted(() => ({
	insertAuditLogMock: vi.fn()
}));

vi.mock('$lib/server/services/audit', () => ({ insertAuditLog: insertAuditLogMock }));

const ADMIN_ID = 'a47ac10b-58cc-4372-a567-0e02b2c3d499';
const APP_ID = 'b47ac10b-58cc-4372-a567-0e02b2c3d479';

function makeSupabase(permissions: string[], target: Record<string, unknown> | null = null) {
	const rpc = vi.fn((fn: string) => {
		if (fn === 'get_my_permissions') return Promise.resolve({ data: permissions });
		if (fn === 'get_my_profile') {
			return Promise.resolve({
				data: { first_name: 'Grace', middle_name: null, last_name: 'Hopper' }
			});
		}
		return Promise.resolve({ data: null });
	});
	const from = vi.fn(() => ({
		select: vi.fn(() => ({
			eq: vi.fn(() => ({
				maybeSingle: vi.fn().mockResolvedValue({ data: target, error: null })
			}))
		})),
		update: vi.fn(() => ({
			eq: vi.fn().mockResolvedValue({ data: null, error: null })
		})),
		insert: vi.fn().mockResolvedValue({ data: null, error: null })
	}));
	const schema = vi.fn(() => ({ rpc, from }));
	return { supabase: { schema }, rpc, from };
}

function makeContext(supabase: unknown, formData: FormData) {
	return {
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

function formData(entries: Record<string, string>): FormData {
	const fd = new FormData();
	for (const [key, value] of Object.entries(entries)) fd.set(key, value);
	return fd;
}

beforeEach(() => {
	vi.clearAllMocks();
});

describe('saveRemarks action — input-injection guard', () => {
	it('rejects markup in remarks and audits the attempt', async () => {
		const { supabase } = makeSupabase(['applications.edit']);

		const result = (await actions.saveRemarks(
			makeContext(
				supabase,
				formData({ application_id: APP_ID, remarks: '<script>alert(1)</script>' })
			) as never
		)) as { status: number };

		expect(result.status).toBe(400);
		expect(insertAuditLogMock).toHaveBeenCalledWith(
			supabase,
			expect.objectContaining({
				eventType: 'Input Injection Attempt',
				severityLevel: 'warning',
				details: expect.stringContaining('remarks')
			})
		);
	});

	it('proceeds past the guard for clean remarks', async () => {
		const { supabase, from } = makeSupabase(['applications.edit'], {
			remarks: 'previous',
			title_of_invention: 'Widget'
		});

		await actions.saveRemarks(
			makeContext(supabase, formData({ application_id: APP_ID, remarks: 'Clean notes' })) as never
		);

		expect(from).toHaveBeenCalledWith('ip_applications');
		expect(insertAuditLogMock).not.toHaveBeenCalledWith(
			supabase,
			expect.objectContaining({ eventType: 'Input Injection Attempt' })
		);
	});
});

describe('addTask action — input-injection guard', () => {
	it('rejects markup in the title and audits the attempt', async () => {
		const { supabase } = makeSupabase(['applications.edit']);

		const result = (await actions.addTask(
			makeContext(
				supabase,
				formData({
					application_id: APP_ID,
					title: '<img src=x onerror=alert(1)>',
					description: '',
					assigned_to: '',
					due_date: ''
				})
			) as never
		)) as { status: number };

		expect(result.status).toBe(400);
		expect(insertAuditLogMock).toHaveBeenCalledWith(
			supabase,
			expect.objectContaining({
				eventType: 'Input Injection Attempt',
				details: expect.stringContaining('title')
			})
		);
	});

	it('rejects markup in the description and audits the attempt', async () => {
		const { supabase } = makeSupabase(['applications.edit']);

		const result = (await actions.addTask(
			makeContext(
				supabase,
				formData({
					application_id: APP_ID,
					title: 'Legit task',
					description: '<svg onload=alert(1)>',
					assigned_to: '',
					due_date: ''
				})
			) as never
		)) as { status: number };

		expect(result.status).toBe(400);
		expect(insertAuditLogMock).toHaveBeenCalledWith(
			supabase,
			expect.objectContaining({
				eventType: 'Input Injection Attempt',
				details: expect.stringContaining('description')
			})
		);
	});

	it('proceeds past the guard for clean input', async () => {
		const { supabase, from } = makeSupabase(['applications.edit'], {
			title_of_invention: 'Widget',
			team_assigned: null
		});

		await actions.addTask(
			makeContext(
				supabase,
				formData({
					application_id: APP_ID,
					title: 'Legit task',
					description: 'A normal description',
					assigned_to: '',
					due_date: '2026-08-17'
				})
			) as never
		);

		expect(from).toHaveBeenCalledWith('application_tasks');
		expect(insertAuditLogMock).not.toHaveBeenCalledWith(
			supabase,
			expect.objectContaining({ eventType: 'Input Injection Attempt' })
		);
	});
});
