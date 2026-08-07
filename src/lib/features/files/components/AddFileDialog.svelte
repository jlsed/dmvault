<script lang="ts">
	import { SvelteSet } from 'svelte/reactivity';
	import { page } from '$app/state';
	import { invalidate } from '$app/navigation';
	import { toast } from 'svelte-sonner';
	import * as Dialog from '$lib/shadcn/components/ui/dialog';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Input } from '$lib/shadcn/components/ui/input';
	import { Label } from '$lib/shadcn/components/ui/label';
	import { Spinner } from '$lib/shadcn/components/ui/spinner';
	import { IconUpload } from '@tabler/icons-svelte';
	import { createBrowserSupabaseClient } from '$lib/services/supabase/client';
	import { formatBytes, formatName } from '$lib/utils/formatter';
	import type { KeyDirectoryEntry } from '../types';
	import { fetchKeyDirectory } from '../crypto/share';
	import { uploadEncryptedFile } from '../crypto/upload';

	interface Props {
		open: boolean;
		applicationId: string;
		/** Route invalidation key owning the surrounding file list. */
		invalidateKey?: string;
		onClose: () => void;
	}

	let {
		open = $bindable(false),
		applicationId,
		invalidateKey = 'db:application-detail',
		onClose
	}: Props = $props();

	let selectedFiles = $state<File[]>([]);
	let directory = $state<KeyDirectoryEntry[] | null>(null);
	let recipientIds = new SvelteSet<string>();
	let uploading = $state(false);
	let progressText = $state('');
	let errorMessage = $state<string | null>(null);

	const supabase = createBrowserSupabaseClient();
	const currentUserId = $derived(page.data.user?.id ?? '');
	const selfEntry = $derived(directory?.find((d) => d.user_id === currentUserId) ?? null);
	const others = $derived((directory ?? []).filter((d) => d.user_id !== currentUserId));

	$effect(() => {
		if (open && directory === null) {
			void fetchKeyDirectory(supabase).then((d) => (directory = d));
		}
	});

	function handleOpenChange(isOpen: boolean): void {
		open = isOpen;
		if (!isOpen) {
			selectedFiles = [];
			recipientIds.clear();
			errorMessage = null;
			progressText = '';
			onClose();
		}
	}

	function handleFilesChange(event: Event): void {
		const input = event.currentTarget as HTMLInputElement;
		selectedFiles = input.files ? [...input.files] : [];
	}

	function toggleRecipient(userId: string): void {
		if (recipientIds.has(userId)) recipientIds.delete(userId);
		else recipientIds.add(userId);
	}

	async function submit(): Promise<void> {
		if (selectedFiles.length === 0 || uploading) return;
		if (!selfEntry) {
			errorMessage = 'Your account has no encryption keys. Ask an administrator to set them up.';
			return;
		}
		uploading = true;
		errorMessage = null;

		const recipients = [selfEntry, ...others.filter((d) => recipientIds.has(d.user_id))];
		const failures: string[] = [];
		let uploaded = 0;

		for (const [index, file] of selectedFiles.entries()) {
			progressText = `Encrypting & uploading ${index + 1}/${selectedFiles.length} — ${file.name}`;
			const result = await uploadEncryptedFile({
				supabase,
				applicationId,
				file,
				recipients,
				uploaderId: currentUserId
			});
			if (result.success) uploaded++;
			else failures.push(`${file.name}: ${result.error}`);
		}

		uploading = false;
		progressText = '';

		if (uploaded > 0) {
			toast.success(
				uploaded === 1 ? 'File uploaded.' : `${uploaded} files uploaded.`,
				failures.length > 0 ? { description: `${failures.length} failed.` } : undefined
			);
			await invalidate(invalidateKey);
		}
		if (failures.length > 0) {
			errorMessage = failures.join('\n');
			if (uploaded === 0) return; // keep the dialog open on total failure
		}
		handleOpenChange(false);
	}
</script>

<Dialog.Root {open} onOpenChange={handleOpenChange}>
	<Dialog.Content class="sm:max-w-lg">
		<Dialog.Header>
			<Dialog.Title class="flex items-center gap-2">
				<IconUpload class="size-5" />
				Upload Encrypted Files
			</Dialog.Title>
			<Dialog.Description>
				Files are encrypted in your browser with AES-256-GCM before upload. The server only ever
				stores ciphertext.
			</Dialog.Description>
		</Dialog.Header>

		<div class="mt-2 space-y-4">
			<div class="space-y-2">
				<Label for="file-input">Files</Label>
				<Input
					id="file-input"
					type="file"
					multiple
					disabled={uploading}
					onchange={handleFilesChange}
				/>
				{#if selectedFiles.length > 0}
					<ul class="max-h-28 space-y-1 overflow-y-auto rounded-md border p-2 text-xs">
						{#each selectedFiles as file (file.name + file.size)}
							<li class="flex items-center justify-between gap-2">
								<span class="truncate">{file.name}</span>
								<span class="shrink-0 text-muted-foreground">{formatBytes(file.size)}</span>
							</li>
						{/each}
					</ul>
				{/if}
			</div>

			<div class="space-y-2">
				<Label>Share with (optional)</Label>
				<p class="text-xs text-muted-foreground">
					You always have access as the uploader. Selected users get their own wrapped key.
				</p>
				{#if directory === null}
					<div class="flex items-center gap-2 text-sm text-muted-foreground">
						<Spinner class="size-4" /> Loading recipients…
					</div>
				{:else if others.length === 0}
					<p class="text-sm text-muted-foreground">No other users have encryption keys yet.</p>
				{:else}
					<ul class="max-h-36 space-y-1 overflow-y-auto rounded-md border p-2">
						{#each others as user (user.user_id)}
							<li>
								<label
									class="flex cursor-pointer items-center gap-2 rounded px-1 py-0.5 text-sm hover:bg-accent"
								>
									<input
										type="checkbox"
										checked={recipientIds.has(user.user_id)}
										disabled={uploading}
										onchange={() => toggleRecipient(user.user_id)}
									/>
									<span class="truncate">
										{formatName(user.first_name ?? '', user.middle_name, user.last_name ?? '')}
									</span>
									<span class="ml-auto shrink-0 text-xs text-muted-foreground">{user.role}</span>
								</label>
							</li>
						{/each}
					</ul>
				{/if}
			</div>

			{#if progressText}
				<div class="flex items-center gap-2 text-sm text-muted-foreground">
					<Spinner class="size-4" />
					<span class="truncate">{progressText}</span>
				</div>
			{/if}

			{#if errorMessage}
				<p class="text-sm whitespace-pre-line text-destructive">{errorMessage}</p>
			{/if}
		</div>

		<Dialog.Footer class="mt-4">
			<Button
				type="button"
				variant="outline"
				onclick={() => handleOpenChange(false)}
				disabled={uploading}
			>
				Cancel
			</Button>
			<Button onclick={submit} disabled={uploading || selectedFiles.length === 0 || !selfEntry}>
				{#if uploading}
					<Spinner data-icon="inline-start" /> Uploading…
				{:else}
					Encrypt & Upload
				{/if}
			</Button>
		</Dialog.Footer>
	</Dialog.Content>
</Dialog.Root>
