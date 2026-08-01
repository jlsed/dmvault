<script lang="ts">
	import * as Card from '$lib/shadcn/components/ui/card';
	import { Badge } from '$lib/shadcn/components/ui/badge';
	import { PieChart } from '@lucide/svelte';
	import { getInventionTypeColor, type InventionTypeCount } from '../types';

	let {
		inventionStats = []
	}: {
		inventionStats?: InventionTypeCount[];
	} = $props();

	const totalNewThisMonth = $derived(inventionStats.reduce((sum, s) => sum + s.count, 0));
	let activeHoverIndex = $state<number | null>(null);

	const enrichedStats = $derived.by(() => {
		const total = totalNewThisMonth || 1;
		return inventionStats.map((item, idx) => ({
			type: item.type_name,
			count: item.count,
			percentage: totalNewThisMonth > 0 ? Math.round((item.count / total) * 100) : 0,
			color: getInventionTypeColor(idx)
		}));
	});
</script>

<Card.Root class="transition-all duration-200 hover:shadow-md hover:border-primary/30 flex flex-col justify-between border-border/80 h-full">
	<Card.Header class="pb-3">
		<div class="flex items-center justify-between gap-2">
			<div class="flex items-center gap-2.5 min-w-0">
				<div class="size-8 rounded-lg bg-emerald-500/10 border border-emerald-500/20 flex items-center justify-center text-emerald-600 dark:text-emerald-400 shrink-0">
					<PieChart class="size-4" />
				</div>
				<div class="min-w-0">
					<Card.Title class="text-sm font-bold font-heading text-foreground truncate">
						New Applications Filed This Month
					</Card.Title>
					<p class="text-xs text-muted-foreground truncate">Breakdown by invention category</p>
				</div>
			</div>
			<Badge class="bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border-0 text-xs font-mono font-bold shrink-0">
				{totalNewThisMonth} New Applications
			</Badge>
		</div>
	</Card.Header>

	<Card.Content class="flex-1 flex flex-col justify-center pt-0 pb-3">
		{#if inventionStats.length === 0 || totalNewThisMonth === 0}
			<div class="text-center py-12 text-xs text-muted-foreground">
				No new applications filed this month.
			</div>
		{:else}
			<div class="grid grid-cols-1 md:grid-cols-12 gap-4 items-center h-full">
				<div class="md:col-span-5 relative flex items-center justify-center py-2">
					<svg class="size-44 transform -rotate-90" viewBox="0 0 120 120">
						{#each enrichedStats as stat, idx (stat.type)}
							{@const radius = 54 - idx * 9}
							{@const circumference = 2 * Math.PI * radius}
							{@const strokeDashoffset = circumference - (stat.percentage / 100) * circumference}

							<circle
								cx="60"
								cy="60"
								r={radius}
								fill="none"
								stroke="currentColor"
								stroke-width="6.5"
								class="text-muted/30"
							/>

							<circle
								cx="60"
								cy="60"
								r={radius}
								fill="none"
								stroke={stat.color}
								stroke-width="7"
								stroke-linecap="round"
								stroke-dasharray={circumference}
								stroke-dashoffset={strokeDashoffset}
								role="graphics-symbol"
								aria-label={`${stat.type}: ${stat.percentage}%`}
								class="transition-all duration-500 ease-out cursor-pointer hover:opacity-80"
								onmouseenter={() => (activeHoverIndex = idx)}
								onmouseleave={() => (activeHoverIndex = null)}
							/>
						{/each}
					</svg>

					<div class="absolute inset-0 flex flex-col items-center justify-center text-center pointer-events-none">
						{#if activeHoverIndex !== null && enrichedStats[activeHoverIndex]}
							<span class="text-2xl font-bold font-heading text-foreground">
								{enrichedStats[activeHoverIndex].percentage}%
							</span>
							<span class="text-[10px] text-muted-foreground font-semibold">
								{enrichedStats[activeHoverIndex].type}
							</span>
						{:else}
							<span class="text-2xl font-extrabold font-heading text-foreground">{totalNewThisMonth}</span>
							<span class="text-[9px] text-muted-foreground uppercase tracking-wider font-semibold">Filed This Month</span>
						{/if}
					</div>
				</div>

				<div class="md:col-span-7 space-y-1.5 text-xs">
					{#each enrichedStats as stat, idx (stat.type)}
						<div
							class={`px-3 py-2 rounded-lg border transition-all flex items-center justify-between cursor-pointer ${
								activeHoverIndex === idx ? 'bg-primary/10 border-primary/40' : 'bg-card border-border/40 hover:bg-muted/40'
							}`}
							onmouseenter={() => (activeHoverIndex = idx)}
							onmouseleave={() => (activeHoverIndex = null)}
							role="region"
							aria-label={`Invention stat for ${stat.type}`}
						>
							<div class="flex items-center gap-2.5 min-w-0">
								<span class="size-2.5 rounded-full shrink-0" style="background-color: {stat.color}"></span>
								<div class="min-w-0">
									<p class="font-semibold text-foreground truncate text-xs">{stat.type}</p>
								</div>
							</div>

							<div class="flex items-center gap-2.5 shrink-0 ml-2">
								<span class="font-mono text-muted-foreground text-[11px]">{stat.count} dockets</span>
								<span class="font-mono font-bold text-foreground w-8 text-right text-xs">{stat.percentage}%</span>
							</div>
						</div>
					{/each}
				</div>
			</div>
		{/if}
	</Card.Content>
</Card.Root>
