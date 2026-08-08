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

/** Shares one file with one user. Requires an unlocked vault. */
export async function shareFileWithUser(params: {
	supabase: SupabaseClient;
	file: FileMetadata;
	myDek: FileDek;
	target: KeyDirectoryEntry;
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

		await logAudit({
			eventType: FILE_AUDIT_EVENTS.share,
			details:
				`shared file "${file.file_name}" with ${target.first_name ?? ''} ${target.last_name ?? ''}`.trim(),
			severityLevel: 'notice'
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
		for (const file of files) {
			const myDek = myDeks.get(file.file_id);
			if (!myDek) {
				summary.skipped++;
				continue;
			}
			const result = await shareFileWithUser({ supabase, file, myDek, target });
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
