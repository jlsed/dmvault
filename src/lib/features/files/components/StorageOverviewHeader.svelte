<script lang="ts">
	import { HardDrive, Lock } from '@lucide/svelte';
	import { formatBytes } from '$lib/utils/formatter';

	interface Props {
		storageSizeBytes: number;
		totalFilesCount: number;
		clientVaultsCount: number;
	}

	let { storageSizeBytes, totalFilesCount, clientVaultsCount }: Props = $props();

	// 100 GB default quota in bytes (100 * 1024^3)
	const TOTAL_QUOTA_BYTES = 100 * 1024 * 1024 * 1024;

	let percentageUsed = $derived(
		Math.min(100, Math.max(1, Math.round((storageSizeBytes / TOTAL_QUOTA_BYTES) * 100)))
	);

	let formattedUsed = $derived(formatBytes(storageSizeBytes));
	let formattedQuota = $derived(formatBytes(TOTAL_QUOTA_BYTES));
</script>

<div class="grid grid-cols-1 gap-4 md:grid-cols-2">
	<!-- Storage Utilized Card -->
	<div
		class="relative flex flex-col justify-between rounded-xl border border-border/60 bg-card p-5 shadow-xs transition-colors"
	>
		<div class="flex items-start justify-between">
			<span class="text-sm font-medium text-muted-foreground">Storage Utilized</span>
			<div
				class="flex size-9 items-center justify-center rounded-lg border border-border/40 bg-muted/40 text-muted-foreground"
			>
				<HardDrive class="size-4.5" />
			</div>
		</div>

		<div class="mt-4 flex items-baseline justify-between">
			<div class="flex items-baseline gap-2">
				<span class="text-3xl font-extrabold tracking-tight text-foreground">{percentageUsed}%</span
				>
				<span class="text-sm font-medium text-muted-foreground">Storage Used</span>
			</div>
			<span
				class="inline-flex items-center rounded-full border border-emerald-500/30 bg-emerald-500/10 px-2.5 py-0.5 text-xs font-semibold text-emerald-400"
			>
				Healthy Limit
			</span>
		</div>

		<div class="mt-4 space-y-2">
			<div class="h-2 w-full overflow-hidden rounded-full bg-muted/60">
				<div
					class="h-full rounded-full bg-emerald-500 transition-all duration-500 ease-out"
					style="width: {percentageUsed}%"
				></div>
			</div>
			<p class="text-xs font-medium text-muted-foreground">
				{formattedUsed} of {formattedQuota} allocated
			</p>
		</div>
	</div>

	<!-- Encrypted File Card -->
	<div
		class="relative flex flex-col justify-between rounded-xl border border-border/60 bg-card p-5 shadow-xs transition-colors"
	>
		<div class="flex items-start justify-between">
			<span class="text-sm font-medium text-muted-foreground">Files Stored</span>
			<div
				class="flex size-9 items-center justify-center rounded-lg border border-emerald-500/20 bg-emerald-500/10 text-emerald-400"
			>
				<Lock class="size-4.5" />
			</div>
		</div>

		<div class="mt-4 flex items-baseline justify-between">
			<div class="flex items-baseline gap-2">
				<span class="text-3xl font-extrabold tracking-tight text-foreground">{totalFilesCount}</span
				>
				<span class="text-sm font-medium text-muted-foreground">Encrypted Files</span>
			</div>
			<span
				class="inline-flex items-center rounded-full border border-border/60 bg-muted/60 px-2.5 py-0.5 font-mono text-xs font-semibold text-muted-foreground"
			>
				AES-256-GCM
			</span>
		</div>

		<div class="mt-6">
			<p class="text-xs font-medium text-muted-foreground">
				Zero-knowledge encryption across {clientVaultsCount} client {clientVaultsCount === 1
					? 'vault'
					: 'vaults'}
			</p>
		</div>
	</div>
</div>
