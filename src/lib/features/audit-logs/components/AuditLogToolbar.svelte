<script lang="ts">
	import { Input } from '$lib/shadcn/components/ui/input';
	import { Button } from '$lib/shadcn/components/ui/button';
	import AuditLogFilters from './AuditLogFilters.svelte';
	import AuditLogSort from './AuditLogSort.svelte';
	import AuditLogExportButton from './AuditLogExportButton.svelte';
	import type { AuditLogSort as AuditLogSortType } from '../types';
	import { IconSearch, IconRefresh } from '@tabler/icons-svelte';

	interface Props {
		searchDraft: string;
		severity: string;
		sorts: AuditLogSortType[];
		activeFilterCount: number;
		activeSortCount: number;
		isBusy: boolean;
		onSearch: (value: string) => void;
		onSeverityChange: (value: string) => void;
		onClearFilters: () => void;
		onSortsChange: (sorts: AuditLogSortType[]) => void;
		onRefresh: () => void;
	}

	const {
		searchDraft,
		severity,
		sorts,
		activeFilterCount,
		activeSortCount,
		isBusy,
		onSearch,
		onSeverityChange,
		onClearFilters,
		onSortsChange,
		onRefresh
	}: Props = $props();
</script>

<div class="flex flex-wrap items-center gap-2 border-b p-3">
	<div class="relative min-w-52 flex-1 sm:max-w-sm">
		<IconSearch class="absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" />
		<Input
			value={searchDraft}
			oninput={(e) => onSearch(e.currentTarget.value)}
			type="search"
			placeholder="Search audit logs…"
			class="pl-9"
		/>
	</div>

	<AuditLogFilters
		{severity}
		activeCount={activeFilterCount}
		{onSeverityChange}
		onClear={onClearFilters}
	/>

	<AuditLogSort {sorts} activeCount={activeSortCount} {onSortsChange} />

	<Button
		variant="outline"
		size="icon"
		class="ms-auto"
		disabled={isBusy}
		onclick={onRefresh}
		aria-label="Refresh audit logs"
	>
		<IconRefresh class={isBusy ? 'animate-spin' : ''} />
	</Button>

	<AuditLogExportButton />
</div>
