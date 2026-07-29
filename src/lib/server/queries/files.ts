import type { SupabaseClient } from '@supabase/supabase-js';
import {
	FileDekSchema,
	FileMetadataSchema,
	KeyDirectoryEntrySchema,
	type ApplicationFile,
	type FileDek
} from '$lib/features/files/types';
import { formatName } from '$lib/utils/formatter';

/**
 * Fetches the (unarchived) files of one application with uploader display
 * names. RLS scopes rows to files the caller can access (uploader / team /
 * System Admin / DEK holder); names come from the key directory — uploaders
 * are key-holding staff by construction.
 */
export async function fetchApplicationFiles(
	supabase: SupabaseClient,
	applicationId: string
): Promise<ApplicationFile[]> {
	const { data, error } = await supabase
		.schema('api')
		.from('file_metadata')
		.select('*')
		.eq('application_id', applicationId)
		.order('created_at', { ascending: false });

	if (error) {
		console.error('Failed to fetch application files:', error);
		return [];
	}

	const files = (data ?? [])
		.map((row) => FileMetadataSchema.safeParse(row))
		.filter((r) => r.success)
		.map((r) => r.data);
	if (files.length === 0) return [];

	// Uploader names via the key directory (covers all key-holding staff)
	const { data: directory } = await supabase.schema('api').rpc('list_key_directory');
	const names = new Map<string, string>();
	for (const row of directory ?? []) {
		const parsed = KeyDirectoryEntrySchema.safeParse(row);
		if (!parsed.success) continue;
		const entry = parsed.data;
		names.set(
			entry.user_id,
			formatName(entry.first_name ?? '', entry.middle_name, entry.last_name ?? '') || 'Unknown'
		);
	}

	return files.map((file) => ({
		...file,
		uploader_name: names.get(file.uploader_id) ?? 'Unknown'
	}));
}

/**
 * Fetches the caller's own wrapped DEKs for the given files (RLS also
 * surfaces other users' grants on files the caller uploaded — those are
 * filtered out here by user id).
 */
export async function fetchMyFileDeks(
	supabase: SupabaseClient,
	fileIds: string[],
	userId: string
): Promise<FileDek[]> {
	if (fileIds.length === 0) return [];
	const { data, error } = await supabase
		.schema('api')
		.from('file_dek')
		.select('*')
		.in('file_id', fileIds)
		.eq('user_id', userId);

	if (error) {
		console.error('Failed to fetch file DEKs:', error);
		return [];
	}
	return (data ?? [])
		.map((row) => FileDekSchema.safeParse(row))
		.filter((r) => r.success)
		.map((r) => r.data);
}
