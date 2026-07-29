<script lang="ts">
	import * as Dialog from '$lib/shadcn/components/ui/dialog';
	import { Badge } from '$lib/shadcn/components/ui/badge';
	import { Spinner } from '$lib/shadcn/components/ui/spinner';
	import { IconAlertTriangle, IconFileOff } from '@tabler/icons-svelte';
	import { createBrowserSupabaseClient } from '$lib/services/supabase/client';
	import type { ApplicationFile, FileDek } from '../types';
	import { decryptFile } from '../crypto/decrypt';

	interface Props {
		open: boolean;
		file: ApplicationFile | null;
		dek: FileDek | undefined;
		onClose: () => void;
	}

	type Preview =
		| { kind: 'pdf'; url: string }
		| { kind: 'image'; url: string }
		| { kind: 'text'; text: string }
		| { kind: 'other' };

	let { open = $bindable(false), file, dek, onClose }: Props = $props();

	let loading = $state(false);
	let errorMessage = $state<string | null>(null);
	let hashWarning = $state(false);
	let preview = $state<Preview | null>(null);

	let blobUrl: string | null = null;
	let loadedFileKey: string | null = null;

	$effect(() => {
		const key = open && file && dek ? `${file.file_id}:${file.current_version}` : null;
		if (key && key !== loadedFileKey && file && dek) {
			loadedFileKey = key;
			void loadPreview(file, dek);
		}
		if (!open) {
			loadedFileKey = null;
			resetPreview();
		}
	});

	function resetPreview(): void {
		if (blobUrl) URL.revokeObjectURL(blobUrl);
		blobUrl = null;
		preview = null;
		errorMessage = null;
		hashWarning = false;
		loading = false;
	}

	async function loadPreview(target: ApplicationFile, targetDek: FileDek): Promise<void> {
		resetPreview();
		loading = true;
		const result = await decryptFile({
			supabase: createBrowserSupabaseClient(),
			file: target,
			myDek: targetDek
		});
		loading = false;

		if (!result.success) {
			errorMessage = result.error;
			return;
		}

		hashWarning = !result.data.hashMatches;
		const blob = result.data.blob;
		const mime = target.mime_type;

		if (mime === 'application/pdf') {
			blobUrl = URL.createObjectURL(blob);
			preview = { kind: 'pdf', url: blobUrl };
		} else if (mime.startsWith('image/')) {
			blobUrl = URL.createObjectURL(blob);
			preview = { kind: 'image', url: blobUrl };
		} else if (mime.startsWith('text/') || mime === 'application/json') {
			const text = await blob.text();
			preview = { kind: 'text', text: text.slice(0, 200_000) };
		} else {
			preview = { kind: 'other' };
		}
	}

	function handleOpenChange(isOpen: boolean): void {
		open = isOpen;
		if (!isOpen) onClose();
	}
</script>

<Dialog.Root {open} onOpenChange={handleOpenChange}>
	<Dialog.Content class="flex h-[85vh] flex-col sm:max-w-4xl">
		<Dialog.Header>
			<Dialog.Title class="flex items-center gap-2">
				<span class="truncate">{file?.file_name ?? 'File preview'}</span>
				{#if file}
					<Badge variant="outline" class="shrink-0 font-mono text-xs">v{file.current_version}</Badge
					>
				{/if}
			</Dialog.Title>
			<Dialog.Description
				>Decrypted in your browser — plaintext never touches the server.</Dialog.Description
			>
		</Dialog.Header>

		{#if hashWarning}
			<div
				class="flex items-start gap-2 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-800 dark:border-amber-900 dark:bg-amber-950 dark:text-amber-200"
			>
				<IconAlertTriangle class="mt-0.5 size-4 shrink-0" />
				Integrity warning: the decrypted content hash does not match the recorded original hash. The file
				may have been tampered with.
			</div>
		{/if}

		<div class="min-h-0 flex-1 overflow-hidden rounded-lg border bg-muted/30">
			{#if loading}
				<div class="flex h-full flex-col items-center justify-center gap-2 text-muted-foreground">
					<Spinner class="size-6" />
					<p class="text-sm">Decrypting…</p>
				</div>
			{:else if errorMessage}
				<div class="flex h-full flex-col items-center justify-center gap-2 text-destructive">
					<IconFileOff class="size-8" />
					<p class="max-w-md px-4 text-center text-sm">{errorMessage}</p>
				</div>
			{:else if preview?.kind === 'pdf'}
				<iframe src={preview.url} title="PDF preview" class="h-full w-full" sandbox=""></iframe>
			{:else if preview?.kind === 'image'}
				<div class="flex h-full items-center justify-center overflow-auto p-4">
					<img
						src={preview.url}
						alt={file?.file_name ?? 'Preview'}
						class="max-h-full max-w-full object-contain"
					/>
				</div>
			{:else if preview?.kind === 'text'}
				<pre
					class="h-full overflow-auto p-4 font-mono text-xs whitespace-pre-wrap">{preview.text}</pre>
			{:else if preview?.kind === 'other'}
				<div class="flex h-full flex-col items-center justify-center gap-2 text-muted-foreground">
					<IconFileOff class="size-8" />
					<p class="text-sm">No preview available for this file type. Use Download instead.</p>
				</div>
			{/if}
		</div>
	</Dialog.Content>
</Dialog.Root>
