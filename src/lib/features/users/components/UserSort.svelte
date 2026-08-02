<script lang="ts">
	import * as Popover from '$lib/shadcn/components/ui/popover';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { cn } from '$lib/shadcn/utils.js';
	import {
		DEFAULT_USER_SORT,
		USER_SORTABLE_COLUMNS,
		USER_SORTABLE_COLUMN_LABELS,
		type UserSort,
		type UserSortColumn
	} from '../types';
	import { IconArrowsSort, IconSortAscending, IconSortDescending } from '@tabler/icons-svelte';

	interface Props {
		sort: UserSort;
		/** 0 hides the badge — pass 0 when the sort is the default */
		activeCount: number;
		onSortChange: (sort: UserSort) => void;
	}

	let { sort, activeCount, onSortChange }: Props = $props();

	/** Same column + same direction toggles back to the default sort. */
	function applyDirection(column: UserSortColumn, dir: 'asc' | 'desc'): void {
		if (sort.column === column && sort.dir === dir) {
			onSortChange(DEFAULT_USER_SORT);
		} else {
			onSortChange({ column, dir });
		}
	}
</script>

<Popover.Root>
	<Popover.Trigger>
		{#snippet child({ props })}
			<Button {...props} variant="outline" class="relative">
				<IconArrowsSort data-icon="inline-start" /> Sort
				{#if activeCount > 0}
					<span
						class="absolute -top-1.5 -right-1.5 flex h-4 min-w-4 items-center justify-center rounded-full bg-primary px-1 text-[10px] leading-none font-bold text-primary-foreground shadow-sm"
					>
						{activeCount}
					</span>
				{/if}
			</Button>
		{/snippet}
	</Popover.Trigger>
	<Popover.Content class="w-80" align="start">
		<div class="flex flex-col gap-4">
			<div class="flex items-center justify-between border-b pb-2">
				<h4 class="text-sm font-semibold">Sort Users</h4>
				{#if activeCount > 0}
					<Button
						variant="ghost"
						size="sm"
						class="h-auto p-0 text-xs text-muted-foreground hover:text-foreground"
						onclick={() => onSortChange(DEFAULT_USER_SORT)}
					>
						Clear
					</Button>
				{/if}
			</div>

			<div class="flex flex-col gap-1">
				{#each USER_SORTABLE_COLUMNS as column (column)}
					{@const active = sort.column === column}
					<div class="flex items-center gap-2">
						<span class="flex-1 truncate text-sm font-medium">
							{USER_SORTABLE_COLUMN_LABELS[column]}
						</span>
						<div class="flex items-center gap-0.5">
							<Button
								variant={active && sort.dir === 'asc' ? 'secondary' : 'ghost'}
								size="icon"
								class="size-7"
								aria-label="Sort {USER_SORTABLE_COLUMN_LABELS[column]} ascending"
								aria-pressed={active && sort.dir === 'asc'}
								onclick={() => applyDirection(column, 'asc')}
							>
								<IconSortAscending
									class={cn('size-4', active && sort.dir === 'asc' && 'text-primary')}
								/>
							</Button>
							<Button
								variant={active && sort.dir === 'desc' ? 'secondary' : 'ghost'}
								size="icon"
								class="size-7"
								aria-label="Sort {USER_SORTABLE_COLUMN_LABELS[column]} descending"
								aria-pressed={active && sort.dir === 'desc'}
								onclick={() => applyDirection(column, 'desc')}
							>
								<IconSortDescending
									class={cn('size-4', active && sort.dir === 'desc' && 'text-primary')}
								/>
							</Button>
						</div>
					</div>
				{/each}
			</div>

			<p class="border-t pt-2 text-xs text-muted-foreground">
				Pick the same direction again to reset to the default sort.
			</p>
		</div>
	</Popover.Content>
</Popover.Root>
