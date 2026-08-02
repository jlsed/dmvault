<script lang="ts">
	import type { PageProps } from './$types';
	import { UsersPageState } from './page.svelte';
	import * as Table from '$lib/shadcn/components/ui/table';
	import * as Card from '$lib/shadcn/components/ui/card';
	import * as Empty from '$lib/shadcn/components/ui/empty';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Input } from '$lib/shadcn/components/ui/input';
	import { Skeleton } from '$lib/shadcn/components/ui/skeleton';
	import UserTableRow from '$lib/features/users/components/UserTableRow.svelte';
	import UserFilters from '$lib/features/users/components/UserFilters.svelte';
	import UserSort from '$lib/features/users/components/UserSort.svelte';
	import UserSheet from '$lib/features/users/components/UserSheet.svelte';
	import PaginationBar from '$lib/shared/components/PaginationBar.svelte';
	import LoadingOverlay from '$lib/shared/components/LoadingOverlay.svelte';
	import { hasPermission } from '$lib/constants/permissions';
	import { serializeUserSort, USER_SORTABLE_COLUMN_LABELS } from '$lib/features/users/types';
	import { navigating, page } from '$app/state';
	import { invalidate } from '$app/navigation';
	import { slide } from 'svelte/transition';
	import { untrack } from 'svelte';
	import {
		IconAlertCircle,
		IconRefresh,
		IconSearch,
		IconUserPlus,
		IconUsers,
		IconX
	} from '@tabler/icons-svelte';

	const SKELETON_ROWS = [1, 2, 3, 4, 5] as const;

	let { data }: PageProps = $props();

	const state = new UsersPageState(untrack(() => data.filters.search));

	$effect(() => {
		state.searchDraft = data.filters.search;
	});

	const permissions = $derived(data.permissions ?? []);
	const canCreateUser = $derived(hasPermission(permissions, 'users.create'));
	const canManageAccess = $derived(hasPermission(permissions, 'permissions.manage'));

	const isBusy = $derived(navigating.to !== null || state.refreshing);
	// True only when leaving this route — search/sort/filter/pagination are
	// same-route goto() calls and keep showing skeleton rows instead
	const isNavigatingAway = $derived(
		navigating.to !== null && navigating.to.route.id !== page.route.id
	);
	const filters = $derived(data.filters);
	const sortActive = $derived(serializeUserSort(filters.sort) !== null ? 1 : 0);
	const activeFilterCount = $derived(
		(filters.role !== 'all' ? 1 : 0) + (filters.status !== 'all' ? 1 : 0)
	);
	const hasChips = $derived(
		activeFilterCount > 0 || filters.search.trim() !== '' || sortActive > 0
	);
	const statusLabel = $derived(
		filters.status === 'all' ? '' : filters.status.charAt(0).toUpperCase() + filters.status.slice(1)
	);

	async function refresh(): Promise<void> {
		state.refreshing = true;
		await invalidate('db:user-profiles');
		state.refreshing = false;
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

<div class="flex flex-col gap-4">
	<div class="flex flex-wrap items-end justify-between gap-3">
		<div class="flex flex-col gap-1">
			<h2 class="font-heading text-2xl font-bold tracking-tight">User Management</h2>
			<p class="text-sm text-muted-foreground">
				{data.pagination.totalCount}
				{data.pagination.totalCount === 1 ? 'user' : 'users'} on record
			</p>
		</div>
		{#if canCreateUser}
			<Button variant="default" href="/users/add">
				<IconUserPlus data-icon="inline-start" /> Add User
			</Button>
		{/if}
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
					placeholder="Search name or email…"
					class="pl-9"
				/>
			</div>
			<UserFilters
				role={filters.role}
				status={filters.status}
				roles={data.roles}
				activeCount={activeFilterCount}
				onRoleChange={(v) => state.updateParams({ role: v === 'all' ? null : v })}
				onStatusChange={(v) => state.updateParams({ status: v === 'all' ? null : v })}
				onClear={() => state.updateParams({ role: null, status: null })}
			/>
			<UserSort
				sort={filters.sort}
				activeCount={sortActive}
				onSortChange={(s) => state.updateParams({ sort: serializeUserSort(s) })}
			/>
			<Button
				variant="outline"
				size="icon"
				class="ms-auto"
				disabled={isBusy}
				onclick={refresh}
				aria-label="Refresh users"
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
				{#if filters.role !== 'all'}
					{@render filterChip(
						`Role: ${filters.role}`,
						() => state.updateParams({ role: null }),
						'Remove role filter'
					)}
				{/if}
				{#if filters.status !== 'all'}
					{@render filterChip(
						`Status: ${statusLabel}`,
						() => state.updateParams({ status: null }),
						'Remove status filter'
					)}
				{/if}
				{#if sortActive > 0}
					{@render filterChip(
						`Sort: ${USER_SORTABLE_COLUMN_LABELS[filters.sort.column]} (${filters.sort.dir})`,
						() => state.updateParams({ sort: null }),
						'Remove sort'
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
					<Table.Head>Name</Table.Head>
					<Table.Head>Email</Table.Head>
					<Table.Head>Role</Table.Head>
					<Table.Head>Status</Table.Head>
					<Table.Head>Date Added</Table.Head>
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
									<Empty.Title>Failed to load users</Empty.Title>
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
							<Table.Cell><Skeleton class="h-4 w-32" /></Table.Cell>
							<Table.Cell><Skeleton class="h-4 w-44" /></Table.Cell>
							<Table.Cell><Skeleton class="h-5 w-24 rounded-full" /></Table.Cell>
							<Table.Cell><Skeleton class="h-5 w-16 rounded-full" /></Table.Cell>
							<Table.Cell><Skeleton class="h-4 w-20" /></Table.Cell>
							<Table.Cell><Skeleton class="ms-auto size-7 rounded-md" /></Table.Cell>
						</Table.Row>
					{/each}
				{:else if data.users.length === 0}
					<Table.Row>
						<Table.Cell colspan={6} class="p-0">
							<Empty.Root class="py-12">
								<Empty.Header>
									<Empty.Media variant="icon"><IconUsers /></Empty.Media>
									<Empty.Title>No users found</Empty.Title>
									<Empty.Description>
										{hasChips
											? 'No users match the current search or filters.'
											: 'Staff accounts will appear here once invited.'}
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
					{#each data.users as user (user.user_id)}
						<UserTableRow {user} {canManageAccess} onQuickView={(u) => state.openQuickView(u)} />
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
					itemLabel="user"
					itemLabelPlural="users"
					onNavigate={(p) => state.updateParams({ page: String(p) })}
				/>
			</div>
		{/if}
	</Card.Root>
</div>

<LoadingOverlay open={isNavigatingAway} label="Loading page…" />
<UserSheet data={state.selectedUser} bind:sheetOpen={state.sheetOpen} />
