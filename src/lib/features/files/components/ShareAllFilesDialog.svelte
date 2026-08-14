<script lang="ts">
	import { page } from '$app/state';
	import { toast } from 'svelte-sonner';
	import * as Dialog from '$lib/shadcn/components/ui/dialog';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Label } from '$lib/shadcn/components/ui/label';
	import { Spinner } from '$lib/shadcn/components/ui/spinner';
	import { IconShare } from '@tabler/icons-svelte';
	import { createBrowserSupabaseClient } from '$lib/services/supabase/client';
	import { formatName } from '$lib/utils/formatter';
	import type { ApplicationFile, FileDek, KeyDirectoryEntry } from '../types';
	import { fetchKeyDirectory, shareAllFilesWithUser } from '../crypto/share';

	interface Props {
		open: boolean;
		files: ApplicationFile[];
		myDeks: Map<string, FileDek>;
		/** Dialog title - "Share All Files" on the application page. */
		title?: string;
		/** Description scope phrase - "every file of this application" by default. */
		scopeLabel?: string;
		onClose: () => void;
	}

	let {
		open = $bindable(false),
		files,
		myDeks,
		title = 'Share All Files',
		scopeLabel = 'every file of this application',
		onClose
	}: Props = $props();

	let directory = $state<KeyDirectoryEntry[] | null>(null);
	let targetId = $state('');
	let sharing = $state(false);
	let errorMessage = $state<string | null>(null);

	const supabase = createBrowserSupabaseClient();
	const currentUserId = $derived(page.data.user?.id ?? '');
	const others = $derived((directory ?? []).filter((d) => d.user_id !== currentUserId));
	const shareableCount = $derived(files.filter((f) => myDeks.has(f.file_id)).length);

	// Refetch on EVERY open: recipients can rotate their keypairs between
	// opens, and a stale directory would re-wrap DEKs for a retired key.
	$effect(() => {
		if (open && directory === null) {
			void fetchKeyDirectory(supabase).then((d) => (directory = d));
		}
	});

	function handleOpenChange(isOpen: boolean): void {
		open = isOpen;
		if (!isOpen) {
			targetId = '';
			errorMessage = null;
			directory = null;
			onClose();
		}
	}

	async function submit(): Promise<void> {
		if (!targetId || sharing) return;
		const target = others.find((d) => d.user_id === targetId);
		if (!target) return;
		sharing = true;
		errorMessage = null;

		const result = await shareAllFilesWithUser({ supabase, files, myDeks, target });
		sharing = false;

		if (result.success) {
			const { shared, alreadyHadAccess, skipped, failed } = result.data;
			const parts = [
				`${shared} shared`,
				alreadyHadAccess > 0 ? `${alreadyHadAccess} already had access` : null,
				skipped > 0 ? `${skipped} skipped (no access key of yours)` : null,
				failed.length > 0 ? `${failed.length} failed` : null
			].filter(Boolean);
			if (failed.length > 0) {
				toast.warning('Bulk share finished with errors.', { description: parts.join(' · ') });
			} else {
				toast.success('Bulk share complete.', { description: parts.join(' · ') });
			}
			handleOpenChange(false);
		} else {
			errorMessage = result.error;
		}
	}
</script>

<Dialog.Root {open} onOpenChange={handleOpenChange}>
	<Dialog.Content class="sm:max-w-md">
		<Dialog.Header>
			<Dialog.Title class="flex items-center gap-2">
				<IconShare class="size-5" />
				{title}
			</Dialog.Title>
			<Dialog.Description>
				Grant access to {scopeLabel} you hold a key for ({shareableCount}
				of {files.length}). Each key is re-wrapped for the recipient inside your browser.
			</Dialog.Description>
		</Dialog.Header>

		<div class="mt-2 space-y-4">
			<div class="space-y-2">
				<Label for="share-all-target">Recipient</Label>
				{#if directory === null}
					<div class="flex items-center gap-2 text-sm text-muted-foreground">
						<Spinner class="size-4" /> Loading recipients…
					</div>
				{:else if others.length === 0}
					<p class="text-sm text-muted-foreground">No other users have encryption keys yet.</p>
				{:else}
					<select
						id="share-all-target"
						bind:value={targetId}
						disabled={sharing}
						class="flex h-9 w-full rounded-md border border-input bg-background px-3 text-sm shadow-xs outline-none focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/50"
					>
						<option value="" disabled>Select a user…</option>
						{#each others as user (user.user_id)}
							<option value={user.user_id}>
								{formatName(user.first_name ?? '', user.middle_name, user.last_name ?? '')} - {user.role}
							</option>
						{/each}
					</select>
				{/if}
			</div>

			{#if errorMessage}
				<p class="text-sm text-destructive">{errorMessage}</p>
			{/if}
		</div>

		<Dialog.Footer class="mt-4">
			<Button
				type="button"
				variant="outline"
				onclick={() => handleOpenChange(false)}
				disabled={sharing}
			>
				Cancel
			</Button>
			<Button onclick={submit} disabled={sharing || !targetId || shareableCount === 0}>
				{#if sharing}
					<Spinner data-icon="inline-start" /> Sharing…
				{:else}
					Share {shareableCount} {shareableCount === 1 ? 'File' : 'Files'}
				{/if}
			</Button>
		</Dialog.Footer>
	</Dialog.Content>
</Dialog.Root>
