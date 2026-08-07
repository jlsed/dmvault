import { beforeEach, describe, expect, it, vi } from 'vitest';
import { actions, load } from './+page.server';

const { deleteFileDekEq } = vi.hoisted(() => ({
	deleteFileDekEq: vi.fn().mockResolvedValue({ error: null })
}));

vi.mock('$lib/server/supabase/admin', () => ({
	createServiceClient: () => ({
		schema: () => ({
			from: (table: string) => {
				if (table !== 'file_dek') throw new Error(`Unexpected table: ${table}`);
				return { delete: () => ({ eq: deleteFileDekEq }) };
			}
		})
	})
}));

const userId = '123e4567-e89b-42d3-a456-426614174000';
const session = { user: { id: userId, email: 'recovering@example.com' } };

const recoveryMaterial = {
	recovery_encrypted_private_key: 'rec-enc-priv-key',
	recovery_salt: 'rec-salt',
	recovery_nonce: 'rec-nonce'
};

const recoveryPayload = {
	mode: 'recovery',
	password: 'brand new passphrase',
	confirmPassword: 'brand new passphrase',
	encrypted_private_key: 'rewrapped-enc-priv-key',
	public_key: '',
	pk_salt: 'new-salt',
	pk_nonce: 'new-nonce',
	recovery_encrypted_private_key: 'new-rec-enc-priv-key',
	recovery_salt: 'new-rec-salt',
	recovery_nonce: 'new-rec-nonce'
};

const freshPayload = { ...recoveryPayload, mode: 'fresh', public_key: 'new-pub-key' };

const makeSupabase = () => {
	const updateUser = vi.fn().mockResolvedValue({ error: null });
	const signOut = vi.fn().mockResolvedValue({ error: null });
	const maybeSingleSecret = vi.fn().mockResolvedValue({ data: null });
	const updateSecretEq = vi.fn().mockResolvedValue({ error: null });
	const updateSecret = vi.fn<(payload: Record<string, unknown>) => { eq: typeof updateSecretEq }>(
		() => ({ eq: updateSecretEq })
	);
	const upsertSecret = vi.fn().mockResolvedValue({ error: null });
	const singleProfile = vi.fn().mockResolvedValue({
		data: { first_name: 'Ada', middle_name: null, last_name: 'Lovelace' }
	});
	const insertAudit = vi.fn().mockResolvedValue({ error: null });

	const supabase = {
		auth: { updateUser, signOut },
		schema: vi.fn(() => ({
			from: (table: string) => {
				if (table === 'user_secret') {
					return {
						select: () => ({ eq: () => ({ maybeSingle: maybeSingleSecret }) }),
						update: updateSecret,
						upsert: upsertSecret
					};
				}
				if (table === 'user_profiles') {
					return { select: () => ({ eq: () => ({ single: singleProfile }) }) };
				}
				if (table === 'audit_logs') {
					return { insert: insertAudit };
				}
				throw new Error(`Unexpected table: ${table}`);
			}
		}))
	};

	return {
		supabase,
		updateUser,
		signOut,
		maybeSingleSecret,
		updateSecret,
		upsertSecret,
		insertAudit
	};
};

const makeRequest = (data: Record<string, string>) =>
	new Request('http://localhost/reset-password', {
		method: 'POST',
		body: new URLSearchParams(data)
	});

const makeLoadContext = (supabase: unknown, activeSession: unknown = session) => ({
	locals: {
		supabase,
		safeGetSession: vi.fn().mockResolvedValue({ session: activeSession })
	}
});

const makeActionContext = (
	request: Request,
	supabase: unknown,
	activeSession: unknown = session
) => ({
	request,
	locals: {
		supabase,
		safeGetSession: vi.fn().mockResolvedValue({ session: activeSession })
	},
	getClientAddress: () => '::1'
});

beforeEach(() => {
	vi.clearAllMocks();
});

describe('reset-password load', () => {
	it('redirects to /login without a session', async () => {
		const { supabase } = makeSupabase();
		await expect(load(makeLoadContext(supabase, null) as never)).rejects.toMatchObject({
			status: 303,
			location: '/login'
		});
	});

	it('reports no recovery key when there is no secret row', async () => {
		const { supabase } = makeSupabase();
		const result = await load(makeLoadContext(supabase) as never);

		expect(result).toHaveProperty('form');
		expect(result.hasRecoveryKey).toBe(false);
		expect(result.recoveryData).toBeNull();
	});

	it('exposes recovery material when the secret row is complete', async () => {
		const { supabase, maybeSingleSecret } = makeSupabase();
		maybeSingleSecret.mockResolvedValue({ data: recoveryMaterial });
		const result = await load(makeLoadContext(supabase) as never);

		expect(result.hasRecoveryKey).toBe(true);
		expect(result.recoveryData).toEqual(recoveryMaterial);
	});
});

describe('resetPassword action', () => {
	it('rejects an invalid payload before calling Supabase', async () => {
		const { supabase, updateUser } = makeSupabase();
		const result = await actions.resetPassword(
			makeActionContext(
				makeRequest({ ...recoveryPayload, password: 'short', confirmPassword: 'short' }),
				supabase
			) as never
		);

		expect(result).toMatchObject({ status: 400 });
		expect(updateUser).not.toHaveBeenCalled();
	});

	it('rejects fresh mode without a public key', async () => {
		const { supabase, updateUser } = makeSupabase();
		const result = await actions.resetPassword(
			makeActionContext(makeRequest({ ...freshPayload, public_key: '' }), supabase) as never
		);

		expect(result).toMatchObject({ status: 400 });
		expect(updateUser).not.toHaveBeenCalled();
	});

	it('returns 401 when the recovery session has expired', async () => {
		const { supabase, updateUser } = makeSupabase();
		const result = await actions.resetPassword(
			makeActionContext(makeRequest(recoveryPayload), supabase, null) as never
		);

		expect(result).toMatchObject({ status: 401 });
		expect(updateUser).not.toHaveBeenCalled();
	});

	it('maps the same_password auth error to a friendly message', async () => {
		const { supabase, updateUser, updateSecret } = makeSupabase();
		updateUser.mockResolvedValue({ error: { code: 'same_password', message: 'same' } });

		const result = (await actions.resetPassword(
			makeActionContext(makeRequest(recoveryPayload), supabase) as never
		)) as unknown as { status: number; data: { form: { message?: string } } };

		expect(result.status).toBe(422);
		expect(result.data.form.message).toContain('different from your current password');
		expect(updateSecret).not.toHaveBeenCalled();
	});

	it('recovery mode re-wraps without touching public_key, revokes others, audits, redirects', async () => {
		const { supabase, updateUser, updateSecret, upsertSecret, signOut, insertAudit } =
			makeSupabase();

		await expect(
			actions.resetPassword(makeActionContext(makeRequest(recoveryPayload), supabase) as never)
		).rejects.toMatchObject({ status: 303, location: '/dashboard' });

		expect(updateUser).toHaveBeenCalledWith({ password: recoveryPayload.password });

		const updateArg = updateSecret.mock.calls[0][0];
		expect(updateArg).toMatchObject({
			encrypted_private_key: recoveryPayload.encrypted_private_key,
			pk_salt: recoveryPayload.pk_salt,
			pk_nonce: recoveryPayload.pk_nonce,
			recovery_encrypted_private_key: recoveryPayload.recovery_encrypted_private_key,
			recovery_confirmed_at: expect.any(String)
		});
		expect(updateArg).not.toHaveProperty('public_key');

		expect(upsertSecret).not.toHaveBeenCalled();
		expect(deleteFileDekEq).not.toHaveBeenCalled();
		expect(signOut).toHaveBeenCalledWith({ scope: 'others' });
		expect(insertAudit).toHaveBeenCalledWith(
			expect.objectContaining({
				actor_id: userId,
				event_type: 'Changed Password',
				severity_level: 'warning',
				ip_address: '127.0.0.1'
			})
		);
	});

	it('fresh mode upserts the new keypair, purges stale DEKs, and redirects', async () => {
		const { supabase, updateSecret, upsertSecret } = makeSupabase();

		await expect(
			actions.resetPassword(makeActionContext(makeRequest(freshPayload), supabase) as never)
		).rejects.toMatchObject({ status: 303, location: '/dashboard' });

		expect(upsertSecret).toHaveBeenCalledWith(
			expect.objectContaining({
				user_id: userId,
				public_key: freshPayload.public_key,
				encrypted_private_key: freshPayload.encrypted_private_key,
				recovery_confirmed_at: expect.any(String)
			}),
			{ onConflict: 'user_id' }
		);
		expect(updateSecret).not.toHaveBeenCalled();
		expect(deleteFileDekEq).toHaveBeenCalledWith('user_id', userId);
	});

	it('surfaces a key-save failure after the password was already reset', async () => {
		const { supabase, upsertSecret, insertAudit } = makeSupabase();
		upsertSecret.mockResolvedValue({ error: { message: 'rls violation' } });

		const result = (await actions.resetPassword(
			makeActionContext(makeRequest(freshPayload), supabase) as never
		)) as unknown as { status: number; data: { form: { message?: string } } };

		expect(result.status).toBe(500);
		expect(result.data.form.message).toContain('Password was reset but key setup failed');
		expect(deleteFileDekEq).not.toHaveBeenCalled();
		expect(insertAudit).not.toHaveBeenCalled();
	});
});
