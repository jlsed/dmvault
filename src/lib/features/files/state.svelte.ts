import { SvelteMap } from 'svelte/reactivity';
import type { ApplicationFile, FileDek } from './types';
import { isVaultUnlocked } from './crypto/vault';

/**
 * Page-local UI state for the Application Files section. The server load owns
 * the file list and the caller's wrapped DEKs; this class owns dialog
 * visibility, the vault-unlock gate, and lazy client-side caches.
 *
 * Every dialog has its own `*Open` boolean (bind:open target) plus a selected
 * file field where relevant - closed dialogs keep no selection.
 */
export class FilesState {
	files = $state<ApplicationFile[]>([]);
	myDeks = new SvelteMap<string, FileDek>();
	vaultUnlocked = $state(false);

	addFileOpen = $state(false);
	masterPasswordOpen = $state(false);
	generateKeyOpen = $state(false);
	viewerOpen = $state(false);
	viewerFile = $state<ApplicationFile | null>(null);
	revisionOpen = $state(false);
	revisionFile = $state<ApplicationFile | null>(null);
	shareOpen = $state(false);
	shareFile = $state<ApplicationFile | null>(null);
	shareAllOpen = $state(false);
	verifyOpen = $state(false);
	verifyFile = $state<ApplicationFile | null>(null);
	accessOpen = $state(false);
	accessFile = $state<ApplicationFile | null>(null);
	renameOpen = $state(false);
	renameFile = $state<ApplicationFile | null>(null);
	archiveOpen = $state(false);
	archiveFile = $state<ApplicationFile | null>(null);

	/** Deferred vault-gated action (runs after a successful unlock). */
	private pendingAction: (() => void) | null = null;

	constructor(files: ApplicationFile[], deks: FileDek[]) {
		this.syncFrom(files, deks);
		this.vaultUnlocked = isVaultUnlocked();
	}

	/** Re-syncs after a server-data refresh (upload / revision / archive). */
	syncFrom(files: ApplicationFile[], deks: FileDek[]): void {
		this.files = files;
		this.myDeks.clear();
		for (const dek of deks) this.myDeks.set(dek.file_id, dek);
	}

	dekFor(fileId: string): FileDek | undefined {
		return this.myDeks.get(fileId);
	}

	openViewer(file: ApplicationFile): void {
		this.viewerFile = file;
		this.viewerOpen = true;
	}

	openRevision(file: ApplicationFile): void {
		this.revisionFile = file;
		this.revisionOpen = true;
	}

	openShare(file: ApplicationFile): void {
		this.shareFile = file;
		this.shareOpen = true;
	}

	openVerify(file: ApplicationFile): void {
		this.verifyFile = file;
		this.verifyOpen = true;
	}

	openAccess(file: ApplicationFile): void {
		this.accessFile = file;
		this.accessOpen = true;
	}

	openRename(file: ApplicationFile): void {
		this.renameFile = file;
		this.renameOpen = true;
	}

	openArchive(file: ApplicationFile): void {
		this.archiveFile = file;
		this.archiveOpen = true;
	}

	/**
	 * Vault gate: runs `action` immediately when the vault is unlocked,
	 * otherwise opens the master-password dialog and defers the action until
	 * the unlock succeeds. Cancelling the dialog drops the action.
	 */
	withVault(action: () => void): void {
		if (this.vaultUnlocked) {
			action();
			return;
		}
		this.pendingAction = action;
		this.masterPasswordOpen = true;
	}

	/** Called by MasterPasswordDialog after a successful unlock. */
	completeUnlock(): void {
		this.vaultUnlocked = true;
		this.masterPasswordOpen = false;
		const action = this.pendingAction;
		this.pendingAction = null;
		action?.();
	}

	cancelUnlock(): void {
		this.masterPasswordOpen = false;
		this.pendingAction = null;
	}
}
