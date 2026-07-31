import { goto } from '$app/navigation';
import { invalidate } from '$app/navigation';
import { page } from '$app/state';
import { SvelteURLSearchParams } from 'svelte/reactivity';
import type { AuditLog } from '$lib/features/audit-logs/types';

export class AuditLogsPageState {
	searchDraft = $state('');
	selectedLog: AuditLog | null = $state(null);
	sheetOpen = $state(false);
	refreshing = $state(false);

	private searchTimer: ReturnType<typeof setTimeout> | undefined;

	constructor(initialSearch: string) {
		this.searchDraft = initialSearch;
	}

	updateParams(updates: Record<string, string | null>): void {
		const params = new SvelteURLSearchParams(page.url.searchParams);
		for (const [key, value] of Object.entries(updates)) {
			if (value === null || value === '') params.delete(key);
			else params.set(key, value);
		}
		if (!('page' in updates)) params.delete('page');
		goto(`/audit-logs?${params.toString()}`, { keepFocus: true, noScroll: true });
	}

	queueSearch(value: string): void {
		this.searchDraft = value;
		clearTimeout(this.searchTimer);
		this.searchTimer = setTimeout(() => {
			this.updateParams({ q: this.searchDraft.trim() || null });
		}, 300);
	}

	clearFilters(): void {
		this.updateParams({
			severity: null,
			event_type: null,
			q: null,
			sort_by: null,
			sort_order: null
		});
		this.searchDraft = '';
	}

	openDetails(log: AuditLog): void {
		this.selectedLog = log;
		this.sheetOpen = true;
	}

	closeDetails(): void {
		this.sheetOpen = false;
		this.selectedLog = null;
	}

	async handleRefresh(): Promise<void> {
		this.refreshing = true;
		await invalidate('db:audit-logs');
		this.refreshing = false;
	}
}
