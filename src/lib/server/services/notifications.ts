import type { SupabaseClient } from '@supabase/supabase-js';

export interface NotificationInput {
	actorId: string;
	title: string;
	message: string;
	link?: string | null;
}

/**
 * Inserts one notification per recipient via the `api.notifications` view.
 * RLS requires `actor_id` to equal the caller's own user id (or an
 * applications.edit holder), so the actor is always the submitting user.
 * Best-effort: a failed insert never blocks the parent workflow.
 */
export async function insertNotificationBatch(
	supabase: SupabaseClient,
	recipientIds: string[],
	notification: NotificationInput
): Promise<void> {
	if (recipientIds.length === 0) return;

	const rows = recipientIds.map((userId) => ({
		user_id: userId,
		actor_id: notification.actorId,
		title: notification.title,
		message: notification.message,
		link: notification.link ?? null
	}));

	const { error } = await supabase.schema('api').from('notifications').insert(rows);
	if (error) console.error('Failed to insert notifications:', error);
}

/**
 * Resolves active users holding one of the given roles (excluding `excludeUserId`).
 * Used to fan out assignment notifications to a team + System Admins.
 */
export async function fetchUserIdsByRoles(
	supabase: SupabaseClient,
	roles: string[],
	excludeUserId?: string
): Promise<string[]> {
	if (roles.length === 0) return [];

	let query = supabase
		.schema('api')
		.from('user_profiles')
		.select('user_id')
		.in('role', roles)
		.eq('is_active', true);
	if (excludeUserId) query = query.neq('user_id', excludeUserId);

	const { data, error } = await query;
	if (error) {
		console.error('Failed to fetch users by roles:', error);
		return [];
	}
	return (data ?? []).map((row: { user_id: string }) => row.user_id);
}
