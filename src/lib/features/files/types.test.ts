import { describe, expect, it } from 'vitest';
import { UserSecretSchema } from './types';

const completeUserSecret = {
	user_id: 'd8b5980f-4ac4-4ad8-8bf5-5a92e50b5381',
	encrypted_private_key: 'ciphertext',
	public_key: 'public-key',
	pk_salt: 'salt',
	pk_nonce: 'nonce',
	recovery_encrypted_private_key: 'recovery-ciphertext',
	recovery_salt: 'recovery-salt',
	recovery_nonce: 'recovery-nonce',
	recovery_confirmed_at: '2026-07-29T00:00:00.000Z'
};

describe('UserSecretSchema', () => {
	it('accepts a recovery-confirmed key bootstrap', () => {
		expect(UserSecretSchema.safeParse(completeUserSecret).success).toBe(true);
	});

	it('rejects key rows without recovery confirmation or recovery wrapping', () => {
		expect(
			UserSecretSchema.safeParse({
				...completeUserSecret,
				recovery_confirmed_at: null
			}).success
		).toBe(false);
		expect(
			UserSecretSchema.safeParse({
				...completeUserSecret,
				recovery_salt: null
			}).success
		).toBe(false);
	});
});
