<script lang="ts">
	import { untrack } from 'svelte';
	import { page } from '$app/state';
	import { toast } from 'svelte-sonner';
	import { Badge } from '$lib/shadcn/components/ui/badge';
	import { Button } from '$lib/shadcn/components/ui/button';
	import * as DropdownMenu from '$lib/shadcn/components/ui/dropdown-menu';
	import { Spinner } from '$lib/shadcn/components/ui/spinner';
	import * as Table from '$lib/shadcn/components/ui/table';
	import {
		IconArchive,
		IconDotsVertical,
		IconDownload,
		IconEye,
		IconFile,
		IconFileOff,
		IconFolder,
		IconHistory,
		IconPencil,
		IconShare,
		IconShieldCheck,
		IconUpload,
		IconUsers
	} from '@tabler/icons-svelte';
	import { hasPermission } from '$lib/constants/permissions';
	import { createBrowserSupabaseClient } from '$lib/services/supabase/client';
	import { formatBytes, formatDate } from '$lib/utils/formatter';
	import type { ApplicationFile, FileDek } from '../types';
	import { FilesState } from '../state.svelte';

	import { decryptFile, saveBlob } from '../crypto/decrypt';
	import { initWasm, isVaultUnlocked } from '../crypto/vault';
	import AddFileDialog from './AddFileDialog.svelte';
	import AddRevisionDialog from './AddRevisionDialog.svelte';
	import ArchiveFileDialog from './ArchiveFileDialog.svelte';
	import FileViewer from './FileViewer.svelte';
	import MasterPasswordDialog from './MasterPasswordDialog.svelte';
	import GenerateKeyDialog from './GenerateKeyDialog.svelte';
	import RenameFileDialog from './RenameFileDialog.svelte';
	import ShareAllFilesDialog from './ShareAllFilesDialog.svelte';
	import ShareFileDialog from './ShareFileDialog.svelte';
	import VerifyIntegrityDialog from './VerifyIntegrityDialog.svelte';
	import ViewAccessDialog from './ViewAccessDialog.svelte';

	interface Props {
		applicationId: string;
		files: ApplicationFile[];
		deks: FileDek[];
	}

	let { applicationId, files, deks }: Props = $props();

	const filesState = new FilesState(
		untrack(() => files),
		untrack(() => deks)
	);

	// Re-sync the section whenever the server load refreshes (upload, revision,
	// archive, rename) — server data remains the source of truth.
	$effect(() => {
		const currentFiles = files;
		const currentDeks = deks;
		untrack(() => filesState.syncFrom(currentFiles, currentDeks));
	});

	// Pre-initialize WASM in the browser so the vault status is updated seamlessly.
	$effect(() => {
		initWasm()
			.then(() => {
				filesState.vaultUnlocked = isVaultUnlocked();
			})
			.catch(() => {});
	});

	const supabase = createBrowserSupabaseClient();

	const permissions = $derived(page.data.permissions ?? []);
	const canUpload = $derived(hasPermission(permissions, 'files.upload'));
	const canDownload = $derived(hasPermission(permissions, 'files.download'));
	const canRevision = $derived(hasPermission(permissions, 'files.revision'));
	const canArchive = $derived(hasPermission(permissions, 'files.archive'));
	const canShare = $derived(hasPermission(permissions, 'files.share'));
	const currentUserId = $derived(page.data.user?.id ?? '');
	const isAdmin = $derived(page.data.profile?.role === 'System Admin');

	let downloadingId = $state<string | null>(null);

	function dekOf(file: ApplicationFile): FileDek | undefined {
		return filesState.dekFor(file.file_id);
	}

	/** Decrypts and saves a file to disk, surfacing integrity mismatches. */
	async function download(file: ApplicationFile): Promise<void> {
		const dek = dekOf(file);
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
</script>

<div class="rounded-lg border bg-background">
	<!-- Section header -->
	<div class="flex flex-wrap items-center gap-3 border-b p-4">
		<div class="flex items-center gap-2">
			<IconFolder class="size-5 text-muted-foreground" />
			<h2 class="text-base font-semibold">Application Files</h2>
			<Badge variant="secondary">{filesState.files.length}</Badge>
		</div>
		<div class="ml-auto flex items-center gap-2">
			{#if canShare && filesState.files.length > 0}
				<Button
					variant="outline"
					size="sm"
					onclick={() => filesState.withVault(() => (filesState.shareAllOpen = true))}
				>
					<IconShare data-icon="inline-start" /> Share All
				</Button>
			{/if}
			{#if canUpload}
				<Button size="sm" onclick={() => (filesState.addFileOpen = true)}>
					<IconUpload data-icon="inline-start" /> Upload Files
				</Button>
			{/if}
		</div>
	</div>

	{#if filesState.files.length === 0}
		<div class="flex flex-col items-center justify-center gap-3 p-12 text-center">
			<IconFileOff class="size-10 text-muted-foreground/50" />
			<div class="space-y-1">
				<p class="text-sm font-medium">No files yet</p>
				<p class="text-sm text-muted-foreground">
					Files are encrypted in your browser before they leave this device.
				</p>
			</div>
			{#if canUpload}
				<Button variant="outline" size="sm" onclick={() => (filesState.addFileOpen = true)}>
					<IconUpload data-icon="inline-start" /> Upload the first file
				</Button>
			{/if}
		</div>
	{:else}
		<Table.Root>
			<Table.Header>
				<Table.Row>
					<Table.Head>Name</Table.Head>
					<Table.Head class="w-24">Size</Table.Head>
					<Table.Head class="w-20">Version</Table.Head>
					<Table.Head>Uploaded By</Table.Head>
					<Table.Head class="w-32">Uploaded</Table.Head>
					<Table.Head class="w-12"><span class="sr-only">Actions</span></Table.Head>
				</Table.Row>
			</Table.Header>
			<Table.Body>
				{#each filesState.files as file (file.file_id)}
					{@const dek = dekOf(file)}
					<Table.Row>
						<Table.Cell>
							<div class="flex items-center gap-2">
								<IconFile class="size-4 shrink-0 text-muted-foreground" />
								<span class="max-w-64 truncate font-medium" title={file.file_name}>
									{file.file_name}
								</span>
							</div>
						</Table.Cell>
						<Table.Cell class="text-muted-foreground">{formatBytes(file.size)}</Table.Cell>
						<Table.Cell>
							<Badge variant="outline" class="font-mono">v{file.current_version}</Badge>
						</Table.Cell>
						<Table.Cell class="text-muted-foreground">{file.uploader_name}</Table.Cell>
						<Table.Cell class="text-muted-foreground">{formatDate(file.created_at)}</Table.Cell>
						<Table.Cell>
							<DropdownMenu.Root>
								<DropdownMenu.Trigger>
									{#snippet child({ props })}
										<Button {...props} variant="ghost" size="icon" aria-label="File actions">
											{#if downloadingId === file.file_id}
												<Spinner class="size-4" />
											{:else}
												<IconDotsVertical />
											{/if}
										</Button>
									{/snippet}
								</DropdownMenu.Trigger>
								<DropdownMenu.Content align="end" class="w-56">
									<DropdownMenu.Group>
										<DropdownMenu.Item
											disabled={!canDownload || !dek}
											onclick={() => filesState.withVault(() => filesState.openViewer(file))}
										>
											<IconEye /> Preview
										</DropdownMenu.Item>
										<DropdownMenu.Item
											disabled={!canDownload || !dek}
											onclick={() => filesState.withVault(() => download(file))}
										>
											<IconDownload /> Download
										</DropdownMenu.Item>
									</DropdownMenu.Group>
									<DropdownMenu.Separator />
									<DropdownMenu.Group>
										<DropdownMenu.Item
											disabled={!canRevision || !dek}
											onclick={() => filesState.withVault(() => filesState.openRevision(file))}
										>
											<IconHistory /> Add Revision
										</DropdownMenu.Item>
										<DropdownMenu.Item
											disabled={!canShare || !dek}
											onclick={() => filesState.withVault(() => filesState.openShare(file))}
										>
											<IconShare /> Share
										</DropdownMenu.Item>
										<DropdownMenu.Item
											disabled={!(file.uploader_id === currentUserId || isAdmin)}
											onclick={() => filesState.openAccess(file)}
										>
											<IconUsers /> View Access
										</DropdownMenu.Item>
										<DropdownMenu.Item onclick={() => filesState.openVerify(file)}>
											<IconShieldCheck /> Verify Integrity
										</DropdownMenu.Item>
									</DropdownMenu.Group>
									<DropdownMenu.Separator />
									<DropdownMenu.Group>
										<DropdownMenu.Item
											disabled={!(file.uploader_id === currentUserId || canRevision || isAdmin)}
											onclick={() => filesState.openRename(file)}
										>
											<IconPencil /> Rename
										</DropdownMenu.Item>
										<DropdownMenu.Item
											variant="destructive"
											disabled={!canArchive}
											onclick={() => filesState.openArchive(file)}
										>
											<IconArchive /> Archive
										</DropdownMenu.Item>
									</DropdownMenu.Group>
								</DropdownMenu.Content>
							</DropdownMenu.Root>
						</Table.Cell>
					</Table.Row>
				{/each}
			</Table.Body>
		</Table.Root>
	{/if}
</div>

<!-- Dialogs -->
<AddFileDialog
	bind:open={filesState.addFileOpen}
	{applicationId}
	onClose={() => (filesState.addFileOpen = false)}
/>
<MasterPasswordDialog
	bind:open={filesState.masterPasswordOpen}
	onUnlocked={() => filesState.completeUnlock()}
	onCancel={() => filesState.cancelUnlock()}
	onSetupKeys={() => (filesState.generateKeyOpen = true)}
/>
<GenerateKeyDialog
	bind:open={filesState.generateKeyOpen}
	onCompleted={() => filesState.completeUnlock()}
/>
<FileViewer
	bind:open={filesState.viewerOpen}
	file={filesState.viewerFile}
	dek={filesState.viewerFile ? dekOf(filesState.viewerFile) : undefined}
	onClose={() => (filesState.viewerOpen = false)}
/>
<AddRevisionDialog
	bind:open={filesState.revisionOpen}
	file={filesState.revisionFile}
	dek={filesState.revisionFile ? dekOf(filesState.revisionFile) : undefined}
	onClose={() => (filesState.revisionOpen = false)}
/>
<ShareFileDialog
	bind:open={filesState.shareOpen}
	file={filesState.shareFile}
	dek={filesState.shareFile ? dekOf(filesState.shareFile) : undefined}
	onClose={() => (filesState.shareOpen = false)}
/>
<ShareAllFilesDialog
	bind:open={filesState.shareAllOpen}
	files={filesState.files}
	myDeks={filesState.myDeks}
	onClose={() => (filesState.shareAllOpen = false)}
/>
<VerifyIntegrityDialog
	bind:open={filesState.verifyOpen}
	file={filesState.verifyFile}
	onClose={() => (filesState.verifyOpen = false)}
/>
<ViewAccessDialog
	bind:open={filesState.accessOpen}
	file={filesState.accessFile}
	onClose={() => (filesState.accessOpen = false)}
/>
<RenameFileDialog
	bind:open={filesState.renameOpen}
	file={filesState.renameFile}
	onClose={() => (filesState.renameOpen = false)}
/>
<ArchiveFileDialog
	bind:open={filesState.archiveOpen}
	file={filesState.archiveFile}
	onClose={() => (filesState.archiveOpen = false)}
/>
