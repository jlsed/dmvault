import { redirect, type RequestHandler } from '@sveltejs/kit';

/** Shared sign-out endpoint — any admin page can POST here (e.g. the navbar user menu). */
export const POST: RequestHandler = async ({ locals: { supabase } }) => {
	const { error } = await supabase.auth.signOut();
	if (error) console.error('Sign-out failed:', error);
	redirect(303, '/login');
};
