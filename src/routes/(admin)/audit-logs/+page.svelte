<script lang="ts">
	import type { PageProps } from './$types';
	import { AuditLogsPageState } from './page.svelte';
	import * as Card from '$lib/shadcn/components/ui/card';
	import { Button } from '$lib/shadcn/components/ui/button';
	import AuditLogStatCards from '$lib/features/audit-logs/components/AuditLogStatCards.svelte';
	import AuditLogToolbar from '$lib/features/audit-logs/components/AuditLogToolbar.svelte';
	import AuditLogTable from '$lib/features/audit-logs/components/AuditLogTable.svelte';
	import AuditLogDetailsSheet from '$lib/features/audit-logs/components/AuditLogDetailsSheet.svelte';
	import PaginationBar from '$lib/shared/components/PaginationBar.svelte';
	import { navigating } from '$app/state';
	import { slide } from 'svelte/transition';
	import { untrack } from 'svelte';
	import { IconRefresh, IconX } from '@tabler/icons-svelte';
	import {
		serializeAuditSorts,
		AUDIT_SORTABLE_COLUMN_LABELS,
		type AuditLogSortColumn
	} from '$lib/features/audit-logs/types';

	let { data }: PageProps = $props();

	const state = new AuditLogsPageState(untrack(() => data.filters.search));

	$effect(() => {
		state.searchDraft = data.filters.search;
	});

	// Realtime: subscribe on mount, tear down on destroy (browser-only).
	$effect(() => {
		state.initRealtime();
		return () => state.destroyRealtime();
	});

	const isBusy = $derived(navigating.to !== null || state.refreshing);
	const pageCount = $derived(Math.max(1, Math.ceil(data.totalCount / data.pageSize)));
	const filters = $derived(data.filters);
	const sorts = $derived(filters.sorts);

	const activeFilterCount = $derived(filters.severity !== '' && filters.severity !== 'all' ? 1 : 0);
	const sortCount = $derived(serializeAuditSorts(sorts) === null ? 0 : sorts.length);
	const hasChips = $derived(activeFilterCount > 0 || filters.search.trim() !== '' || sortCount > 0);

	function removeSort(column: AuditLogSortColumn): void {
		const updated = sorts.filter((s) => s.column !== column);
		state.updateParams({ sort: serializeAuditSorts(updated) });
	}
</script>

{#snippet filterChip(label: string, onRemove: () => void, ariaLabel: string)}
	<span
		class="inline-flex items-center gap-1.5 rounded-full border border-primary/20 bg-primary/10 px-2.5 py-0.5 text-xs font-medium text-primary transition-colors"
	>
		{label}
		<button
			onclick={onRemove}
			class="rounded-full p-0.5 transition-colors hover:bg-primary/20"
			aria-label={ariaLabel}
		>
			<IconX class="size-3" />
		</button>
	</span>
{/snippet}

<div class="mx-auto w-full max-w-7xl p-6">
	<div class="flex flex-col gap-6">
		<div class="flex flex-col gap-1">
			<div class="flex items-center gap-3">
				<h2 class="font-heading text-2xl font-bold tracking-tight">Audit Logs</h2>
				{#if state.live}
					<span
						class="inline-flex items-center gap-1.5 rounded-full border border-emerald-500/25 bg-emerald-500/10 px-2.5 py-0.5 text-xs font-medium text-emerald-600 dark:text-emerald-400"
					>
						<span class="relative flex size-2">
							<span
								class="absolute inline-flex h-full w-full animate-ping rounded-full bg-emerald-400 opacity-75"
							></span>
							<span class="relative inline-flex size-2 rounded-full bg-emerald-500"></span>
						</span>
						Live
					</span>
				{/if}
			</div>
			<p class="text-sm text-muted-foreground">
				Security and activity trail across all system events
			</p>
		</div>

		<AuditLogStatCards stats={data.stats} />

		<Card.Root class="gap-0 overflow-hidden py-0">
			<AuditLogToolbar
				searchDraft={state.searchDraft}
				severity={typeof filters.severity === 'string' ? filters.severity : ''}
				{sorts}
				{activeFilterCount}
				activeSortCount={sortCount}
				{isBusy}
				onSearch={(v) => state.queueSearch(v)}
				onSeverityChange={(v) => state.updateParams({ severity: v === 'all' ? null : v })}
				onClearFilters={() => state.updateParams({ severity: null })}
				onSortsChange={(s) => state.updateParams({ sort: serializeAuditSorts(s) })}
				onRefresh={() => state.handleRefresh()}
			/>

			{#if hasChips}
				<div
					class="flex flex-wrap items-center gap-2 border-b px-3 py-2"
					transition:slide|local={{ duration: 150 }}
				>
					<span class="text-xs font-medium text-muted-foreground">Active filters:</span>
					{#if filters.search.trim() !== ''}
						{@render filterChip(
							`Search: ${filters.search}`,
							() => {
								state.searchDraft = '';
								state.updateParams({ q: null });
							},
							'Remove search filter'
						)}
					{/if}
					{#if filters.severity !== '' && filters.severity !== 'all'}
						{@render filterChip(
							`Severity: ${filters.severity}`,
							() => state.updateParams({ severity: null }),
							'Remove severity filter'
						)}
					{/if}
					{#each sorts as sort (sort.column)}
						{@render filterChip(
							`Sort: ${AUDIT_SORTABLE_COLUMN_LABELS[sort.column]} (${sort.dir})`,
							() => removeSort(sort.column),
							`Remove ${AUDIT_SORTABLE_COLUMN_LABELS[sort.column]} sort`
						)}
					{/each}
					<Button
						variant="ghost"
						size="sm"
						class="h-7 px-2 text-xs font-semibold text-muted-foreground hover:text-foreground"
						onclick={() => state.clearFilters()}
					>
						Reset all
					</Button>
				</div>
			{/if}

			{#if state.newEvents > 0}
				<div
					class="flex justify-center border-b bg-primary/5 px-3 py-2"
					transition:slide|local={{ duration: 150 }}
				>
					<Button
						variant="ghost"
						size="sm"
						class="h-7 gap-1.5 px-3 text-xs font-semibold text-primary hover:text-primary"
						onclick={() => state.handleRefresh()}
					>
						<IconRefresh class="size-3.5" />
						{state.newEvents} new {state.newEvents === 1 ? 'event' : 'events'}. Refresh
					</Button>
				</div>
			{/if}

			<AuditLogTable
				logs={data.logs}
				error={data.error}
				{isBusy}
				hasFilters={hasChips}
				onViewDetails={(log) => state.openDetails(log)}
				onRefresh={() => state.handleRefresh()}
			/>

			{#if !data.error && data.totalCount > 0}
				<div class="border-t p-3">
					<PaginationBar
						page={data.page}
						{pageCount}
						totalCount={data.totalCount}
						pageSize={data.pageSize}
						itemLabel="log entry"
						itemLabelPlural="log entries"
						onNavigate={(p) => state.updateParams({ page: String(p) })}
					/>
				</div>
			{/if}
		</Card.Root>
	</div>
</div>

<AuditLogDetailsSheet log={state.selectedLog} bind:open={state.sheetOpen} />
