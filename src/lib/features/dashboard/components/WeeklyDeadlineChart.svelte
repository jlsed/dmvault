<script lang="ts">
	import * as Card from '$lib/shadcn/components/ui/card';
	import { Badge } from '$lib/shadcn/components/ui/badge';
	import { Calendar } from '@lucide/svelte';
	import type { WeeklyDeadlineDay } from '../types';

	let {
		deadlines = []
	}: {
		deadlines?: WeeklyDeadlineDay[];
	} = $props();

	let hoveredIndex = $state<number | null>(null);

	const maxCount = $derived(Math.max(...deadlines.map((d) => d.count), 1));
	const totalWeeklyDeadlines = $derived(deadlines.reduce((sum, d) => sum + d.count, 0));

	const peakDay = $derived.by(() => {
		if (deadlines.length === 0) return null;
		return [...deadlines].sort((a, b) => b.count - a.count)[0];
	});

	const todayItem = $derived(deadlines.find((d) => d.is_today));
</script>

<Card.Root class="transition-all duration-200 hover:shadow-md hover:border-primary/30 flex flex-col justify-between border-border/80 h-full">
	<Card.Header class="pb-3">
		<div class="flex items-center justify-between gap-2">
			<div class="flex items-center gap-2 min-w-0">
				<div class="size-8 rounded-lg bg-primary/10 border border-primary/20 flex items-center justify-center text-primary shrink-0">
					<Calendar class="size-4" />
				</div>
				<div class="min-w-0">
					<Card.Title class="text-sm font-bold font-heading text-foreground truncate">
						Weekly Filing Deadlines
					</Card.Title>
					<p class="text-xs text-muted-foreground truncate">Upcoming deadlines this week</p>
				</div>
			</div>
			<Badge variant="outline" class="font-mono text-xs border-primary/30 text-primary shrink-0">
				{totalWeeklyDeadlines} Due
			</Badge>
		</div>
	</Card.Header>

	<Card.Content class="space-y-4 pt-0">
		{#if deadlines.length === 0}
			<div class="text-center py-12 text-xs text-muted-foreground">
				No filing deadlines this week.
			</div>
		{:else}
			<!-- Bar Visualizer -->
			<div class="h-44 flex items-end justify-between gap-2 pt-6 pb-2 px-2 border-b border-border/40 relative">
				{#each deadlines as item, idx (item.deadline_date)}
					{@const heightPercent = (item.count / maxCount) * 100}
					<div
						class="flex-1 flex flex-col items-center gap-1.5 h-full justify-end group cursor-pointer"
						onmouseenter={() => (hoveredIndex = idx)}
						onmouseleave={() => (hoveredIndex = null)}
						role="region"
						aria-label={`Deadline stats for ${item.full_day}`}
					>
						<div
							class={`text-[10px] font-mono font-bold px-1.5 py-0.5 rounded transition-all transform ${
								hoveredIndex === idx || item.is_today
									? 'opacity-100 -translate-y-1 bg-primary text-primary-foreground shadow-xs'
									: 'opacity-0 translate-y-0 text-muted-foreground'
							}`}
						>
							{item.count}
						</div>

						<div class="w-full max-w-[32px] bg-muted/50 rounded-t-md h-full flex items-end overflow-hidden border border-border/30">
							<div
								style="height: {heightPercent}%"
								class={`w-full rounded-t-md transition-all duration-300 ${
									item.is_today
										? 'bg-gradient-to-t from-primary to-secondary shadow-md'
										: hoveredIndex === idx
											? 'bg-primary/90'
											: 'bg-primary/70'
								}`}
							></div>
						</div>

						<span class={`text-xs font-medium font-mono ${item.is_today ? 'text-primary font-bold underline underline-offset-4' : 'text-muted-foreground'}`}>
							{item.day_abbr}
						</span>
					</div>
				{/each}
			</div>

			<div class="grid grid-cols-2 gap-2 text-xs">
				<div class="flex items-center gap-2 p-2 rounded-lg border border-border/50 bg-muted/20">
					<div class="size-2 rounded-full bg-primary shrink-0"></div>
					<div class="min-w-0">
						<p class="font-medium text-foreground truncate text-xs">
							Peak: {peakDay ? peakDay.day_abbr : 'N/A'}
						</p>
						<p class="text-[10px] text-muted-foreground truncate">
							{peakDay ? `${peakDay.count} Filings` : 'No deadlines'}
						</p>
					</div>
				</div>
				<div class="flex items-center gap-2 p-2 rounded-lg border border-border/50 bg-muted/20">
					<div class="size-2 rounded-full bg-emerald-500 shrink-0"></div>
					<div class="min-w-0">
						<p class="font-medium text-foreground truncate text-xs">Today's Queue</p>
						<p class="text-[10px] text-muted-foreground truncate">
							{todayItem ? `${todayItem.count} Filings` : '0 Filings'}
						</p>
					</div>
				</div>
			</div>
		{/if}
	</Card.Content>
</Card.Root>
