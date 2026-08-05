import { SvelteSet } from 'svelte/reactivity';
import { fuzzyFilter } from '$lib/utils/fuzzy';
import { sortArchivedItems } from '$lib/features/archive/helpers';
import {
	EXPIRING_SOON_DAYS,
	type ArchivedItem,
	type ArchiveCategoryFilter,
	type ArchiveSortRule,
	type RestoreOutcome
} from '$lib/features/archive/types';

const PAGE_SIZE = 15;

const DEFAULT_SORT: ArchiveSortRule[] = [{ column: 'days_remaining', direction: 'asc' }];

/** Maps `?type=` deep-link values from entity pages to category filters. */
const TYPE_PARAM_MAP: Record<string, ArchiveCategoryFilter> = {
	clients: 'client',
	applications: 'application',
	files: 'file',
	expiring: 'expiring'
};

/**
 * Client-side state for the /archive hub. The whole archived set arrives in
 * one payload, so search/filter/sort/pagination all run in-memory.
 */
export class ArchivePageState {
	searchQuery = $state('');
	category = $state<ArchiveCategoryFilter>('all');
	sortRules = $state<ArchiveSortRule[]>(DEFAULT_SORT);
	page = $state(1);

	/** Selected row keys (`${kind}:${id}`) for batch restore. */
	readonly selected = new SvelteSet<string>();

	// Dialog state
	restoreTarget = $state<ArchivedItem | null>(null);
	purgeTarget = $state<ArchivedItem | null>(null);
	restoreOutcomes = $state<RestoreOutcome[] | null>(null);
	submitting = $state(false);

	/** Full archived set (one server payload, re-synced on invalidation). */
	items = $state<ArchivedItem[]>([]);

	constructor(items: ArchivedItem[], initialType: string | null) {
		this.items = items;
		if (initialType && TYPE_PARAM_MAP[initialType]) {
			this.category = TYPE_PARAM_MAP[initialType];
		}
	}

	/** Re-syncs after server invalidation; drops selections that no longer exist. */
	syncItems(items: ArchivedItem[]): void {
		this.items = items;
		const keys = new SvelteSet(items.map((i) => i.key));
		for (const key of [...this.selected]) {
			if (!keys.has(key)) this.selected.delete(key);
		}
	}

	expiringItems = $derived(this.items.filter((i) => i.daysRemaining <= EXPIRING_SOON_DAYS));

	categoryCounts = $derived.by(() => {
		const counts: Record<ArchiveCategoryFilter, number> = {
			all: this.items.length,
			expiring: this.expiringItems.length,
			client: 0,
			application: 0,
			file: 0
		};
		for (const item of this.items) counts[item.kind]++;
		return counts;
	});

	/** Search + category filtered, then priority-sorted. */
	visibleItems = $derived.by(() => {
		let list = this.items;
		if (this.category === 'expiring') {
			list = list.filter((i) => i.daysRemaining <= EXPIRING_SOON_DAYS);
		} else if (this.category !== 'all') {
			list = list.filter((i) => i.kind === this.category);
		}
		list = fuzzyFilter(list, this.searchQuery, (i) => [
			i.name,
			i.context,
			i.parent?.name,
			...i.linkedChildren.map((c) => c.name)
		]);
		return sortArchivedItems(list, this.sortRules);
	});

	pageCount = $derived(Math.max(1, Math.ceil(this.visibleItems.length / PAGE_SIZE)));
	pageItems = $derived(this.visibleItems.slice((this.page - 1) * PAGE_SIZE, this.page * PAGE_SIZE));

	readonly pageSize = PAGE_SIZE;

	setCategory(category: ArchiveCategoryFilter): void {
		this.category = category;
		this.page = 1;
	}

	setSearch(query: string): void {
		this.searchQuery = query;
		this.page = 1;
	}

	setPage(page: number): void {
		this.page = Math.min(Math.max(1, page), this.pageCount);
	}

	toggleSort(column: ArchiveSortRule['column'], direction: 'asc' | 'desc'): void {
		const existing = this.sortRules.findIndex((r) => r.column === column);
		if (existing >= 0 && this.sortRules[existing].direction === direction) {
			// Re-picking the same column+direction removes that rule.
			this.sortRules = this.sortRules.filter((_, i) => i !== existing);
			return;
		}
		const rule: ArchiveSortRule = { column, direction };
		this.sortRules =
			existing >= 0
				? this.sortRules.map((r, i) => (i === existing ? rule : r))
				: [...this.sortRules, rule];
	}

	clearSort(): void {
		this.sortRules = DEFAULT_SORT;
	}

	/** Expiring alert "Review" shortcut: filter + most-urgent-first. */
	reviewExpiring(): void {
		this.category = 'expiring';
		this.sortRules = [{ column: 'days_remaining', direction: 'asc' }];
		this.page = 1;
	}

	// ─── Selection ───────────────────────────────────────────────────────────

	toggleSelected(key: string): void {
		if (this.selected.has(key)) this.selected.delete(key);
		else this.selected.add(key);
	}

	toggleSelectAllVisible(): void {
		if (this.allVisibleSelected) {
			for (const item of this.pageItems) this.selected.delete(item.key);
		} else {
			for (const item of this.pageItems) this.selected.add(item.key);
		}
	}

	clearSelection(): void {
		this.selected.clear();
	}

	/** Selected items resolved against the full list (order: parents first). */
	selectedItems = $derived.by(() => {
		const kindOrder = { client: 0, application: 1, file: 2 } as const;
		return this.items
			.filter((i) => this.selected.has(i.key))
			.sort((a, b) => kindOrder[a.kind] - kindOrder[b.kind]);
	});

	allVisibleSelected = $derived(
		this.pageItems.length > 0 && this.pageItems.every((i) => this.selected.has(i.key))
	);
}
