import type { UserProfile } from '$lib/features/auth/types';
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

	return { user: session.user, profile: profile ?? null, permissions: permissions ?? [] };
}) satisfies LayoutServerLoad;
