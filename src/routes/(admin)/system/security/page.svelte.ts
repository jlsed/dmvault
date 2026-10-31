import type { BlockedIpEntry } from '$lib/features/security/types';

/**
 * Page-local state for /system/security. Server data stays the source of
 * truth; this only tracks the selected block and the confirmation dialog.
 */
export class SecurityPageState {
	unblockTarget = $state<BlockedIpEntry | null>(null);
	submitting = $state(false);

	requestUnblock(entry: BlockedIpEntry): void {
		this.unblockTarget = entry;
	}

	closeUnblock(): void {
		this.unblockTarget = null;
	}
}
