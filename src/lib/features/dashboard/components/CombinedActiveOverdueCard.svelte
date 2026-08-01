<script lang="ts">
	import * as Card from '$lib/shadcn/components/ui/card';
	import { Badge } from '$lib/shadcn/components/ui/badge';
	import { Button } from '$lib/shadcn/components/ui/button';
	import {
		FileText,
		AlertOctagon,
		Search,
		Eye,
		CheckCircle2
	} from '@lucide/svelte';
	import { formatDueDate, type DashboardCase } from '../types';

	let {
		applications = [],
		onSelectApplication
	}: {
		applications: DashboardCase[];
		onSelectApplication: (app: DashboardCase) => void;
	} = $props();

	let activeTab = $state<'active' | 'overdue'>('overdue');
	let filterText = $state('');

	const activeApps = $derived(applications.filter((a) => !a.is_overdue));
	const overdueApps = $derived(applications.filter((a) => a.is_overdue));

	const displayedApps = $derived(
		(activeTab === 'active' ? activeApps : overdueApps).filter(
			(a) =>
				(a.application_number ?? '').toLowerCase().includes(filterText.toLowerCase()) ||
				a.title.toLowerCase().includes(filterText.toLowerCase()) ||
				a.client_name.toLowerCase().includes(filterText.toLowerCase())
		)
	);
</script>

<Card.Root
	class={`transition-all duration-200 hover:shadow-md flex flex-col justify-between border-border/80 h-full ${
		activeTab === 'overdue' ? 'border-rose-500/40 bg-gradient-to-br from-card via-card to-rose-500/5' : ''
	}`}
>
	<Card.Header class="pb-3">
		<div class="flex flex-col sm:flex-row sm:items-center justify-between gap-3 border-b border-border/40 pb-3">
			<div class="flex items-center gap-2.5">
				<div
					class={`size-9 rounded-lg border flex items-center justify-center transition-colors ${
						activeTab === 'overdue'
							? 'bg-rose-500/15 border-rose-500/30 text-rose-600 dark:text-rose-400'
							: 'bg-primary/10 border-primary/20 text-primary'
					}`}
				>
					{#if activeTab === 'overdue'}
						<AlertOctagon class="size-5 animate-pulse" />
					{:else}
						<FileText class="size-5" />
					{/if}
				</div>

				<div>
					<div class="flex items-center gap-2">
						<Card.Title class="text-base font-semibold font-heading text-foreground">
							{activeTab === 'active' ? 'Active Cases Docket' : 'Overdue Application Cases'}
						</Card.Title>
						<Badge
							class={activeTab === 'overdue'
								? 'bg-rose-500/20 text-rose-700 dark:text-rose-300 border-0 text-[10px] font-bold'
								: 'bg-primary/15 text-primary border-0 text-[10px]'}
						>
							{activeTab === 'active' ? `${activeApps.length} Active Cases` : `${overdueApps.length} Urgent Alerts`}
						</Badge>
					</div>
					<p class="text-xs text-muted-foreground">
						{activeTab === 'active'
							? 'Live tracking of active cases and dockets in progress'
							: 'Urgent operational warnings for filings past application deadlines'}
					</p>
				</div>
			</div>

			<div class="flex items-center p-1 rounded-lg bg-muted/60 border border-border/60 gap-1 shrink-0 self-start sm:self-auto">
				<button
					type="button"
					onclick={() => {
						activeTab = 'overdue';
						filterText = '';
					}}
					class={`px-3 py-1.5 rounded-md text-xs font-semibold transition-all cursor-pointer flex items-center gap-1.5 ${
						activeTab === 'overdue'
							? 'bg-rose-500/20 text-rose-600 dark:text-rose-400 shadow-xs border border-rose-500/40'
							: 'text-muted-foreground hover:text-rose-600 dark:hover:text-rose-400'
					}`}
				>
					<AlertOctagon class="size-3.5" />
					Overdue Cases ({overdueApps.length})
				</button>

				<button
					type="button"
					onclick={() => {
						activeTab = 'active';
						filterText = '';
					}}
					class={`px-3 py-1.5 rounded-md text-xs font-semibold transition-all cursor-pointer flex items-center gap-1.5 ${
						activeTab === 'active'
							? 'bg-card text-foreground shadow-xs border border-border/50'
							: 'text-muted-foreground hover:text-foreground'
					}`}
				>
					<FileText class="size-3.5 text-primary" />
					Active Cases ({activeApps.length})
				</button>
			</div>
		</div>

		<div class="pt-2 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
			<div class="relative flex-1">
				<Search class="absolute left-2.5 top-1/2 -translate-y-1/2 size-3.5 text-muted-foreground" />
				<input
					type="text"
					placeholder={activeTab === 'active' ? 'Filter active cases or clients...' : 'Filter urgent overdue cases...'}
					bind:value={filterText}
					class="w-full pl-8 pr-3 py-1.5 text-xs bg-muted/40 border border-border/60 rounded-md text-foreground placeholder:text-muted-foreground focus:outline-none focus:ring-1 focus:ring-primary focus:border-primary transition-all"
				/>
			</div>

			<span class="text-xs text-muted-foreground font-mono shrink-0">
				Showing {displayedApps.length} {displayedApps.length === 1 ? 'case' : 'cases'}
			</span>
		</div>
	</Card.Header>

	<Card.Content class="pt-0 space-y-2">
		<div class="max-h-56 overflow-y-auto pr-1 space-y-2 custom-scrollbar">
			{#if displayedApps.length === 0}
				<div class="text-center py-8 text-xs text-muted-foreground">
					{#if activeTab === 'overdue'}
						<p class="text-emerald-600 dark:text-emerald-400 font-semibold flex items-center justify-center gap-1.5">
							<CheckCircle2 class="size-4" />
							No overdue cases matching filter criteria!
						</p>
					{:else}
						No matching active cases found.
					{/if}
				</div>
			{:else}
				{#each displayedApps as app (app.application_id)}
					<div
						class={`p-2.5 rounded-lg border transition-all flex flex-col sm:flex-row sm:items-center justify-between gap-2 group ${
							app.is_overdue
								? 'border-rose-500/30 bg-rose-500/5 hover:bg-rose-500/10'
								: 'border-border/50 bg-card hover:bg-muted/50 hover:border-primary/30'
						}`}
					>
						<div class="flex items-center gap-3 min-w-0">
							<div class="min-w-0">
								<p class="truncate text-xs font-semibold text-foreground max-w-xs sm:max-w-md">
									{app.title}
								</p>
								<p class="text-[11px] text-muted-foreground flex items-center gap-2">
									<span>{app.client_name}</span>
									<span>•</span>
									<span class="font-medium text-foreground">{app.type_name}</span>
									<span>•</span>
									<span>Team: {app.team_assigned}</span>
								</p>
							</div>
						</div>

						<div class="flex items-center justify-between sm:justify-end gap-3 shrink-0 pt-1 sm:pt-0">
							<div class="text-right">
								<span
									class={`text-[11px] font-mono font-medium block ${
										app.is_overdue ? 'text-rose-600 dark:text-rose-400 font-bold' : 'text-muted-foreground'
									}`}
								>
									{app.is_overdue ? `Overdue: ${formatDueDate(app.deadline)}` : `Due: ${formatDueDate(app.deadline)}`}
								</span>
							</div>

							<Button
								size="sm"
								variant={app.is_overdue ? 'destructive' : 'outline'}
								onclick={() => onSelectApplication(app)}
								class="h-7 px-2.5 text-[11px] gap-1 shadow-xs"
							>
								<Eye class="size-3" />
								Inspect
							</Button>
						</div>
					</div>
				{/each}
			{/if}
		</div>
	</Card.Content>
</Card.Root>

<style>
	.custom-scrollbar::-webkit-scrollbar {
		width: 4px;
	}
	.custom-scrollbar::-webkit-scrollbar-track {
		background: transparent;
	}
	.custom-scrollbar::-webkit-scrollbar-thumb {
		background: rgba(150, 150, 150, 0.3);
		border-radius: 4px;
	}
</style>
