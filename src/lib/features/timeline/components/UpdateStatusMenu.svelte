<script lang="ts">
	import { enhance } from '$app/forms';
	import * as Popover from '$lib/shadcn/components/ui/popover';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { APPLICATION_STATUS, type ApplicationStatus } from '$lib/features/applications/types';
	import { getStatusHsl } from '$lib/features/applications/status-styles';
	import { IconArrowsSort, IconCheck } from '@tabler/icons-svelte';
	import { timelineEnhance } from '../form';

	interface Props {
		applicationId: string;
		status: ApplicationStatus;
	}

	let { applicationId, status }: Props = $props();

	let open = $state(false);
</script>

<Popover.Root bind:open>
	<Popover.Trigger>
		{#snippet child({ props })}
			<Button {...props} variant="outline" size="sm" class="h-7 gap-1.5 text-xs">
				<IconArrowsSort class="size-3.5" /> Update Status
			</Button>
		{/snippet}
	</Popover.Trigger>
	<Popover.Content class="w-56 p-1.5" align="start">
		<form
			method="POST"
			action="?/updateStatus"
			use:enhance={timelineEnhance({
				onSuccess: () => {
					open = false;
				}
			})}
			class="flex flex-col"
		>
			<input type="hidden" name="application_id" value={applicationId} />
			{#each APPLICATION_STATUS as option (option)}
				{@const hsl = getStatusHsl(option)}
				<button
					type="submit"
					name="status"
					value={option}
					class="flex items-center justify-between rounded-md px-2.5 py-1.5 text-left text-xs font-medium transition-colors not-disabled:hover:bg-accent disabled:cursor-default disabled:opacity-50"
					disabled={option === status}
				>
					<span class="flex items-center gap-2">
						<span class="size-2 shrink-0 rounded-full" style="background-color: hsl({hsl})"></span>
						{option}
					</span>
					{#if option === status}
						<IconCheck class="size-3.5 text-primary" />
					{/if}
				</button>
			{/each}
		</form>
	</Popover.Content>
</Popover.Root>
