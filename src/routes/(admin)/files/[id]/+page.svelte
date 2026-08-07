<script lang="ts">
	import type { PageProps } from './$types';
	import { untrack } from 'svelte';
	import { navigating, page } from '$app/state';
	import { invalidate } from '$app/navigation';
	import { toast } from 'svelte-sonner';
	import * as Card from '$lib/shadcn/components/ui/card';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { hasPermission } from '$lib/constants/permissions';
	import { getClientDisplayName } from '$lib/features/clients/types';
	import { createBrowserSupabaseClient } from '$lib/services/supabase/client';
	import { decryptFile, saveBlob } from '$lib/features/files/crypto/decrypt';
	import { initWasm, isVaultUnlocked } from '$lib/features/files/crypto/vault';
	import {
		activeCategoriesOf,
		countFilesByCategory,
		filterAndSortVaultFiles,
		type VaultFilter
	} from '$lib/features/files/vault';
	import type { ApplicationFile } from '$lib/features/files/types';
	import ClientVaultHeader from '$lib/features/files/components/ClientVaultHeader.svelte';
	import VaultDocumentsToolbar from '$lib/features/files/components/VaultDocumentsToolbar.svelte';
	import ApplicationVaultSection, {
		type VaultRowHandlers
	} from '$lib/features/files/components/ApplicationVaultSection.svelte';
	import BatchActionsDock from '$lib/features/files/components/BatchActionsDock.svelte';
	import BatchArchiveDialog from '$lib/features/files/components/BatchArchiveDialog.svelte';
	import VaultUploadTray from '$lib/features/files/components/VaultUploadTray.svelte';
	import VersionLineageSheet from '$lib/features/files/components/VersionLineageSheet.svelte';
	import MasterPasswordDialog from '$lib/features/files/components/MasterPasswordDialog.svelte';
	import GenerateKeyDialog from '$lib/features/files/components/GenerateKeyDialog.svelte';
	import FileViewer from '$lib/features/files/components/FileViewer.svelte';
	import AddRevisionDialog from '$lib/features/files/components/AddRevisionDialog.svelte';
	import ShareFileDialog from '$lib/features/files/components/ShareFileDialog.svelte';
	import ShareAllFilesDialog from '$lib/features/files/components/ShareAllFilesDialog.svelte';
	import VerifyIntegrityDialog from '$lib/features/files/components/VerifyIntegrityDialog.svelte';
	import ViewAccessDialog from '$lib/features/files/components/ViewAccessDialog.svelte';
	import RenameFileDialog from '$lib/features/files/components/RenameFileDialog.svelte';
	import ArchiveFileDialog from '$lib/features/files/components/ArchiveFileDialog.svelte';
	import LoadingOverlay from '$lib/shared/components/LoadingOverlay.svelte';
	import { ClientVaultState } from './page.svelte';
	import {
		IconArchive,
		IconArrowLeft,
		IconFolderOff,
		IconSearchOff,
		IconUser
	} from '@tabler/icons-svelte';

	let { data }: PageProps = $props();

	const vault = new ClientVaultState(
		untrack(() => data.files),
		untrack(() => data.myFileDeks),
		untrack(() => page.url.searchParams.get('search') ?? ''),
		untrack(() => page.url.searchParams.get('category')?.split(',') ?? [])
	);

	// Server data stays the source of truth across invalidations.
	$effect(() => {
		const files = data.files;
		const deks = data.myFileDeks;
		untrack(() => vault.syncFrom(files, deks));
	});

	// Pre-initialize WASM so the vault status is known before the first action.
	$effect(() => {
		initWasm()
			.then(() => {
				vault.vaultUnlocked = isVaultUnlocked();
			})
			.catch(() => {});
	});

	const permissions = $derived(page.data.permissions ?? []);
	const canUpload = $derived(hasPermission(permissions, 'files.upload'));
	const canDownload = $derived(hasPermission(permissions, 'files.download'));
	const canRevision = $derived(hasPermission(permissions, 'files.revision'));
	const canArchive = $derived(hasPermission(permissions, 'files.archive'));
	const canShare = $derived(hasPermission(permissions, 'files.share'));
	const isAdmin = $derived(page.data.profile?.role === 'System Admin');
	const currentUserId = $derived(page.data.user?.id ?? '');

	const clientName = $derived(getClientDisplayName(data.client));
	const storageBytes = $derived(vault.files.reduce((sum, file) => sum + file.size, 0));
	const categoryCounts = $derived(countFilesByCategory(vault.files));
	const presentCategories = $derived(activeCategoriesOf(vault.files));

	const filter = $derived<VaultFilter>({
		query: vault.searchDraft,
		categories: vault.activeCategories,
		sort: vault.sort
	});

	/** Per-application file groups, filtered + sorted per the toolbar. */
	const groups = $derived.by(() =>
		data.applications.map((app) => {
			const appFiles = vault.files.filter((file) => file.application_id === app.application_id);
			return {
				app,
				totalCount: appFiles.length,
				totalBytes: appFiles.reduce((sum, file) => sum + file.size, 0),
				visible: filterAndSortVaultFiles(appFiles, app, filter)
			};
		})
	);

	// While filtering, sections with no matching files drop out entirely —
	// the user is hunting a file, not browsing the tree.
	const visibleGroups = $derived(
		vault.filtering ? groups.filter((group) => group.visible.length > 0) : groups
	);

	const allCollapsed = $derived(
		data.applications.length > 0 &&
			data.applications.every((app) => vault.collapsed.has(app.application_id))
	);
	const accessibleSelectedCount = $derived(
		vault.selectedFiles().filter((file) => vault.dekFor(file.file_id)).length
	);
	const isNavigatingAway = $derived(
		navigating.to !== null && navigating.to.route.id !== page.route.id
	);

	let downloadingId = $state<string | null>(null);
	const supabase = createBrowserSupabaseClient();

	/** Decrypts and saves one file, surfacing integrity mismatches. */
	async function downloadOne(file: ApplicationFile): Promise<void> {
		const dek = vault.dekFor(file.file_id);
		if (!dek || downloadingId) return;
		downloadingId = file.file_id;
		const result = await decryptFile({ supabase, file, myDek: dek });
		downloadingId = null;
		if (!result.success) {
			toast.error(result.error);
			return;
		}
		saveBlob(result.data.blob, file.file_name);
		if (result.data.hashMatches) {
			toast.success(`"${file.file_name}" downloaded.`);
		} else {
			toast.warning(`"${file.file_name}" downloaded with an integrity warning.`, {
				description: 'The content hash differs from the recorded original hash.'
			});
		}
	}

	const handlers: VaultRowHandlers = {
		preview: (file) => vault.withVault(() => vault.openViewer(file)),
		download: (file) => vault.withVault(() => downloadOne(file)),
		addRevision: (file, dropped) => vault.withVault(() => vault.openRevision(file, dropped)),
		share: (file) => vault.withVault(() => vault.openShare(file)),
		viewAccess: (file) => vault.openAccess(file),
		verify: (file) => vault.openVerify(file),
		rename: (file) => vault.openRename(file),
		archive: (file) => vault.openArchive(file),
		viewLineage: (file) => vault.openLineage(file),
		toggleSelect: (file) => vault.toggleSelected(file.file_id)
	};

	async function refresh(): Promise<void> {
		vault.refreshing = true;
		await invalidate('db:client-vault');
		vault.refreshing = false;
	}
</script>

<svelte:head><title>{clientName} — Client Vault | DMVault</title></svelte:head>

<div class="mx-auto w-full max-w-7xl space-y-6 pb-24">
	<!-- Top navigation bar (the hero card carries the h1) -->
	<div class="flex items-center justify-between">
		<Button variant="outline" size="sm" href="/files" class="gap-2 text-xs">
			<IconArrowLeft class="size-4" />
			Back to Directory
		</Button>
		<div class="flex items-center gap-2">
			<Button
				variant="outline"
				size="sm"
				href="/client/{data.client.client_id}"
				class="gap-2 text-xs"
			>
				<IconUser class="size-4" /> View Client Profile
			</Button>
			{#if canArchive}
				<Button variant="outline" size="sm" href="/archive?type=files" class="gap-2 text-xs">
					<IconArchive class="size-4" /> View Archived
				</Button>
			{/if}
		</div>
	</div>

	<ClientVaultHeader
		client={data.client}
		applicationsCount={data.applications.length}
		filesCount={vault.files.length}
		{storageBytes}
	/>

	<!-- Document toolbar (sticky — it stays reachable over long vaults) -->
	<Card.Root class="sticky top-4 z-20 gap-0 overflow-hidden py-0 shadow-md">
		<VaultDocumentsToolbar
			searchQuery={vault.searchDraft}
			categories={presentCategories}
			counts={categoryCounts}
			activeCategories={vault.activeCategories}
			sort={vault.sort}
			isBusy={vault.refreshing}
			{allCollapsed}
			onSearchChange={(q) => vault.queueSearch(q)}
			onToggleCategory={(c) => vault.toggleCategory(c)}
			onSortChange={(s) => (vault.sort = s)}
			onToggleAllSections={(collapse) =>
				vault.setAllCollapsed(
					data.applications.map((app) => app.application_id),
					collapse
				)}
			onClearAll={() => vault.clearFilters()}
			onRefresh={refresh}
		/>
	</Card.Root>

	<!-- Application sections -->
	{#if data.applications.length === 0}
		<div
			class="flex flex-col items-center justify-center rounded-2xl border border-dashed border-border/80 bg-card/50 p-12 text-center"
		>
			<IconFolderOff class="mb-4 size-10 text-muted-foreground" />
			<h3 class="text-lg font-bold text-foreground">No applications on record</h3>
			<p class="mt-1 max-w-sm text-sm text-muted-foreground">
				Files live inside applications. Create an application for this client first, then drop their
				documents here.
			</p>
		</div>
	{:else if visibleGroups.length === 0}
		<div
			class="flex flex-col items-center justify-center rounded-2xl border border-dashed border-border/80 bg-card/50 p-12 text-center"
		>
			<IconSearchOff class="mb-4 size-10 text-muted-foreground" />
			<h3 class="text-lg font-bold text-foreground">No files match</h3>
			<p class="mt-1 max-w-sm text-sm text-muted-foreground">
				Nothing in this vault matches the current search or category filters.
			</p>
			<Button variant="outline" size="sm" class="mt-4" onclick={() => vault.clearFilters()}>
				Clear filters
			</Button>
		</div>
	{:else}
		<div class="space-y-4">
			{#each visibleGroups as group (group.app.application_id)}
				<ApplicationVaultSection
					app={group.app}
					files={group.visible}
					totalFileCount={group.totalCount}
					totalBytes={group.totalBytes}
					filtering={vault.filtering}
					collapsed={!vault.filtering && vault.collapsed.has(group.app.application_id)}
					{canUpload}
					{canDownload}
					{canRevision}
					{canShare}
					{canArchive}
					{isAdmin}
					{currentUserId}
					selectedIds={vault.selected}
					{downloadingId}
					dekFor={(fileId) => vault.dekFor(fileId)}
					{handlers}
					onToggleCollapse={() => vault.toggleCollapsed(group.app.application_id)}
					onSelectAll={(ids, on) => vault.setSelected(ids, on)}
					onFilesDropped={(files) => vault.startUploads(group.app, files)}
				/>
			{/each}
		</div>
	{/if}
</div>

<!-- Floating batch dock + upload tray -->
<BatchActionsDock
	count={vault.selected.size}
	accessibleCount={accessibleSelectedCount}
	{canShare}
	{canDownload}
	{canArchive}
	downloading={vault.downloading}
	onShare={() => vault.withVault(() => (vault.batchShareOpen = true))}
	onDownload={() => vault.withVault(() => vault.downloadSelected())}
	onArchive={() => (vault.batchArchiveOpen = true)}
	onClear={() => vault.clearSelection()}
/>
<VaultUploadTray
	tasks={vault.uploads}
	onDismiss={(id) => vault.dismissUpload(id)}
	onClearFinished={() => vault.sweepFinishedUploads()}
/>

<!-- Dialogs -->
<MasterPasswordDialog
	bind:open={vault.masterPasswordOpen}
	onUnlocked={() => vault.completeUnlock()}
	onCancel={() => vault.cancelUnlock()}
	onSetupKeys={() => (vault.generateKeyOpen = true)}
/>
<GenerateKeyDialog bind:open={vault.generateKeyOpen} onCompleted={() => vault.completeUnlock()} />
<FileViewer
	bind:open={vault.viewerOpen}
	file={vault.viewerFile}
	dek={vault.viewerFile ? vault.dekFor(vault.viewerFile.file_id) : undefined}
	onClose={() => (vault.viewerOpen = false)}
/>
<AddRevisionDialog
	bind:open={vault.revisionOpen}
	file={vault.revisionFile}
	dek={vault.revisionFile ? vault.dekFor(vault.revisionFile.file_id) : undefined}
	initialFile={vault.revisionDroppedFile}
	invalidateKey="db:client-vault"
	onClose={() => (vault.revisionOpen = false)}
/>
<ShareFileDialog
	bind:open={vault.shareOpen}
	file={vault.shareFile}
	dek={vault.shareFile ? vault.dekFor(vault.shareFile.file_id) : undefined}
	onClose={() => (vault.shareOpen = false)}
/>
<ShareAllFilesDialog
	bind:open={vault.batchShareOpen}
	files={vault.selectedFiles()}
	myDeks={vault.myDeks}
	title="Share Selected Files"
	scopeLabel="every selected file"
	onClose={() => (vault.batchShareOpen = false)}
/>
<VerifyIntegrityDialog
	bind:open={vault.verifyOpen}
	file={vault.verifyFile}
	onClose={() => (vault.verifyOpen = false)}
/>
<ViewAccessDialog
	bind:open={vault.accessOpen}
	file={vault.accessFile}
	onClose={() => (vault.accessOpen = false)}
/>
<RenameFileDialog
	bind:open={vault.renameOpen}
	file={vault.renameFile}
	invalidateKey="db:client-vault"
	onClose={() => (vault.renameOpen = false)}
/>
<ArchiveFileDialog
	bind:open={vault.archiveOpen}
	file={vault.archiveFile}
	invalidateKey="db:client-vault"
	onClose={() => (vault.archiveOpen = false)}
/>
<BatchArchiveDialog
	bind:open={vault.batchArchiveOpen}
	files={vault.selectedFiles()}
	invalidateKey="db:client-vault"
	onClose={() => (vault.batchArchiveOpen = false)}
	onArchived={() => vault.clearSelection()}
/>
<VersionLineageSheet
	bind:open={vault.lineageOpen}
	file={vault.lineageFile}
	onClose={() => (vault.lineageOpen = false)}
/>

<LoadingOverlay open={isNavigatingAway} label="Leaving vault…" />
