import { z } from 'zod';

export const loginSchema = z.object({
	email: z.email({ message: 'Please enter a valid email address' }),
	password: z.string().min(7, { message: 'Password must be at least 7 characters long' })
});

export type LoginFormData = z.infer<typeof loginSchema>;

/**
 * First-time account setup (invite flow). The chosen password is BOTH the
 * login password and the key-derivation password: the client generates the
 * X25519 master keypair via WASM before submitting, so the server receives
 * only encrypted key material and requires the full payload.
 */
export const setupAccountSchema = z
	.object({
		password: z.string().min(7, { message: 'Password must be at least 7 characters long' }),
		confirmPassword: z.string(),
		encrypted_private_key: z.string().min(1, { message: 'Missing encrypted private key' }),
		public_key: z.string().min(1, { message: 'Missing public key' }),
		pk_salt: z.string().min(1, { message: 'Missing key salt' }),
		pk_nonce: z.string().min(1, { message: 'Missing key nonce' }),
		recovery_encrypted_private_key: z
			.string()
			.min(1, { message: 'Missing recovery encrypted private key' }),
		recovery_salt: z.string().min(1, { message: 'Missing recovery salt' }),
		recovery_nonce: z.string().min(1, { message: 'Missing recovery nonce' })
	})
	.refine((data) => data.password === data.confirmPassword, {
		message: 'Passwords do not match',
		path: ['confirmPassword']
	});

export type SetupAccountFormData = z.infer<typeof setupAccountSchema>;

/** Shape of `private.user_profiles`, as returned by the `api.get_my_profile` RPC. */
export interface UserProfile {
	user_id: string;
	role: string;
	first_name: string | null;
	middle_name: string | null;
	last_name: string | null;
	is_active: boolean;
	contact_number: string | null;
	address: string | null;
	created_at: string;
	updated_at: string;
}
