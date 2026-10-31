import { z } from 'zod';

/** One active row from `api.list_blocked_ips()`. */
export const BlockedIpEntrySchema = z.object({
	id: z.uuid(),
	ip_address: z.string(),
	reason: z.string(),
	blocked_by: z.uuid().nullable(),
	blocked_by_name: z.string().nullable(),
	source_log_id: z.uuid().nullable(),
	created_at: z.string(),
	expires_at: z.string().nullable()
});

export type BlockedIpEntry = z.infer<typeof BlockedIpEntrySchema>;

/** Form payload for the Security page unblock confirmation dialog. */
export const UnblockIpSchema = z
	.object({
		block_id: z.uuid()
	})
	.strict();

export type UnblockIpPayload = z.infer<typeof UnblockIpSchema>;
