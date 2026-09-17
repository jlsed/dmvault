import { afterEach, describe, expect, it, vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';
import { actions, load } from './+page.server';

const { fetchArchivedItemsMock, restoreArchivedItemsMock, insertAuditLogMock } = vi.hoisted(() => ({
	fetchArchivedItemsMock: vi.fn(),
	restoreArchivedItemsMock: vi.fn(),
	insertAuditLogMock: vi.fn()
}));

vi.mock('$lib/server/queries/archive', () => ({
	fetchArchivedItems: fetchArchivedItemsMock,
	restoreArchivedItems: restoreArchivedItemsMock
}));
vi.mock('$lib/server/services/audit', () => ({ insertAuditLog: insertAuditLogMock }));
// Never reached unless the guard passes; stubbed so the import graph stays inert.
vi.mock('$lib/server/supabase/admin', () => ({ createServiceClient: () => ({}) }));
vi.mock('$lib/server/services/archive-purge', () => ({
	permanentlyDeleteArchivedItem: vi.fn()
}));

/** The shape supabase-js produces for a failed fetch (undici timeout). */
const TRANSPORT_ERROR = {
	message: 'TypeError: fetch failed',
	details: 'ConnectTimeoutError: Connect Timeout Error',
	hint: '',
	code: ''
};

const USER_ID = 'a47ac10b-58cc-4372-a567-0e02b2c3d499';
const CLIENT_ID = 'b47ac10b-58cc-4372-a567-0e02b2c3d479';

function makeSupabase(permissions: string[] | null, error: unknown = null) {
	const rpc = vi.fn().mockResolvedValue({ data: permissions, error });
	return { schema: vi.fn().mockReturnValue({ rpc }) } as unknown as SupabaseClient;
}

function makeLoadEvent(supabase: unknown) {
	return { depends: vi.fn(), locals: { supabase } };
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

function restoreFormData(): FormData {
	const fd = new FormData();
	fd.set('items', JSON.stringify([{ kind: 'client', id: CLIENT_ID }]));
	return fd;
}

function purgeFormData(): FormData {
	const fd = new FormData();
	fd.set('kind', 'client');
	fd.set('id', CLIENT_ID);
	fd.set('confirmation', 'DELETE');
	return fd;
}

describe('archive load — permission verification (503 ≠ 403)', () => {
	afterEach(() => {
		vi.restoreAllMocks();
	});

	it('403 when the check verified a denial', async () => {
		await expect(load(makeLoadEvent(makeSupabase(['users.view'])) as never)).rejects.toMatchObject({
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

	it('lists archived items when an *.archive permission is granted', async () => {
		fetchArchivedItemsMock.mockResolvedValue({ clients: [], applications: [], files: [] });

		const result = await load(makeLoadEvent(makeSupabase(['files.archive'])) as never);

		expect(result.items).toEqual([]);
		expect(result.canPurge).toBe(false);
		expect(result.loadError).toBeNull();
	});
});

describe('archive restoreItems action — permission verification (503 ≠ 403)', () => {
	afterEach(() => {
		vi.restoreAllMocks();
	});

	it('403 when the check verified a denial', async () => {
		const result = (await actions.restoreItems(
			makeActionEvent(makeSupabase(['users.view']), restoreFormData()) as never
		)) as { status: number };

		expect(result.status).toBe(403);
		expect(restoreArchivedItemsMock).not.toHaveBeenCalled();
	});

	it('503 when the permission check cannot be reached', async () => {
		const errorSpy = vi.spyOn(console, 'error').mockImplementation(() => undefined);

		const result = (await actions.restoreItems(
			makeActionEvent(makeSupabase(null, TRANSPORT_ERROR), restoreFormData()) as never
		)) as { status: number; data: { restoreError: string } };

		expect(result.status).toBe(503);
		expect(result.data.restoreError).toContain('Could not verify your permissions');
		expect(restoreArchivedItemsMock).not.toHaveBeenCalled();
		expect(errorSpy).toHaveBeenCalled();
	});
});

describe('archive deletePermanently action — permission verification (503 ≠ 403)', () => {
	afterEach(() => {
		vi.restoreAllMocks();
	});

	it('403 when the check verified a denial', async () => {
		const result = (await actions.deletePermanently(
			makeActionEvent(makeSupabase(['files.archive']), purgeFormData()) as never
		)) as { status: number };

		expect(result.status).toBe(403);
	});

	it('503 when the permission check cannot be reached', async () => {
		const errorSpy = vi.spyOn(console, 'error').mockImplementation(() => undefined);

		const result = (await actions.deletePermanently(
			makeActionEvent(makeSupabase(null, TRANSPORT_ERROR), purgeFormData()) as never
		)) as { status: number; data: { purgeError: string } };

		expect(result.status).toBe(503);
		expect(result.data.purgeError).toContain('Could not verify your permissions');
		expect(errorSpy).toHaveBeenCalled();
	});
});
