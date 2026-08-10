/**
 * Share pipeline: re-wraps a file's DEK for another user's public key
 * (X25519 ECDH, fresh ephemeral pair) entirely inside WASM, then inserts the
 * new `file_dek` grant. The file ciphertext is never touched - sharing is a
 * metadata-only operation.
 */
import type { SupabaseClient } from '@supabase/supabase-js';
import * as wasm from '$lib/pkg/rust';
import {
	FILE_AUDIT_EVENTS,
	KeyDirectoryEntrySchema,
	type CryptoResult,
	type FileDek,
	type FileMetadata,
	type KeyDirectoryEntry
} from '../types';
import { hexToBytes, initWasm } from './vault';
import { logAudit } from '$lib/services/audit-client';
import { notifyUser } from '$lib/services/notification-client';
import { formatName } from '$lib/utils/formatter';

/** Fetches the public-key directory (users who have an encryption keypair -
 * the only valid encrypt/share recipients). */
export async function fetchKeyDirectory(supabase: SupabaseClient): Promise<KeyDirectoryEntry[]> {
	const { data, error } = await supabase.schema('api').rpc('list_key_directory');
	if (error) {
		console.error('Failed to fetch key directory:', error);
		return [];
	}
	return (data ?? [])
		.map((row: unknown) => KeyDirectoryEntrySchema.safeParse(row))
		.filter((r: { success: boolean }) => r.success)
		.map((r: { data: KeyDirectoryEntry }) => r.data);
}

interface VaultReShareResult {
	success: boolean;
	encrypted_dek_hex: string;
	dek_nonce_hex: string;
	ephemeral_public_key_hex: string;
	error_message: string;
}

/** Who is sharing - stamped onto the recipient's notification (actor_id) and
 * embedded in the notification message. */
export interface ShareActor {
	id: string;
	name: string;
}

/**
 * Resolves the caller's id + display name via the own-row profile RPC (falls
 * back to the auth email when the profile row is missing). Bulk shares call
 * this once and reuse the result for every file.
 */
export async function resolveShareActor(supabase: SupabaseClient): Promise<ShareActor> {
	const { data } = await supabase.schema('api').rpc('get_my_profile');
	const profile = Array.isArray(data) ? data[0] : data;
	if (profile?.user_id) {
		const name = formatName(
			profile.first_name ?? '',
			profile.middle_name ?? null,
			profile.last_name ?? ''
		);
		return { id: profile.user_id, name: name || 'A teammate' };
	}
	const { data: authData } = await supabase.auth.getUser();
	return { id: authData.user?.id ?? '', name: authData.user?.email ?? 'A teammate' };
}

/** Shares one file with one user. Requires an unlocked vault. On success the
 * recipient gets a notification (realtime-broadcast by the insert trigger)
 * and the SHARE_FILE audit entry records the recipient as structured data. */
export async function shareFileWithUser(params: {
	supabase: SupabaseClient;
	file: FileMetadata;
	myDek: FileDek;
	target: KeyDirectoryEntry;
	/** Resolved by the caller when sharing many files; self-resolved otherwise. */
	actor?: ShareActor;
}): Promise<CryptoResult> {
	const { supabase, file, myDek, target } = params;
	try {
		await initWasm();
		const out = wasm.re_encrypt_dek_in_vault({
			encrypted_dek: hexToBytes(myDek.encrypted_dek),
			dek_nonce: hexToBytes(myDek.dek_nonce),
			ephemeral_public_key: hexToBytes(myDek.ephemeral_public_key),
			target_public_key: hexToBytes(target.public_key)
		}) as VaultReShareResult;
		if (!out.success) return { success: false, error: out.error_message };

		const { error } = await supabase.schema('api').from('file_dek').insert({
			file_id: file.file_id,
			user_id: target.user_id,
			encrypted_dek: out.encrypted_dek_hex,
			dek_nonce: out.dek_nonce_hex,
			ephemeral_public_key: out.ephemeral_public_key_hex
		});
		if (error) {
			if (error.code === '23505') return { success: false, error: 'This user already has access.' };
			return { success: false, error: error.message };
		}

		const recipientName =
			[target.first_name, target.middle_name, target.last_name].filter(Boolean).join(' ') ||
			'another user';
		const shareActor = params.actor ?? (await resolveShareActor(supabase));

		await notifyUser(supabase, target.user_id, {
			actorId: shareActor.id,
			title: 'File Shared With You',
			message: `${shareActor.name} shared a file with you: ${file.file_name}`,
			// /files/[id] is the CLIENT vault (client_id), so the application detail
			// page is the correct deep link for an application-scoped file.
			link: `/application/${file.application_id}`
		});

		await logAudit({
			eventType: FILE_AUDIT_EVENTS.share,
			details: `shared file "${file.file_name}" with ${recipientName}`,
			severityLevel: 'notice',
			changes: {
				file: { old: null, new: file.file_name },
				shared_with: { old: null, new: recipientName }
			}
		});
		return { success: true };
	} catch (e) {
		return { success: false, error: e instanceof Error ? e.message : 'Sharing failed.' };
	}
}

export interface ShareAllSummary {
	shared: number;
	/** Files the target already had access to (unique-grant conflicts). */
	alreadyHadAccess: number;
	/** Files the caller cannot re-wrap (no own DEK). */
	skipped: number;
	failed: { fileName: string; error: string }[];
}

/** Shares every file of an application with one user. Files without an own
 * DEK are skipped - only grant-holders can extend access. */
export async function shareAllFilesWithUser(params: {
	supabase: SupabaseClient;
	files: FileMetadata[];
	myDeks: Map<string, FileDek>;
	target: KeyDirectoryEntry;
}): Promise<CryptoResult<ShareAllSummary>> {
	const { supabase, files, myDeks, target } = params;
	const summary: ShareAllSummary = { shared: 0, alreadyHadAccess: 0, skipped: 0, failed: [] };
	try {
		// One profile lookup for the whole batch; each file still gets its own
		// notification + audit entry inside shareFileWithUser.
		const actor = await resolveShareActor(supabase);
		for (const file of files) {
			const myDek = myDeks.get(file.file_id);
			if (!myDek) {
				summary.skipped++;
				continue;
			}
			const result = await shareFileWithUser({ supabase, file, myDek, target, actor });
			if (result.success) {
				summary.shared++;
			} else if (result.error === 'This user already has access.') {
				summary.alreadyHadAccess++;
			} else {
				summary.failed.push({ fileName: file.file_name, error: result.error });
			}
		}
		return { success: true, data: summary };
	} catch (e) {
		return { success: false, error: e instanceof Error ? e.message : 'Bulk sharing failed.' };
	}
}

/** Access-list entry for the View Access dialog (DEK holder + grant time). */
export interface AccessEntry {
	user_id: string;
	created_at: string;
}

/** Fetches the access list for a file (RLS: uploader / System Admin only). */
export async function fetchAccessList(
	supabase: SupabaseClient,
	fileId: string
): Promise<AccessEntry[]> {
	const { data, error } = await supabase
		.schema('api')
		.from('file_dek')
		.select('user_id, created_at')
		.eq('file_id', fileId)
		.order('created_at', { ascending: true });
	if (error) {
		console.error('Failed to fetch access list:', error);
		return [];
	}
	return data ?? [];
}
