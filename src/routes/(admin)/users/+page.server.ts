import type { PageServerLoad } from './$types';
import { applyUserQuery, fetchUsers, parseUserQuery, PAGE_SIZE } from '$lib/server/queries/users';

export const load = (async ({ url, depends, locals: { supabase } }) => {
	depends('db:user-profiles');

	const params = parseUserQuery(url.searchParams);

	try {
		const allUsers = await fetchUsers(supabase);
		const page = applyUserQuery(allUsers, params);
		const roles = [...new Set(allUsers.map((user) => user.role))].sort((a, b) =>
			a.localeCompare(b)
		);

		return {
			users: page.users,
			pagination: {
				page: params.page,
				pageCount: page.pageCount,
				totalCount: page.totalCount,
				pageSize: PAGE_SIZE
			},
			filters: params,
			roles,
			error: null
		};
	} catch {
		return {
			users: [],
			pagination: { page: 1, pageCount: 1, totalCount: 0, pageSize: PAGE_SIZE },
			filters: params,
			roles: [],
			error:
				'We encountered an error while fetching data. The server might be temporarily unavailable. Please refresh the page.'
		};
	}
}) satisfies PageServerLoad;
