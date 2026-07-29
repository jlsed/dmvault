/**
 * Vault session module: owns WASM initialization and the unlock/lock boundary.
 *
 * The decrypted X25519 private key lives only inside WebAssembly linear
 * memory (rust/src/vault.rs). JavaScript never sees raw key material — this
 * module shuttles encrypted blobs in and status objects out.
 */
import { browser } from '$app/environment';
import type { SupabaseClient } from '@supabase/supabase-js';
import init, * as wasm from '$lib/pkg/rust';
import { createBrowserSupabaseClient } from '$lib/services/supabase/client';
import { UserSecretSchema, type UserSecret } from '../types';

let initPromise: Promise<void> | null = null;
let isWasmInitialized = false;

/** Initializes the WASM module exactly once (browser only). */
export function initWasm(): Promise<void> {
	if (!browser) return Promise.reject(new Error('WASM is only available in the browser.'));
	initPromise ??= init().then(() => {
		isWasmInitialized = true;
	});
	return initPromise;
}

export function isVaultUnlocked(): boolean {
	if (!browser || !isWasmInitialized) return false;
	try {
		return wasm.is_vault_unlocked();
	} catch {
		return false;
	}
}

/** Zeroizes and drops the vault-held key. Safe to call when never unlocked. */
export function lockVault(): void {
	if (browser && isWasmInitialized) {
		try {
			wasm.lock_vault();
		} catch {
			// WASM module not instantiated or disposed
		}
	}
}

export function hexToBytes(hex: string): Uint8Array {
	if (hex.length % 2 !== 0) throw new Error('Invalid hex string.');
	const bytes = new Uint8Array(hex.length / 2);
	for (let i = 0; i < bytes.length; i++) {
		bytes[i] = Number.parseInt(hex.slice(i * 2, i * 2 + 2), 16);
	}
	return bytes;
}

/** Fetches the caller's own user_secret row (own-row RLS). */
export async function fetchMySecret(supabase: SupabaseClient): Promise<UserSecret | null> {
	const { data, error } = await supabase
		.schema('api')
		.from('user_secret')
		.select('*')
		.maybeSingle();
	if (error || !data) return null;
	const parsed = UserSecretSchema.safeParse(data);
	return parsed.success ? parsed.data : null;
}

/**
 * Unlocks the vault with the user's password. The password is used only to
 * derive the KEK inside WASM; it is never stored or transmitted.
 */
export async function unlockVaultWithPassword(
	password: string
): Promise<{ success: boolean; error?: string }> {
	await initWasm();
	const supabase = createBrowserSupabaseClient();
	const secret = await fetchMySecret(supabase);
	if (!secret) {
		return {
			success: false,
			error: 'No encryption keys found for your account. Ask an administrator to set them up.'
		};
	}
	const result = wasm.unlock_vault(
		password,
		secret.pk_salt,
		hexToBytes(secret.encrypted_private_key),
		hexToBytes(secret.pk_nonce)
	) as { success: boolean; error_message: string };
	return result.success ? { success: true } : { success: false, error: result.error_message };
}

// ─── File audit logging (browser-side) ──────────────────────────────────────

let cachedActorName: string | null = null;

async function resolveActorName(supabase: SupabaseClient): Promise<string> {
	if (cachedActorName) return cachedActorName;
	const { data } = await supabase.schema('api').rpc('get_my_profile');
	const profile = Array.isArray(data) ? data[0] : data;
	if (profile) {
		const first = profile.first_name ? `${profile.first_name[0]}. ` : '';
		const middle = profile.middle_name ? `${profile.middle_name[0]}. ` : '';
		cachedActorName = `${first}${middle}${profile.last_name ?? ''}`.trim() || 'Unknown';
	} else {
		cachedActorName = 'Unknown';
	}
	return cachedActorName;
}

/**
 * Appends a file audit entry via the browser client. RLS pins actor_id to the
 * caller, so entries can only be written as oneself.
 */
export async function logFileAudit(
	supabase: SupabaseClient,
	params: {
		eventType: string;
		details: string;
		severityLevel?: 'warning' | 'danger' | 'neutral' | 'notice';
	}
): Promise<void> {
	const actorName = await resolveActorName(supabase);
	const {
		data: { user }
	} = await supabase.auth.getUser();
	if (!user) return;
	const { error } = await supabase
		.schema('api')
		.from('audit_logs')
		.insert({
			actor_id: user.id,
			details: `${actorName} ${params.details}`,
			severity_level: params.severityLevel ?? 'neutral',
			event_type: params.eventType
		});
	if (error) console.error('Failed to insert file audit log:', error);
}
