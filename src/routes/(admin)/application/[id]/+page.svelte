<script lang="ts">
	import type { PageProps } from './$types';
	import { untrack } from 'svelte';
	import { enhance } from '$app/forms';
	import { invalidate } from '$app/navigation';
	import { page } from '$app/state';
	import { toast } from 'svelte-sonner';
	import { Badge } from '$lib/shadcn/components/ui/badge';
	import { Button } from '$lib/shadcn/components/ui/button';
	import * as Tooltip from '$lib/shadcn/components/ui/tooltip';
	import { IconArrowLeft } from '@tabler/icons-svelte';
	import ApplicationDetailSections from '$lib/features/applications/components/ApplicationDetailSections.svelte';
	import ApplicationActionPanel from '$lib/features/applications/components/ApplicationActionPanel.svelte';
	import ReviewChangesDialog from '$lib/features/applications/components/ReviewChangesDialog.svelte';
	import StatusBadge from '$lib/features/applications/components/StatusBadge.svelte';
	import ApplicationFiles from '$lib/features/files/components/ApplicationFiles.svelte';

	import { getClientName } from '$lib/features/applications/utils';
	import { hasPermission } from '$lib/constants/permissions';
	import { ApplicationDetailState } from './page.svelte.js';

	let { data }: PageProps = $props();

	const app = $derived(data.application);
	const clientName = $derived(getClientName(app));
	const canEdit = $derived(hasPermission(page.data.permissions ?? [], 'applications.edit'));
	const canReassignTeam = $derived(page.data.profile?.role === 'System Admin');

	const state = new ApplicationDetailState(
		untrack(() => data.application),
		untrack(() => ({
			inventionTypes: data.inventionTypes,
			protectionStatuses: data.protectionStatuses,
			officeActions: data.officeActions
		})),
		untrack(() => page.url.searchParams.get('edit') === 'true' && canEdit)
	);

	// Re-sync the edit snapshot whenever the record refreshes outside edit mode
	// (e.g. after a successful save + invalidation).
	$effect(() => {
		const current = app;
		untrack(() => {
			if (!state.isEditing) state.syncFrom(current);
		});
	});

	// Plain let - bind:this needs no rune (and $state would clash with `state`)
	let saveForm: HTMLFormElement | undefined;

	/** Arms the one-shot submit gate and posts the save form. */
	function confirmSave(): void {
		state.confirmingSave = true;
		saveForm?.requestSubmit();
	}

	function preventImplicitSubmit(event: KeyboardEvent): void {
		if (
			event.key === 'Enter' &&
			event.target instanceof HTMLInputElement &&
			saveForm?.contains(event.target)
		) {
			event.preventDefault();
		}
	}
</script>

<svelte:window onkeydown={preventImplicitSubmit} />

<div class="mx-auto w-full max-w-7xl space-y-6">
	<!-- Header -->
	<div class="flex items-center gap-3">
		<Button variant="outline" size="icon" aria-label="Go back" onclick={() => history.back()}>
			<IconArrowLeft />
		</Button>
		<div class="min-w-0 flex-1">
			<div class="flex flex-wrap items-center gap-2.5">
				<h1 class="min-w-0 truncate text-lg font-semibold">{app.title_of_invention}</h1>
				<StatusBadge status={app.status} />
				{#if state.isEditing}
					<Badge variant="secondary" class="text-xs">Editing</Badge>
				{/if}
			</div>
			<div class="mt-0.5 flex items-center gap-2">
				<span class="text-sm text-muted-foreground">{clientName}</span>
				<span class="text-muted-foreground/40">·</span>
				{#if app.application_number}
					<Badge variant="outline" class="font-mono text-xs">{app.application_number}</Badge>
				{:else}
					<Tooltip.Root>
						<Tooltip.Trigger>
							{#snippet child({ props })}
								<span
									{...props}
									class="cursor-help text-xs text-muted-foreground italic underline decoration-muted-foreground/50 decoration-dotted"
								>
									No Application Number
								</span>
							{/snippet}
						</Tooltip.Trigger>
						<Tooltip.Content
							side="bottom"
							class="border bg-popover p-2 text-xs text-popover-foreground shadow-md"
						>
							<p>Check the IPOPHL for application update</p>
						</Tooltip.Content>
					</Tooltip.Root>
				{/if}
			</div>
		</div>
	</div>

	<form
		method="POST"
		action="?/saveApplication"
		bind:this={saveForm}
		use:enhance={({ formData, cancel }) => {
			// Hard gate: only the review dialog's Confirm arms this flag
			if (!state.confirmingSave) {
				cancel();
				return;
			}
			state.confirmingSave = false;
			formData.set('payload', JSON.stringify(state.buildPayload()));
			state.saving = true;
			return async ({ result }) => {
				state.saving = false;
				state.reviewOpen = false;
				if (result.type === 'success') {
					state.isEditing = false;
					if ((result.data as { changed?: boolean } | undefined)?.changed === false) {
						toast.info('No changes to save.');
					} else {
						toast.success('Application updated successfully.');
					}
					await invalidate('db:application-detail');
				} else if (result.type === 'failure') {
					toast.error((result.data?.saveError as string | undefined) ?? 'Failed to save changes.');
				} else {
					toast.error('An unexpected error occurred while saving.');
				}
			};
		}}
	>
		<input type="hidden" name="application_id" value={app.application_id} />

		<!-- Main layout: content + action panel -->
		<div class="flex flex-col gap-6 lg:flex-row lg:items-start">
			<div class="min-w-0 flex-1">
				<div class="rounded-lg border bg-background p-6">
					<ApplicationDetailSections
						{app}
						isEditing={state.isEditing}
						inventionTypes={data.inventionTypes}
						protectionStatuses={data.protectionStatuses}
						officeActions={data.officeActions}
						teamRoles={data.teamRoles}
						{canReassignTeam}
						bind:editData={state.editData}
					/>
				</div>
			</div>

			<ApplicationActionPanel
				isEditing={state.isEditing}
				saving={state.saving}
				{canEdit}
				hasChanges={state.hasChanges}
				ontoggleedit={() => (state.isEditing ? state.cancelEditing() : state.startEditing(app))}
				onreview={() => {
					if (state.hasChanges) state.reviewOpen = true;
				}}
			/>
		</div>
	</form>

	<!-- Zero-knowledge files section (own forms - must stay outside the save form) -->
	{#if hasPermission(page.data.permissions ?? [], 'files.view')}
		<ApplicationFiles
			applicationId={app.application_id}
			files={data.files}
			deks={data.myFileDeks}
		/>
	{/if}
</div>

<ReviewChangesDialog
	bind:open={state.reviewOpen}
	changes={state.changes ?? {}}
	saving={state.saving}
	onconfirm={confirmSave}
/>
