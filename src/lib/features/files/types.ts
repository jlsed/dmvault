import { z } from 'zod';

/**
 * Mirrors `private.file_metadata` via `api.file_metadata` (unarchived rows).
 * Everything here is ciphertext-adjacent metadata — no plaintext, no keys.
 */
export const FileMetadataSchema = z.object({
	file_id: z.uuid(),
	application_id: z.uuid(),
	uploader_id: z.uuid(),
	file_name: z.string(),
	mime_type: z.string(),
	size: z.number(),
	storage_path: z.string(),
	original_hash: z.string(),
	file_nonce: z.string(),
	current_version: z.number().int(),
	is_archived: z.boolean(),
	archived_at: z.string().nullable(),
	created_at: z.string(),
	updated_at: z.string()
});

export type FileMetadata = z.infer<typeof FileMetadataSchema>;

/** A file row enriched with the uploader's display name for the table. */
export interface ApplicationFile extends FileMetadata {
	uploader_name: string;
}

/** Mirrors `private.file_dek` — a wrapped DEK grant (never the raw DEK). */
export const FileDekSchema = z.object({
	dek_id: z.uuid(),
	file_id: z.uuid(),
	user_id: z.uuid(),
	encrypted_dek: z.string(),
	dek_nonce: z.string(),
	ephemeral_public_key: z.string(),
	created_at: z.string()
});

export type FileDek = z.infer<typeof FileDekSchema>;

/** Mirrors `private.file_ledger` — one block per version, hash-chained. */
export const FileLedgerSchema = z.object({
	block_id: z.uuid(),
	file_id: z.uuid(),
	sequence: z.number().int(),
	previous_block: z.string(),
	hash: z.string(),
	uploader_id: z.uuid(),
	timestamp_ms: z.number(),
	file_hash: z.string(),
	created_at: z.string()
});

export type FileLedger = z.infer<typeof FileLedgerSchema>;

/** Row of `api.list_key_directory()` — a valid share/encrypt recipient. */
export const KeyDirectoryEntrySchema = z.object({
	user_id: z.uuid(),
	public_key: z.string(),
	first_name: z.string().nullable(),
	middle_name: z.string().nullable(),
	last_name: z.string().nullable(),
	role: z.string()
});

export type KeyDirectoryEntry = z.infer<typeof KeyDirectoryEntrySchema>;

/** The caller's own `api.user_secret` row (own-row RLS). */
export const UserSecretSchema = z.object({
	user_id: z.uuid(),
	encrypted_private_key: z.string(),
	public_key: z.string(),
	pk_salt: z.string(),
	pk_nonce: z.string(),
	recovery_encrypted_private_key: z.string(),
	recovery_salt: z.string(),
	recovery_nonce: z.string(),
	recovery_confirmed_at: z.string()
});

export type UserSecret = z.infer<typeof UserSecretSchema>;

/** One wrapped-DEK entry in the `api.register_file` payload. */
export interface DekEntryInput {
	user_id: string;
	encrypted_dek: string;
	dek_nonce: string;
	ephemeral_public_key: string;
}

/** Strict whitelist for the rename/metadata-update action. */
export const UpdateFileMetadataSchema = z.object({
	file_name: z
		.string()
		.trim()
		.min(1, 'File name is required.')
		.max(255, 'File name must be 255 characters or fewer.')
});

export type UpdateFileMetadataPayload = z.infer<typeof UpdateFileMetadataSchema>;

/** Audit event types for file operations (client- and server-side writes). */
export const FILE_AUDIT_EVENTS = {
	upload: 'UPLOAD_FILE',
	decrypt: 'DECRYPT_FILE',
	share: 'SHARE_FILE',
	archive: 'ARCHIVE_FILE'
} as const;

/** Result shape used by every crypto orchestration helper. */
export type CryptoResult<T = undefined> =
	| (T extends undefined ? { success: true } : { success: true; data: T })
	| { success: false; error: string };

/** Supabase Storage bucket holding encrypted application file blobs. */
export const FILE_BUCKET = 'application-files';
