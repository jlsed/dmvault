<script lang="ts">
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Separator } from '$lib/shadcn/components/ui/separator';
	import { Spinner } from '$lib/shadcn/components/ui/spinner';
	import { IconDeviceFloppy, IconPencil, IconX } from '@tabler/icons-svelte';

	interface Props {
		isEditing: boolean;
		saving?: boolean;
		canEdit?: boolean;
		/** False when the form is pristine - nothing to review or save. */
		hasChanges?: boolean;
		ontoggleedit: () => void;
		/** Opens the review-changes dialog (actual submit happens on confirm). */
		onreview: () => void;
	}

	let {
		isEditing,
		saving = false,
		canEdit = true,
		hasChanges = false,
		ontoggleedit,
		onreview
	}: Props = $props();
</script>

<aside
	class="h-fit rounded-lg border bg-background lg:sticky lg:top-[calc(4rem+1.5rem)] lg:w-72 lg:shrink-0"
>
	<div class="px-5 py-4">
		<h3 class="text-sm font-semibold">Actions</h3>
	</div>
	<Separator />
	<div class="flex flex-col gap-2 p-4">
		{#if isEditing}
			<Button
				variant="default"
				size="sm"
				class="w-full"
				onclick={onreview}
				disabled={saving || !hasChanges}
			>
				{#if saving}
					<Spinner data-icon="inline-start" />
					Saving…
				{:else}
					<IconDeviceFloppy data-icon="inline-start" />
					Review & Save
				{/if}
			</Button>
			<Button variant="outline" size="sm" class="w-full" onclick={ontoggleedit} disabled={saving}>
				<IconX data-icon="inline-start" />
				Cancel
			</Button>
			{#if !hasChanges && !saving}
				<p class="px-1 text-xs text-muted-foreground">No changes to save yet.</p>
			{/if}
		{:else}
			<Button variant="outline" size="sm" class="w-full" onclick={ontoggleedit} disabled={!canEdit}>
				<IconPencil data-icon="inline-start" />
				Edit Application
			</Button>
			{#if !canEdit}
				<p class="px-1 text-xs text-muted-foreground">
					You don't have permission to edit applications.
				</p>
			{/if}
		{/if}
	</div>
</aside>
