import type { UserProfile } from '$lib/features/auth/types';
import { UserSecretSchema } from '$lib/features/files/types';
import { redirect } from '@sveltejs/kit';
import type { LayoutServerLoad } from './$types';

export const load = (async ({ locals: { supabase, safeGetSession } }) => {
	const { session } = await safeGetSession();
	if (!session) redirect(303, '/login');

	const { data: profile, error } = await supabase
		.schema('api')
		.rpc('get_my_profile')
		.single<UserProfile>();

	if (error) console.error('Failed to load user profile:', error);

	// Effective permission keys for UI gating (RLS remains the enforcement layer).
	const { data: permissions, error: permError } = await supabase
		.schema('api')
		.rpc('get_my_permissions');

	if (permError) console.error('Failed to load user permissions:', permError);

	const { data: userSecret } = await supabase
		.schema('api')
		.from('user_secret')
		.select(
			'user_id, encrypted_private_key, public_key, pk_salt, pk_nonce, recovery_encrypted_private_key, recovery_salt, recovery_nonce, recovery_confirmed_at'
		)
		.maybeSingle();

	return {
		user: session.user,
		profile: profile ?? null,
		permissions: permissions ?? [],
		hasKeys: UserSecretSchema.safeParse(userSecret).success
	};
}) satisfies LayoutServerLoad;
