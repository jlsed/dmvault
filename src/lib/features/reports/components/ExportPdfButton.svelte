<script lang="ts">
	import { IconDownload } from '@tabler/icons-svelte';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Spinner } from '$lib/shadcn/components/ui/spinner';
	import { toast } from 'svelte-sonner';

	interface Props {
		/** Async callback that builds and saves the PDF. */
		buildPdf: () => Promise<void>;
		disabled?: boolean;
	}

	let { buildPdf, disabled = false }: Props = $props();
	let isExporting = $state(false);

	async function handleExport() {
		isExporting = true;
		try {
			// Yield a frame so the UI can show the loading state
			await new Promise<void>((resolve) => requestAnimationFrame(() => resolve()));
			await buildPdf();
			toast.success('PDF exported successfully.');
		} catch (err) {
			console.error('PDF export failed:', err);
			toast.error('Failed to export PDF. Please try again.');
		} finally {
			isExporting = false;
		}
	}
</script>

<Button
	variant="outline"
	size="sm"
	class="gap-2"
	onclick={handleExport}
	disabled={isExporting || disabled}
>
	{#if isExporting}
		<Spinner class="size-4" />
		Exporting…
	{:else}
		<IconDownload data-icon="inline-start" />
		Export PDF
	{/if}
</Button>
