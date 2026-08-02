import type { SupabaseClient } from '@supabase/supabase-js';
import {
	AdminUserSchema,
	RoleWithPermissionsSchema,
	DEFAULT_USER_SORT,
	USER_STATUS,
	USER_SORTABLE_COLUMNS,
	getUserDisplayName,
	getUserStatus,
	type AdminUser,
	type RoleWithPermissions,
	type UserSort,
	type UserSortColumn,
	type UserStatus
} from '$lib/features/users/types';

export const PAGE_SIZE = 10;

export interface UserQueryParams {
	page: number;
	search: string;
	role: string | 'all';
	status: UserStatus | 'all';
	sort: UserSort;
}

export interface UserPage {
	users: AdminUser[];
	totalCount: number;
	pageCount: number;
}

const DEFAULT_PARAMS: UserQueryParams = {
	page: 1,
	search: '',
	role: 'all',
	status: 'all',
	sort: DEFAULT_USER_SORT
};

/** Parses & validates the users list URL search params. Pure. */
export function parseUserQuery(searchParams: URLSearchParams): UserQueryParams {
	const rawPage = Number.parseInt(searchParams.get('page') ?? '', 10);
	const page = Number.isFinite(rawPage) && rawPage > 0 ? rawPage : DEFAULT_PARAMS.page;

	const search = (searchParams.get('search') ?? '').slice(0, 100).trim();

	const rawRole = (searchParams.get('role') ?? '').slice(0, 50).trim();
	const role = rawRole === '' ? DEFAULT_PARAMS.role : rawRole;

	const rawStatus = searchParams.get('status') ?? '';
	const status = (USER_STATUS as readonly string[]).includes(rawStatus)
		? (rawStatus as UserStatus)
		: DEFAULT_PARAMS.status;

	const [rawColumn, rawDir] = (searchParams.get('sort') ?? '').split(':');
	const sort: UserSort =
		(USER_SORTABLE_COLUMNS as readonly string[]).includes(rawColumn) &&
		(rawDir === 'asc' || rawDir === 'desc')
			? { column: rawColumn as UserSortColumn, dir: rawDir }
			: DEFAULT_PARAMS.sort;

	return { page, search, role, status, sort };
}

/**
 * Parses raw RPC rows one-by-one. Malformed rows are logged and skipped
 * instead of failing the whole page (resilient parsing rule).
 */
export function parseUserRows(rows: unknown[]): AdminUser[] {
	const users: AdminUser[] = [];
	for (const row of rows) {
		const parsed = AdminUserSchema.safeParse(row);
		if (parsed.success) {
			users.push(parsed.data);
		} else {
			console.warn(
				'Skipping malformed list_users row:',
				JSON.stringify(parsed.error.issues[0] ?? {})
			);
		}
	}
	return users;
}

/** Status sort order: active accounts first, then pending invites, then archived. */
const STATUS_RANK: Record<UserStatus, number> = { active: 0, invited: 1, archived: 2 };

function compareUsers(a: AdminUser, b: AdminUser, sort: UserSort): number {
	let result = 0;
	switch (sort.column) {
		case 'name':
			result = getUserDisplayName(a).localeCompare(getUserDisplayName(b));
			break;
		case 'email':
			result = (a.email ?? '').localeCompare(b.email ?? '');
			break;
		case 'role':
			result = a.role.localeCompare(b.role);
			break;
		case 'created_at':
			result = a.created_at.localeCompare(b.created_at);
			break;
		case 'status':
			result = STATUS_RANK[getUserStatus(a)] - STATUS_RANK[getUserStatus(b)];
			break;
	}
	return sort.dir === 'asc' ? result : -result;
}

/**
 * Applies search/role/status filters, sorting, and pagination in memory.
 * The staff directory is small (employee-only platform), so a single RPC
 * fetch filtered in JS beats maintaining a parameterized SQL variant.
 */
export function applyUserQuery(users: AdminUser[], params: UserQueryParams): UserPage {
	const term = params.search.toLowerCase();

	const filtered = users.filter((user) => {
		if (params.role !== 'all' && user.role !== params.role) return false;
		if (params.status !== 'all' && getUserStatus(user) !== params.status) return false;
		if (term) {
			const haystack =
				`${getUserDisplayName(user)} ${user.middle_name ?? ''} ${user.email ?? ''}`.toLowerCase();
			if (!haystack.includes(term)) return false;
		}
		return true;
	});

	const sorted = [...filtered].sort((a, b) => compareUsers(a, b, params.sort));

	const totalCount = sorted.length;
	const pageCount = Math.max(1, Math.ceil(totalCount / PAGE_SIZE));
	const page = Math.min(params.page, pageCount);
	const from = (page - 1) * PAGE_SIZE;

	return { users: sorted.slice(from, from + PAGE_SIZE), totalCount, pageCount };
}

/** Fetches the full staff directory via the guarded `api.list_users` RPC. */
export async function fetchUsers(supabase: SupabaseClient): Promise<AdminUser[]> {
	const { data, error } = await supabase.schema('api').rpc('list_users');

	if (error) {
		console.error('Failed to fetch users:', error);
		throw new Error('users.fetch_failed', { cause: error });
	}

	return parseUserRows(data ?? []);
}

/** Fetches roles with their preset permissions for the invite form's role cards. */
export async function fetchRolesWithPermissions(
	supabase: SupabaseClient
): Promise<RoleWithPermissions[]> {
	const { data, error } = await supabase.schema('api').rpc('list_roles_with_permissions');

	if (error) {
		console.error('Failed to fetch roles with permissions:', error);
		throw new Error('roles.fetch_failed', { cause: error });
	}

	const roles: RoleWithPermissions[] = [];
	for (const row of data ?? []) {
		const parsed = RoleWithPermissionsSchema.safeParse(row);
		if (parsed.success) {
			roles.push(parsed.data);
		} else {
			console.warn(
				'Skipping malformed list_roles_with_permissions row:',
				JSON.stringify(parsed.error.issues[0] ?? {})
			);
		}
	}
	return roles;
}
