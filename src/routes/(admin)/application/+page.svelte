<script lang="ts">
	import type { PageProps } from './$types';
	import { ApplicationsPageState } from './page.svelte';
	import * as Table from '$lib/shadcn/components/ui/table';
	import * as Card from '$lib/shadcn/components/ui/card';
	import * as Empty from '$lib/shadcn/components/ui/empty';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Input } from '$lib/shadcn/components/ui/input';
	import { Skeleton } from '$lib/shadcn/components/ui/skeleton';
	import ApplicationTableRow from '$lib/features/applications/components/ApplicationTableRow.svelte';
	import ApplicationFilters from '$lib/features/applications/components/ApplicationFilters.svelte';
	import ApplicationSheet from '$lib/features/applications/components/ApplicationSheet.svelte';
	import ArchiveApplicationDialog from '$lib/features/applications/components/ArchiveApplicationDialog.svelte';
	import PaginationBar from '$lib/shared/components/PaginationBar.svelte';
	import { hasPermission } from '$lib/constants/permissions';
	import type { ApplicationSortColumn } from '$lib/features/applications/types';
	import { navigating } from '$app/state';
	import { invalidate } from '$app/navigation';
	import { slide } from 'svelte/transition';
	import { untrack } from 'svelte';
	import {
		IconAlertCircle,
		IconArrowsSort,
		IconFileAlert,
		IconFileDescription,
		IconRefresh,
		IconSearch,
		IconSortAscending,
		IconSortDescending,
		IconTimeline,
		IconX
	} from '@tabler/icons-svelte';

	const SKELETON_ROWS = [1, 2, 3, 4, 5] as const;

	let { data }: PageProps = $props();

	const state = new ApplicationsPageState(untrack(() => data.filters.search));

	$effect(() => {
		state.searchDraft = data.filters.search;
	});

	const permissions = $derived(data.permissions ?? []);
	const canEdit = $derived(hasPermission(permissions, 'applications.edit'));
	const canArchive = $derived(hasPermission(permissions, 'applications.archive'));

	const isBusy = $derived(navigating.to !== null || state.refreshing);
	const filters = $derived(data.filters);
	const activeFilterCount = $derived(
		(filters.status !== 'all' ? 1 : 0) + (filters.typeId !== 'all' ? 1 : 0)
	);
	const hasChips = $derived(
		activeFilterCount > 0 || filters.missingAppNum || filters.search.trim() !== ''
	);
	const typeName = $derived(
		filters.typeId === 'all'
			? ''
			: (data.inventionTypes.find((t) => t.id === filters.typeId)?.name ?? '')
	);

	function toggleSort(column: ApplicationSortColumn): void {
		const dir = filters.sort === column && filters.dir === 'asc' ? 'desc' : 'asc';
		state.updateParams({ sort: column, dir });
	}

	async function refresh(): Promise<void> {
		state.refreshing = true;
		await invalidate('db:ip-applications');
		state.refreshing = false;
	}
</script>

{#snippet sortableHead(column: ApplicationSortColumn, label: string)}
	<Table.Head>
		<button
			class="flex items-center gap-1 font-semibold transition-colors hover:text-foreground"
			onclick={() => toggleSort(column)}
		>
			{label}
			{#if filters.sort === column}
				{#if filters.dir === 'asc'}
					<IconSortAscending class="size-3.5 text-primary" />
				{:else}
					<IconSortDescending class="size-3.5 text-primary" />
				{/if}
			{:else}
				<IconArrowsSort class="size-3.5 text-muted-foreground opacity-50" />
			{/if}
		</button>
	</Table.Head>
{/snippet}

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

<div class="flex flex-col gap-4">
	<div class="flex flex-wrap items-end justify-between gap-3">
		<div class="flex flex-col gap-1">
			<h2 class="font-heading text-2xl font-bold tracking-tight">Client Applications</h2>
			<p class="text-sm text-muted-foreground">
				{data.pagination.totalCount}
				{data.pagination.totalCount === 1 ? 'application' : 'applications'} on record
			</p>
		</div>
		<Button variant="outline" href="/application/timeline">
			<IconTimeline data-icon="inline-start" /> Timeline
		</Button>
	</div>

	<Card.Root class="gap-0 overflow-hidden py-0">
		<!-- Toolbar -->
		<div class="flex flex-wrap items-center gap-2 border-b p-3">
			<div class="relative min-w-52 flex-1 sm:max-w-sm">
				<IconSearch class="absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" />
				<Input
					value={state.searchDraft}
					oninput={(e) => state.queueSearch(e.currentTarget.value)}
					type="search"
					placeholder="Search title, app #, or client…"
					class="pl-9"
				/>
			</div>
			<ApplicationFilters
				status={filters.status}
				typeId={String(filters.typeId)}
				inventionTypes={data.inventionTypes}
				activeCount={activeFilterCount}
				onStatusChange={(v) => state.updateParams({ status: v === 'all' ? null : v })}
				onTypeChange={(v) => state.updateParams({ type: v === 'all' ? null : v })}
				onClear={() => state.updateParams({ status: null, type: null })}
			/>
			<Button
				variant={filters.missingAppNum ? 'secondary' : 'outline'}
				onclick={() => state.updateParams({ missingAppNum: filters.missingAppNum ? null : '1' })}
			>
				<IconFileAlert data-icon="inline-start" /> No IPOPHIL ID
			</Button>
			<Button
				variant="outline"
				size="icon"
				class="ms-auto"
				disabled={isBusy}
				onclick={refresh}
				aria-label="Refresh applications"
			>
				<IconRefresh class={isBusy ? 'animate-spin' : ''} />
			</Button>
		</div>

		<!-- Active filter chips -->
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
							state.updateParams({ search: null });
						},
						'Remove search filter'
					)}
				{/if}
				{#if filters.status !== 'all'}
					{@render filterChip(
						`Status: ${filters.status}`,
						() => state.updateParams({ status: null }),
						'Remove status filter'
					)}
				{/if}
				{#if filters.typeId !== 'all'}
					{@render filterChip(
						`Type: ${typeName}`,
						() => state.updateParams({ type: null }),
						'Remove type filter'
					)}
				{/if}
				{#if filters.missingAppNum}
					{@render filterChip(
						'Missing App #',
						() => state.updateParams({ missingAppNum: null }),
						'Remove missing app number filter'
					)}
				{/if}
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

		<!-- Table -->
		<Table.Root>
			<Table.Header>
				<Table.Row>
					{@render sortableHead('application_number', 'Application #')}
					{@render sortableHead('title_of_invention', 'Title of Invention')}
					{@render sortableHead('client', 'Client')}
					{@render sortableHead('status', 'Status')}
					{@render sortableHead('created_at', 'Date Created')}
					<Table.Head class="w-10"><span class="sr-only">Actions</span></Table.Head>
				</Table.Row>
			</Table.Header>
			<Table.Body>
				{#if data.error}
					<Table.Row>
						<Table.Cell colspan={6} class="p-0">
							<Empty.Root class="py-12">
								<Empty.Header>
									<Empty.Media variant="icon"><IconAlertCircle /></Empty.Media>
									<Empty.Title>Failed to load applications</Empty.Title>
									<Empty.Description>{data.error}</Empty.Description>
								</Empty.Header>
								<Empty.Content>
									<Button variant="outline" size="sm" onclick={refresh}>Try Again</Button>
								</Empty.Content>
							</Empty.Root>
						</Table.Cell>
					</Table.Row>
				{:else if isBusy}
					{#each SKELETON_ROWS as row (row)}
						<Table.Row>
							<Table.Cell><Skeleton class="h-4 w-20" /></Table.Cell>
							<Table.Cell><Skeleton class="h-4 w-full max-w-72" /></Table.Cell>
							<Table.Cell><Skeleton class="h-4 w-28" /></Table.Cell>
							<Table.Cell><Skeleton class="h-5 w-24 rounded-full" /></Table.Cell>
							<Table.Cell><Skeleton class="h-4 w-20" /></Table.Cell>
							<Table.Cell><Skeleton class="ms-auto size-7 rounded-md" /></Table.Cell>
						</Table.Row>
					{/each}
				{:else if data.applications.length === 0}
					<Table.Row>
						<Table.Cell colspan={6} class="p-0">
							<Empty.Root class="py-12">
								<Empty.Header>
									<Empty.Media variant="icon"><IconFileDescription /></Empty.Media>
									<Empty.Title>No applications found</Empty.Title>
									<Empty.Description>
										{hasChips
											? 'No applications match the current search or filters.'
											: 'Applications filed for clients will appear here.'}
									</Empty.Description>
								</Empty.Header>
								{#if hasChips}
									<Empty.Content>
										<Button variant="outline" size="sm" onclick={() => state.clearFilters()}>
											Clear filters
										</Button>
									</Empty.Content>
								{/if}
							</Empty.Root>
						</Table.Cell>
					</Table.Row>
				{:else}
					{#each data.applications as app (app.application_id)}
						<ApplicationTableRow
							{app}
							{canEdit}
							{canArchive}
							onQuickView={(a) => state.openQuickView(a)}
							onArchive={(a) => state.openArchive(a)}
						/>
					{/each}
				{/if}
			</Table.Body>
		</Table.Root>

		<!-- Pagination -->
		{#if !data.error && data.pagination.totalCount > 0}
			<div class="border-t p-3">
				<PaginationBar
					page={data.pagination.page}
					pageCount={data.pagination.pageCount}
					totalCount={data.pagination.totalCount}
					pageSize={data.pagination.pageSize}
					onNavigate={(p) => state.updateParams({ page: String(p) })}
				/>
			</div>
		{/if}
	</Card.Root>
</div>

<ApplicationSheet data={state.selectedApp} bind:sheetOpen={state.sheetOpen} />
<ArchiveApplicationDialog
	bind:open={state.archiveOpen}
	app={state.archiveTarget}
	onClose={() => state.closeArchive()}
/>
