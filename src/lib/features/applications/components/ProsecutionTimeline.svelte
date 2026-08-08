<script lang="ts">
	import { onMount } from 'svelte';
	import * as Tooltip from '$lib/shadcn/components/ui/tooltip';
	import DeadlineBadge from './DeadlineBadge.svelte';
	import { formatDate } from '$lib/utils/formatter';
	import { buildProsecutionMilestones, getUpcomingTasks } from '../prosecution';
	import { todayLocalISO } from '$lib/features/timeline/helpers';
	import type { IpApplication } from '../types';
	import type { ApplicationTask } from '$lib/features/timeline/types';
	import {
		IconAlertTriangle,
		IconCalendarTime,
		IconCheck,
		IconClock,
		IconTimeline
	} from '@tabler/icons-svelte';

	interface Props {
		app: IpApplication;
		tasks: ApplicationTask[];
	}

	let { app, tasks }: Props = $props();

	// Date-granular math; a 60s tick keeps overdue/current accurate overnight.
	let today = $state(todayLocalISO());
	onMount(() => {
		const id = setInterval(() => (today = todayLocalISO()), 60_000);
		return () => clearInterval(id);
	});

	const milestones = $derived(buildProsecutionMilestones(app, today));
	const upcoming = $derived(getUpcomingTasks(tasks, today));

	/** Visual tone of a milestone dot + label per state. */
	function dotClass(state: (typeof milestones)[number]['state']): string {
		switch (state) {
			case 'done':
				return 'border-emerald-500/50 bg-emerald-500/10 text-emerald-600 dark:text-emerald-400';
			case 'current':
				return 'border-amber-500/50 bg-amber-500/10 text-amber-600 dark:text-amber-400';
			case 'overdue':
				return 'border-destructive/50 bg-destructive/10 text-destructive';
			case 'upcoming':
				return 'border-border bg-muted/40 text-muted-foreground/50';
		}
	}

	function taskChipClass(urgency: (typeof upcoming)[number]['urgency']): string {
		switch (urgency) {
			case 'overdue':
				return 'border-destructive/40 bg-destructive/10 text-destructive';
			case 'today':
			case 'soon':
				return 'border-amber-500/40 bg-amber-500/10 text-amber-600 dark:text-amber-400';
			default:
				return 'border-border/70 bg-muted/40 text-muted-foreground';
		}
	}
</script>

<section class="rounded-xl border bg-card text-card-foreground shadow-sm">
	<div class="flex items-center gap-2 border-b px-5 py-3.5">
		<IconTimeline class="size-4 text-muted-foreground" />
		<h2 class="text-sm font-semibold">Prosecution Timeline</h2>
		<span class="text-xs text-muted-foreground">Lifecycle from filing to grant</span>
	</div>

	<!-- Milestone track (horizontally scrollable on narrow screens) -->
	<div class="overflow-x-auto px-5 pt-5 pb-4">
		<div class="flex min-w-max items-start">
			{#each milestones as milestone, i (milestone.id)}
				<Tooltip.Root>
					<Tooltip.Trigger>
						{#snippet child({ props })}
							<button
								type="button"
								{...props}
								class="group flex w-24 shrink-0 cursor-help flex-col items-center gap-1.5 text-center sm:w-28"
							>
								<span
									class="flex size-7 items-center justify-center rounded-full border-2 transition-colors {dotClass(
										milestone.state
									)}"
								>
									{#if milestone.state === 'done'}
										<IconCheck class="size-4" />
									{:else if milestone.state === 'overdue'}
										<IconAlertTriangle class="size-4" />
									{:else if milestone.state === 'current'}
										<IconClock class="size-4" />
									{/if}
								</span>
								<span
									class="text-xs leading-tight font-medium {milestone.state === 'upcoming'
										? 'text-muted-foreground/60'
										: 'text-foreground'}"
								>
									{milestone.label}
								</span>
								<span class="text-[10px] text-muted-foreground">
									{milestone.date ? formatDate(milestone.date) : 'Not set'}
								</span>
								{#if milestone.isDeadline}
									<DeadlineBadge deadline={app.deadline} status={app.status} />
								{/if}
							</button>
						{/snippet}
					</Tooltip.Trigger>
					<Tooltip.Content side="bottom">
						<p class="text-xs font-semibold">{milestone.label}</p>
						<p class="text-xs text-muted-foreground">
							{milestone.date ? formatDate(milestone.date) : 'Not recorded yet'}
						</p>
						{#if milestone.detail}
							<p class="mt-0.5 text-xs">{milestone.detail}</p>
						{/if}
					</Tooltip.Content>
				</Tooltip.Root>

				{#if i < milestones.length - 1}
					<div
						class="mx-1 mt-[13px] h-0.5 w-8 shrink-0 rounded-full transition-colors sm:w-12 {milestones[
							i
						].state === 'done' && milestones[i + 1].state === 'done'
							? 'bg-emerald-500/60'
							: 'bg-border'}"
					></div>
				{/if}
			{/each}
		</div>
	</div>

	<!-- Upcoming task deadlines -->
	<div class="border-t px-5 py-3">
		{#if upcoming.length > 0}
			<div class="flex flex-wrap items-center gap-2">
				<span class="inline-flex items-center gap-1.5 text-xs font-medium text-muted-foreground">
					<IconCalendarTime class="size-3.5" />
					Upcoming:
				</span>
				{#each upcoming as { task, urgency } (task.task_id)}
					<span
						class="inline-flex max-w-64 items-center gap-1.5 rounded-full border px-2.5 py-1 text-xs font-medium {taskChipClass(
							urgency
						)}"
						title={task.title}
					>
						<span class="truncate">{task.title}</span>
						<span class="shrink-0 opacity-80">· {formatDate(task.due_date)}</span>
					</span>
				{/each}
			</div>
		{:else}
			<p class="text-xs text-muted-foreground">No upcoming task deadlines.</p>
		{/if}
	</div>
</section>
