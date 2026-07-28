import { z } from 'zod';

export const loginSchema = z.object({
	email: z.email({ message: 'Please enter a valid email address' }),
	password: z.string().min(7, { message: 'Password must be at least 7 characters long' })
});

export type LoginFormData = z.infer<typeof loginSchema>;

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
