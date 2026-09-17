import { afterEach, describe, expect, it, vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';
import { actions, load } from './+page.server';

const { fetchFilingsReportMock, insertAuditLogMock } = vi.hoisted(() => ({
	fetchFilingsReportMock: vi.fn(),
	insertAuditLogMock: vi.fn()
}));

// Keep the pure `parseReportQuery` real; stub only the RPC-backed fetchers.
vi.mock('$lib/server/queries/reports', async (importOriginal) => {
	const actual = await importOriginal<typeof import('$lib/server/queries/reports')>();
	return { ...actual, fetchFilingsReport: fetchFilingsReportMock };
});
vi.mock('$lib/server/services/audit', () => ({ insertAuditLog: insertAuditLogMock }));

/** The shape supabase-js produces for a failed fetch (undici timeout). */
const TRANSPORT_ERROR = {
	message: 'TypeError: fetch failed',
	details: 'ConnectTimeoutError: Connect Timeout Error',
	hint: '',
	code: ''
};

const USER_ID = 'a47ac10b-58cc-4372-a567-0e02b2c3d499';

function makeSupabase(permissions: string[] | null, error: unknown = null) {
	const rpc = vi.fn((fn: string) => {
		if (fn === 'get_my_permissions') return Promise.resolve({ data: permissions, error });
		if (fn === 'get_my_profile') {
			return Promise.resolve({
				data: [{ first_name: 'Grace', middle_name: null, last_name: 'Hopper' }]
			});
		}
		return Promise.resolve({ data: null, error: null });
	});
	return { schema: vi.fn().mockReturnValue({ rpc }) } as unknown as SupabaseClient;
}

function makeLoadEvent(supabase: unknown, url = 'http://localhost/reports?report=filings') {
	return {
		url: new URL(url),
		depends: vi.fn(),
		locals: {
			supabase,
			safeGetSession: async () => ({ session: { user: { id: USER_ID, email: 'a@dmv.test' } } })
		}
	};
}

function makeActionEvent(supabase: unknown, formData: FormData) {
	return {
		request: { formData: async () => formData },
		locals: {
			supabase,
			safeGetSession: async () => ({ session: { user: { id: USER_ID, email: 'a@dmv.test' } } })
		},
		getClientAddress: () => '127.0.0.1'
	};
}

function exportFormData(): FormData {
	const fd = new FormData();
	fd.set('report', 'filings');
	fd.set('period', 'August 2026');
	fd.set('format', 'pdf');
	return fd;
}

describe('reports load — permission verification (503 ≠ 403)', () => {
	afterEach(() => {
		vi.restoreAllMocks();
	});

	it('403 when the check verified a denial', async () => {
		await expect(load(makeLoadEvent(makeSupabase(['files.view'])) as never)).rejects.toMatchObject({
			status: 403
		});
	});

	it('503 when the permission check cannot be reached', async () => {
		const errorSpy = vi.spyOn(console, 'error').mockImplementation(() => undefined);

		await expect(
			load(makeLoadEvent(makeSupabase(null, TRANSPORT_ERROR)) as never)
		).rejects.toMatchObject({ status: 503 });
		expect(errorSpy).toHaveBeenCalledWith(
			'Failed to load user permissions:',
			expect.objectContaining({ message: 'TypeError: fetch failed' })
		);
	});

	it('renders the report when reports.view is granted', async () => {
		fetchFilingsReportMock.mockResolvedValue({ total: 3 });

		const result = await load(makeLoadEvent(makeSupabase(['reports.view'])) as never);

		expect(result.filings).toEqual({ total: 3 });
		expect(result.auditLocked).toBe(false);
	});
});

describe('reports logExport action — permission verification (503 ≠ 403)', () => {
	afterEach(() => {
		vi.restoreAllMocks();
	});

	it('403 when the check verified a denial', async () => {
		const result = (await actions.logExport(
			makeActionEvent(makeSupabase(['reports.view']), exportFormData()) as never
		)) as { status: number };

		expect(result.status).toBe(403);
		expect(insertAuditLogMock).not.toHaveBeenCalled();
	});

	it('503 when the permission check cannot be reached', async () => {
		const errorSpy = vi.spyOn(console, 'error').mockImplementation(() => undefined);

		const result = (await actions.logExport(
			makeActionEvent(makeSupabase(null, TRANSPORT_ERROR), exportFormData()) as never
		)) as { status: number; data: { message: string } };

		expect(result.status).toBe(503);
		expect(result.data.message).toContain('Could not verify your permissions');
		expect(insertAuditLogMock).not.toHaveBeenCalled();
		expect(errorSpy).toHaveBeenCalled();
	});

	it('records the export when reports.generate is granted', async () => {
		const result = await actions.logExport(
			makeActionEvent(makeSupabase(['reports.generate']), exportFormData()) as never
		);

		expect(result).toEqual({ ok: true });
		expect(insertAuditLogMock).toHaveBeenCalledWith(
			expect.anything(),
			expect.objectContaining({ eventType: 'Generated Report' })
		);
	});
});
