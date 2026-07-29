<script lang="ts">
	import { IconBuilding, IconUser } from '@tabler/icons-svelte';

	interface Props {
		isIndividual: boolean;
	}

	let { isIndividual }: Props = $props();
</script>

{#if isIndividual}
	<span
		class="inline-flex items-center gap-1.5 rounded-full border border-border bg-muted/60 px-2.5 py-0.5 text-xs font-medium text-foreground"
	>
		<IconUser class="size-3.5 text-muted-foreground" />
		Individual
	</span>
{:else}
	<span
		class="inline-flex items-center gap-1.5 rounded-full border border-border bg-muted/60 px-2.5 py-0.5 text-xs font-medium text-foreground"
	>
		<IconBuilding class="size-3.5 text-muted-foreground" />
		Company
	</span>
{/if}
