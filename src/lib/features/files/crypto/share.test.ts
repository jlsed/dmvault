import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';
import type { FileDek, FileMetadata, KeyDirectoryEntry } from '../types';

const { logAudit, notifyUser, reEncryptDek } = vi.hoisted(() => ({
	logAudit: vi.fn(),
	notifyUser: vi.fn(),
	reEncryptDek: vi.fn(() => ({
		success: true,
		encrypted_dek_hex: 'rewrapped-dek',
		dek_nonce_hex: 'dek-nonce',
		ephemeral_public_key_hex: 'ephemeral-pk',
		error_message: ''
	}))
}));

vi.mock('$lib/pkg/rust', () => ({ re_encrypt_dek_in_vault: reEncryptDek }));
vi.mock('./vault', () => ({
	initWasm: vi.fn().mockResolvedValue(undefined),
	hexToBytes: vi.fn(() => new Uint8Array(0))
}));
vi.mock('$lib/services/audit-client', () => ({ logAudit }));
vi.mock('$lib/services/notification-client', () => ({ notifyUser }));

import { resolveShareActor, shareAllFilesWithUser, shareFileWithUser } from './share';

const ACTOR_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const TARGET_ID = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const APP_ID = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const FILE_ID = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';

/** Minimal supabase-js stand-in capturing file_dek inserts + profile RPC. */
function makeSupabase(options: { insertError?: { code?: string; message: string } } = {}) {
	const insert = vi.fn().mockResolvedValue({ error: options.insertError ?? null });
	const from = vi.fn().mockReturnValue({ insert });
	const rpc = vi.fn().mockResolvedValue({
		data: [{ user_id: ACTOR_ID, first_name: 'John', middle_name: 'Paul', last_name: 'Sedillo' }],
		error: null
	});
	const client = { schema: vi.fn().mockReturnValue({ from, rpc }) } as unknown as SupabaseClient;
	return { client, from, insert, rpc };
}

function makeFile(overrides: Partial<FileMetadata> = {}): FileMetadata {
	return {
		file_id: FILE_ID,
		application_id: APP_ID,
		uploader_id: ACTOR_ID,
		uploader_name: null,
		file_name: 'patent-spec.pdf',
		mime_type: 'application/pdf',
		size: 1024,
		storage_path: 'app/file',
		original_hash: 'hash',
		encrypted_hash: 'ehash',
		file_nonce: 'nonce',
		current_version: 1,
		category: 'Specification',
		is_archived: false,
		archived_at: null,
		created_at: '2026-08-08T00:00:00Z',
		updated_at: '2026-08-08T00:00:00Z',
		...overrides
	};
}

const myDek: FileDek = {
	dek_id: 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
	file_id: FILE_ID,
	user_id: ACTOR_ID,
	encrypted_dek: 'aa',
	dek_nonce: 'bb',
	ephemeral_public_key: 'cc',
	created_at: '2026-08-08T00:00:00Z'
};

const target: KeyDirectoryEntry = {
	user_id: TARGET_ID,
	public_key: 'dd',
	first_name: 'Jane',
	middle_name: null,
	last_name: 'Roe',
	role: 'Patent Team'
};

beforeEach(() => {
	vi.clearAllMocks();
});

describe('shareFileWithUser', () => {
	it('inserts the re-wrapped DEK grant for the target user', async () => {
		const { client, from, insert } = makeSupabase();

		const result = await shareFileWithUser({ supabase: client, file: makeFile(), myDek, target });

		expect(result.success).toBe(true);
		expect(from).toHaveBeenCalledWith('file_dek');
		expect(insert).toHaveBeenCalledWith({
			file_id: FILE_ID,
			user_id: TARGET_ID,
			encrypted_dek: 'rewrapped-dek',
			dek_nonce: 'dek-nonce',
			ephemeral_public_key: 'ephemeral-pk'
		});
	});

	it('notifies the recipient with a link to the application vault', async () => {
		const { client } = makeSupabase();

		await shareFileWithUser({ supabase: client, file: makeFile(), myDek, target });

		expect(notifyUser).toHaveBeenCalledWith(client, TARGET_ID, {
			actorId: ACTOR_ID,
			title: 'File Shared With You',
			message: 'J. P. Sedillo shared a file with you: patent-spec.pdf',
			link: `/application/${APP_ID}`
		});
	});

	it('writes a SHARE_FILE audit entry with a structured recipient diff', async () => {
		const { client } = makeSupabase();

		await shareFileWithUser({ supabase: client, file: makeFile(), myDek, target });

		expect(logAudit).toHaveBeenCalledWith({
			eventType: 'SHARE_FILE',
			details: 'shared file "patent-spec.pdf" with Jane Roe',
			severityLevel: 'notice',
			changes: {
				file: { old: null, new: 'patent-spec.pdf' },
				shared_with: { old: null, new: 'Jane Roe' }
			}
		});
	});

	it('reuses a caller-provided actor instead of hitting the profile RPC', async () => {
		const { client, rpc } = makeSupabase();

		await shareFileWithUser({
			supabase: client,
			file: makeFile(),
			myDek,
			target,
			actor: { id: ACTOR_ID, name: 'J. P. Sedillo' }
		});

		expect(rpc).not.toHaveBeenCalled();
		expect(notifyUser).toHaveBeenCalledWith(
			client,
			TARGET_ID,
			expect.objectContaining({ actorId: ACTOR_ID })
		);
	});

	it('sends no notification or audit entry when the grant insert fails', async () => {
		const { client } = makeSupabase({ insertError: { message: 'rls violation' } });

		const result = await shareFileWithUser({ supabase: client, file: makeFile(), myDek, target });

		expect(result).toEqual({ success: false, error: 'rls violation' });
		expect(notifyUser).not.toHaveBeenCalled();
		expect(logAudit).not.toHaveBeenCalled();
	});

	it('reports existing access on a unique-grant conflict without notifying', async () => {
		const { client } = makeSupabase({ insertError: { code: '23505', message: 'duplicate' } });

		const result = await shareFileWithUser({ supabase: client, file: makeFile(), myDek, target });

		expect(result).toEqual({ success: false, error: 'This user already has access.' });
		expect(notifyUser).not.toHaveBeenCalled();
		expect(logAudit).not.toHaveBeenCalled();
	});
});

describe('shareAllFilesWithUser', () => {
	it('sends one notification and one audit entry per shared file', async () => {
		const { client, rpc } = makeSupabase();
		const fileB = makeFile({
			file_id: 'ffffffff-ffff-4fff-8fff-ffffffffffff',
			file_name: 'claims.pdf'
		});
		const deks = new Map<string, FileDek>([
			[FILE_ID, myDek],
			[fileB.file_id, { ...myDek, file_id: fileB.file_id }]
		]);

		const result = await shareAllFilesWithUser({
			supabase: client,
			files: [makeFile(), fileB],
			myDeks: deks,
			target
		});

		expect(result).toEqual({
			success: true,
			data: { shared: 2, alreadyHadAccess: 0, skipped: 0, failed: [] }
		});
		expect(notifyUser).toHaveBeenCalledTimes(2);
		expect(notifyUser).toHaveBeenCalledWith(
			client,
			TARGET_ID,
			expect.objectContaining({ message: 'J. P. Sedillo shared a file with you: patent-spec.pdf' })
		);
		expect(notifyUser).toHaveBeenCalledWith(
			client,
			TARGET_ID,
			expect.objectContaining({ message: 'J. P. Sedillo shared a file with you: claims.pdf' })
		);
		expect(logAudit).toHaveBeenCalledTimes(2);
		// The actor profile is resolved once for the whole batch.
		expect(rpc).toHaveBeenCalledTimes(1);
	});

	it('skips files the caller holds no DEK for, without notifying', async () => {
		const { client } = makeSupabase();

		const result = await shareAllFilesWithUser({
			supabase: client,
			files: [makeFile()],
			myDeks: new Map(),
			target
		});

		expect(result).toEqual({
			success: true,
			data: { shared: 0, alreadyHadAccess: 0, skipped: 1, failed: [] }
		});
		expect(notifyUser).not.toHaveBeenCalled();
		expect(logAudit).not.toHaveBeenCalled();
	});
});

describe('resolveShareActor', () => {
	it('formats the profile name for notification messages', async () => {
		const { client } = makeSupabase();

		const actor = await resolveShareActor(client);

		expect(actor).toEqual({ id: ACTOR_ID, name: 'J. P. Sedillo' });
	});
});
