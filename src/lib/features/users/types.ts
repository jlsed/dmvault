import { z } from 'zod';

/**
 * Row shape returned by the `api.list_users` RPC: the full profile plus the
 * auth email and the onboarding flag (key bootstrap completed).
 */
export const AdminUserSchema = z.object({
	user_id: z.uuid(),
	role: z.string(),
	first_name: z.string().nullable(),
	middle_name: z.string().nullable(),
	last_name: z.string().nullable(),
	is_active: z.boolean(),
	contact_number: z.string().nullable(),
	address: z.string().nullable(),
	created_at: z.string(),
	email: z.string().nullable(),
	has_secret: z.boolean()
});

export type AdminUser = z.infer<typeof AdminUserSchema>;

/** Single permission entry inside a role's preset list. */
export const RolePermissionSchema = z.object({
	key: z.string(),
	label: z.string(),
	category: z.string()
});

export type RolePermission = z.infer<typeof RolePermissionSchema>;

/** Row shape returned by the `api.list_roles_with_permissions` RPC. */
export const RoleWithPermissionsSchema = z.object({
	name: z.string(),
	description: z.string().nullable(),
	is_system: z.boolean(),
	permissions: z.array(RolePermissionSchema)
});

export type RoleWithPermissions = z.infer<typeof RoleWithPermissionsSchema>;

/** Invite form payload (superforms + server action share this schema). */
export const AddUserFormSchema = z.object({
	first_name: z.string().min(1, { message: 'First name is required' }),
	middle_name: z.string().optional().default(''),
	last_name: z.string().min(1, { message: 'Last name is required' }),
	email: z.email({ message: 'Please enter a valid email address' }),
	contact_number: z.string().optional().default(''),
	address: z.string().optional().default(''),
	role: z.string().min(1, { message: 'Please select a role' })
});

export type AddUserFormData = z.infer<typeof AddUserFormSchema>;

// ─── Display helpers ──────────────────────────────────────────────────────────

export const USER_STATUS = ['active', 'invited', 'archived'] as const;
export type UserStatus = (typeof USER_STATUS)[number];

/**
 * Derives the account badge: archived wins, then a completed key bootstrap
 * means active, otherwise the invite is still pending.
 */
export function getUserStatus(user: Pick<AdminUser, 'is_active' | 'has_secret'>): UserStatus {
	if (!user.is_active) return 'archived';
	return user.has_secret ? 'active' : 'invited';
}

/** Display name for table rows and the sheet header ("First Last", N/A-safe). */
export function getUserDisplayName(user: Pick<AdminUser, 'first_name' | 'last_name'>): string {
	const parts = [user.first_name, user.last_name].filter(Boolean);
	return parts.length > 0 ? parts.join(' ') : 'N/A';
}

// ─── Sort / filter metadata ───────────────────────────────────────────────────

export const USER_SORTABLE_COLUMNS = ['name', 'email', 'role', 'created_at', 'status'] as const;
export type UserSortColumn = (typeof USER_SORTABLE_COLUMNS)[number];

export const USER_SORTABLE_COLUMN_LABELS: Record<UserSortColumn, string> = {
	name: 'Name',
	email: 'Email',
	role: 'Role',
	created_at: 'Date Created',
	status: 'Status'
};

export interface UserSort {
	column: UserSortColumn;
	dir: 'asc' | 'desc';
}

export const DEFAULT_USER_SORT: UserSort = { column: 'created_at', dir: 'desc' };

/** Serializes the single-column sort to `column:dir` (null when default). */
export function serializeUserSort(sort: UserSort): string | null {
	if (sort.column === DEFAULT_USER_SORT.column && sort.dir === DEFAULT_USER_SORT.dir) return null;
	return `${sort.column}:${sort.dir}`;
}
