import { PUBLIC_SUPABASE_PUBLISHABLE_KEY, PUBLIC_SUPABASE_URL } from '$env/static/public';
import { createServerClient as createClient } from '@supabase/ssr';
import type { RequestEvent } from '@sveltejs/kit';

/**
 * Creates a Supabase server client wired to SvelteKit's cookie API.
 *
 * The `setAll` callback updates both the current request (so server load
 * functions see the fresh token) and the outgoing response (so the browser
 * saves it for next time).
 */
export function createServerClient(event: RequestEvent) {
	return createClient(PUBLIC_SUPABASE_URL, PUBLIC_SUPABASE_PUBLISHABLE_KEY, {
		cookies: {
			getAll: () => event.cookies.getAll(),
			setAll: (cookiesToSet) => {
				cookiesToSet.forEach(({ name, value, options }) => {
					event.cookies.set(name, value, {
						...options,
						path: '/'
					});
				});
			}
		}
	});
}
