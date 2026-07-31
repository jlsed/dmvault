<script lang="ts">
	import * as Popover from '$lib/shadcn/components/ui/popover';
	import * as Select from '$lib/shadcn/components/ui/select';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Label } from '$lib/shadcn/components/ui/label';
	import { IconFilter } from '@tabler/icons-svelte';

	interface Props {
		severity: string;
		eventType: string;
		activeCount: number;
		onSeverityChange: (value: string) => void;
		onEventTypeChange: (value: string) => void;
		onClear: () => void;
	}

	let { severity, eventType, activeCount, onSeverityChange, onEventTypeChange, onClear }: Props =
		$props();

	const severityLabel = $derived(severity === 'all' || !severity ? 'All Severities' : severity);
	const eventTypeLabel = $derived(eventType === 'all' || !eventType ? 'All Categories' : eventType);

	const SEVERITIES = ['notice', 'warning', 'danger', 'neutral'] as const;
</script>

<Popover.Root>
	<Popover.Trigger>
		{#snippet child({ props })}
			<Button {...props} variant="outline" class="relative">
				<IconFilter data-icon="inline-start" /> Filters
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
				<h4 class="text-sm font-semibold">Filter Audit Logs</h4>
				{#if activeCount > 0}
					<Button
						variant="ghost"
						size="sm"
						class="h-auto p-0 text-xs text-muted-foreground hover:text-foreground"
						onclick={onClear}
					>
						Clear all
					</Button>
				{/if}
			</div>

			<div class="flex flex-col gap-2">
				<Label for="severity-filter" class="text-xs text-muted-foreground">Severity</Label>
				<Select.Root
					type="single"
					value={severity || 'all'}
					onValueChange={(v: string) => onSeverityChange(v)}
				>
					<Select.Trigger id="severity-filter" class="w-full">{severityLabel}</Select.Trigger>
					<Select.Content>
						<Select.Group>
							<Select.Item value="all" label="All Severities" />
							{#each SEVERITIES as s (s)}
								<Select.Item value={s} label={s} />
							{/each}
						</Select.Group>
					</Select.Content>
				</Select.Root>
			</div>
		</div>
	</Popover.Content>
</Popover.Root>
