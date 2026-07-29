<script lang="ts">
	import { page } from '$app/state';
	import { invalidate } from '$app/navigation';
	import { toast } from 'svelte-sonner';
	import * as Dialog from '$lib/shadcn/components/ui/dialog';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Input } from '$lib/shadcn/components/ui/input';
	import { Label } from '$lib/shadcn/components/ui/label';
	import { Spinner } from '$lib/shadcn/components/ui/spinner';
	import { IconHistory } from '@tabler/icons-svelte';
	import { createBrowserSupabaseClient } from '$lib/services/supabase/client';
	import { formatBytes } from '$lib/utils/formatter';
	import type { ApplicationFile, FileDek } from '../types';
	import { uploadRevision } from '../crypto/upload';

	interface Props {
		open: boolean;
		file: ApplicationFile | null;
		dek: FileDek | undefined;
		onClose: () => void;
	}

	let { open = $bindable(false), file, dek, onClose }: Props = $props();

	let newFile = $state<File | null>(null);
	let uploading = $state(false);
	let errorMessage = $state<string | null>(null);

	function handleOpenChange(isOpen: boolean): void {
		open = isOpen;
		if (!isOpen) {
			newFile = null;
			errorMessage = null;
			onClose();
		}
	}

	function handleFileChange(event: Event): void {
		const input = event.currentTarget as HTMLInputElement;
		newFile = input.files?.[0] ?? null;
	}

	async function submit(): Promise<void> {
		if (!file || !dek || !newFile || uploading) return;
		uploading = true;
		errorMessage = null;

		const result = await uploadRevision({
			supabase: createBrowserSupabaseClient(),
			file,
			newFile,
			myDek: dek,
			uploaderId: page.data.user?.id ?? ''
		});

		uploading = false;
		if (result.success) {
			toast.success(`Revision uploaded — "${file.file_name}" is now at v${result.data}.`);
			await invalidate('db:application-detail');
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
				<IconHistory class="size-5" />
				Add Revision
			</Dialog.Title>
			<Dialog.Description>
				Upload a new version of <span class="font-medium">{file?.file_name}</span>. The current
				version (v{file?.current_version}) stays in the ledger — every user with access can decrypt
				the new version.
			</Dialog.Description>
		</Dialog.Header>

		<div class="mt-2 space-y-4">
			<div class="space-y-2">
				<Label for="revision-file">New version</Label>
				<Input id="revision-file" type="file" disabled={uploading} onchange={handleFileChange} />
				{#if newFile}
					<p class="text-xs text-muted-foreground">
						{newFile.name} · {formatBytes(newFile.size)} → v{(file?.current_version ?? 1) + 1}
					</p>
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
				disabled={uploading}
			>
				Cancel
			</Button>
			<Button onclick={submit} disabled={uploading || !newFile}>
				{#if uploading}
					<Spinner data-icon="inline-start" /> Encrypting & Uploading…
				{:else}
					Upload Revision
				{/if}
			</Button>
		</Dialog.Footer>
	</Dialog.Content>
</Dialog.Root>
