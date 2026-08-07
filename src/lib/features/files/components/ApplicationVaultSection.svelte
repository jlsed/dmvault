<script lang="ts">
	import type { ApplicationFile, ClientVaultApplication, FileDek } from '../types';
	import * as Collapsible from '$lib/shadcn/components/ui/collapsible';
	import { Button } from '$lib/shadcn/components/ui/button';
	import StatusBadge from '$lib/features/applications/components/StatusBadge.svelte';
	import FileDropzone from './FileDropzone.svelte';
	import VaultFileRow from './VaultFileRow.svelte';
	import { formatBytes } from '$lib/utils/formatter';
	import { IconArrowRight, IconChevronDown, IconFilterOff, IconUsers } from '@tabler/icons-svelte';

	/** Action handlers shared by every row of the section (wired by the page). */
	export interface VaultRowHandlers {
		preview(file: ApplicationFile): void;
		download(file: ApplicationFile): void;
		addRevision(file: ApplicationFile, dropped: File | null): void;
		share(file: ApplicationFile): void;
		viewAccess(file: ApplicationFile): void;
		verify(file: ApplicationFile): void;
		rename(file: ApplicationFile): void;
		archive(file: ApplicationFile): void;
		viewLineage(file: ApplicationFile): void;
		toggleSelect(file: ApplicationFile): void;
	}

	interface Props {
		app: ClientVaultApplication;
		/** Files visible after search/category filters, already sorted. */
		files: ApplicationFile[];
		/** Unfiltered totals for the header (filter-aware display). */
		totalFileCount: number;
		totalBytes: number;
		filtering: boolean;
		collapsed: boolean;
		canUpload: boolean;
		canDownload: boolean;
		canRevision: boolean;
		canShare: boolean;
		canArchive: boolean;
		isAdmin: boolean;
		currentUserId: string;
		selectedIds: ReadonlySet<string>;
		downloadingId: string | null;
		dekFor: (fileId: string) => FileDek | undefined;
		handlers: VaultRowHandlers;
		onToggleCollapse: () => void;
		onSelectAll: (fileIds: string[], on: boolean) => void;
		onFilesDropped: (files: File[]) => void;
	}

	let {
		app,
		files,
		totalFileCount,
		totalBytes,
		filtering,
		collapsed,
		canUpload,
		canDownload,
		canRevision,
		canShare,
		canArchive,
		isAdmin,
		currentUserId,
		selectedIds,
		downloadingId,
		dekFor,
		handlers,
		onToggleCollapse,
		onSelectAll,
		onFilesDropped
	}: Props = $props();

	const allSelected = $derived(
		files.length > 0 && files.every((file) => selectedIds.has(file.file_id))
	);
	const selectedCount = $derived(files.filter((f) => selectedIds.has(f.file_id)).length);
</script>

<section class="overflow-hidden rounded-xl border bg-card shadow-sm">
	<Collapsible.Root
		open={!collapsed}
		onOpenChange={(open) => {
			if (open === collapsed) onToggleCollapse();
		}}
	>
		<!-- Section header -->
		<div class="flex flex-wrap items-center gap-x-3 gap-y-2 px-4 py-3">
			<Collapsible.Trigger
				class="flex size-7 shrink-0 items-center justify-center rounded-md text-muted-foreground transition-colors hover:bg-muted hover:text-foreground"
				aria-label={collapsed ? 'Expand application section' : 'Collapse application section'}
			>
				<IconChevronDown class="size-4 transition-transform {collapsed ? '-rotate-90' : ''}" />
			</Collapsible.Trigger>

			{#if files.length > 0}
				<input
					type="checkbox"
					checked={allSelected}
					onclick={(e) => e.stopPropagation()}
					onchange={() =>
						onSelectAll(
							files.map((f) => f.file_id),
							!allSelected
						)}
					aria-label="Select all files in {app.title_of_invention}"
					title={allSelected ? 'Deselect all' : 'Select all'}
					class="size-4 shrink-0 cursor-pointer accent-primary"
				/>
			{/if}

			<div
				class="min-w-0 flex-1 cursor-pointer"
				role="button"
				tabindex="0"
				aria-expanded={!collapsed}
				onclick={onToggleCollapse}
				onkeydown={(e) => {
					if (e.key === 'Enter' || e.key === ' ') {
						e.preventDefault();
						onToggleCollapse();
					}
				}}
			>
				<div class="flex flex-wrap items-center gap-2">
					<h2 class="truncate text-sm font-semibold text-foreground">
						{app.title_of_invention}
					</h2>
					{#if app.application_number}
						<span
							class="rounded-md border border-border/70 bg-muted/50 px-1.5 py-0.5 font-mono text-[10px] text-muted-foreground"
						>
							{app.application_number}
						</span>
					{/if}
					<StatusBadge status={app.status} />
				</div>
				<div
					class="mt-0.5 flex flex-wrap items-center gap-x-3 gap-y-0.5 text-[11px] text-muted-foreground"
				>
					{#if app.type_of_invention?.name}
						<span>{app.type_of_invention.name}</span>
					{/if}
					{#if app.team_assigned}
						<span class="inline-flex items-center gap-1">
							<IconUsers class="size-3" />
							{app.team_assigned}
						</span>
					{/if}
					<span>
						{#if filtering && files.length !== totalFileCount}
							{files.length} of {totalFileCount}
							{totalFileCount === 1 ? 'file' : 'files'}
						{:else}
							{totalFileCount}
							{totalFileCount === 1 ? 'file' : 'files'}
						{/if}
						{#if totalBytes > 0}
							· {formatBytes(totalBytes)}{/if}
						{#if selectedCount > 0}
							· <span class="font-semibold text-primary">{selectedCount} selected</span>{/if}
					</span>
				</div>
			</div>

			<Button
				variant="ghost"
				size="sm"
				href="/application/{app.application_id}"
				class="h-7 shrink-0 gap-1 px-2 text-xs text-muted-foreground hover:text-foreground"
			>
				View Application
				<IconArrowRight class="size-3.5" />
			</Button>
		</div>

		<Collapsible.Content>
			<div class="space-y-3 border-t px-3 py-3">
				{#if canUpload}
					<FileDropzone onFiles={onFilesDropped} expanded={totalFileCount === 0} />
				{/if}

				{#if files.length > 0}
					<div class="divide-y divide-border/60 rounded-lg border border-border/60">
						{#each files as file (file.file_id)}
							{@const hasDek = dekFor(file.file_id) !== undefined}
							<VaultFileRow
								{file}
								{hasDek}
								selected={selectedIds.has(file.file_id)}
								downloading={downloadingId === file.file_id}
								{canDownload}
								{canRevision}
								{canShare}
								{canArchive}
								canRename={file.uploader_id === currentUserId || canRevision || isAdmin}
								canManageAccess={file.uploader_id === currentUserId || isAdmin}
								onToggleSelect={() => handlers.toggleSelect(file)}
								onPreview={() => handlers.preview(file)}
								onDownload={() => handlers.download(file)}
								onAddRevision={(dropped) => handlers.addRevision(file, dropped)}
								onShare={() => handlers.share(file)}
								onViewAccess={() => handlers.viewAccess(file)}
								onVerify={() => handlers.verify(file)}
								onRename={() => handlers.rename(file)}
								onArchive={() => handlers.archive(file)}
								onViewLineage={() => handlers.viewLineage(file)}
							/>
						{/each}
					</div>
				{:else if totalFileCount > 0}
					<div
						class="flex items-center justify-center gap-2 rounded-lg border border-dashed border-border/70 py-6 text-center"
					>
						<IconFilterOff class="size-4 text-muted-foreground" />
						<p class="text-sm text-muted-foreground">No files here match the current filters.</p>
					</div>
				{/if}
			</div>
		</Collapsible.Content>
	</Collapsible.Root>
</section>
