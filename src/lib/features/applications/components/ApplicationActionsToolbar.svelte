<script lang="ts">
	import { Badge } from '$lib/shadcn/components/ui/badge';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { IconPencil, IconSparkles } from '@tabler/icons-svelte';

	interface Props {
		isEditing: boolean;
		canEdit?: boolean;
		onToggleEdit: () => void;
	}

	let { isEditing, canEdit = false, onToggleEdit }: Props = $props();
</script>

<div class="flex items-center gap-3 rounded-xl border bg-card p-3 text-card-foreground shadow-sm">
	<Badge variant="outline" class="text-xs font-semibold text-muted-foreground uppercase">
		Actions
	</Badge>

	{#if isEditing}
		<Badge variant="secondary" class="h-8 gap-1.5 px-3 text-xs font-medium">
			<IconSparkles class="size-3.5 text-primary" />
			Currently Editing
		</Badge>
	{:else}
		<Button
			variant="outline"
			size="sm"
			type="button"
			disabled={!canEdit}
			onclick={onToggleEdit}
			class="h-8 gap-2 text-xs font-medium"
		>
			<IconPencil class="size-3.5 text-muted-foreground" />
			Edit Application
		</Button>
		{#if !canEdit}
			<p class="text-xs text-muted-foreground">You don't have permission to edit applications.</p>
		{/if}
	{/if}
</div>
