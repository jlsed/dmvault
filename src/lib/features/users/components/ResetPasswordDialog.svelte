<script lang="ts">
	import * as Dialog from '$lib/shadcn/components/ui/dialog';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Input } from '$lib/shadcn/components/ui/input';
	import { Spinner } from '$lib/shadcn/components/ui/spinner';
	import { enhance } from '$app/forms';
	import { toast } from 'svelte-sonner';
	import { IconAlertTriangle, IconCheck, IconCopy, IconLockPassword } from '@tabler/icons-svelte';
	import { getUserDisplayName, type AdminUser } from '../types';

	interface Props {
		open: boolean;
		user: AdminUser | null;
		onClose: () => void;
	}

	let { open = $bindable(false), user, onClose }: Props = $props();

	let submitting = $state(false);
	let errorMessage = $state<string | null>(null);
	let resetLink = $state<string | null>(null);
	let copied = $state(false);

	// Reset the wizard every time the dialog opens for a (new) target.
	$effect(() => {
		if (open) {
			errorMessage = null;
			resetLink = null;
			copied = false;
		}
	});

	function handleOpenChange(isOpen: boolean): void {
		open = isOpen;
		if (!isOpen) {
			errorMessage = null;
			resetLink = null;
			copied = false;
			onClose();
		}
	}

	async function copyLink(): Promise<void> {
		if (!resetLink) return;
		try {
			await navigator.clipboard.writeText(resetLink);
			copied = true;
			toast.success('Recovery link copied to clipboard.');
			setTimeout(() => (copied = false), 2000);
		} catch {
			toast.error('Could not copy automatically. Select and copy the link manually.');
		}
	}
</script>

<Dialog.Root {open} onOpenChange={handleOpenChange}>
	<Dialog.Content class="sm:max-w-md">
		{#if resetLink}
			<!-- Phase 2: hand the generated link to the admin -->
			<Dialog.Header>
				<Dialog.Title>Recovery link ready</Dialog.Title>
				<Dialog.Description>
					Send this link to {user ? getUserDisplayName(user) : 'the user'} through a trusted channel.
					It is single-use and time-limited.
				</Dialog.Description>
			</Dialog.Header>

			<div class="mt-4 flex flex-col gap-3">
				<div class="flex items-center gap-2">
					<Input
						readonly
						value={resetLink}
						class="font-mono text-xs"
						onclick={(e: MouseEvent) =>
							e.currentTarget instanceof HTMLInputElement && e.currentTarget.select()}
					/>
					<Button
						type="button"
						variant="outline"
						size="icon"
						onclick={copyLink}
						aria-label="Copy recovery link"
					>
						{#if copied}
							<IconCheck class="size-4 text-green-600" />
						{:else}
							<IconCopy class="size-4" />
						{/if}
					</Button>
				</div>
				<p class="text-xs text-muted-foreground">
					The link opens the password reset page. If the user enters their recovery key there,
					access to encrypted files is preserved. Otherwise, fresh keys are generated.
				</p>
			</div>

			<Dialog.Footer class="mt-4">
				<Button type="button" onclick={() => handleOpenChange(false)}>Done</Button>
			</Dialog.Footer>
		{:else}
			<!-- Phase 1: confirm generation -->
			<form
				method="POST"
				action="?/resetPassword"
				use:enhance={() => {
					submitting = true;
					errorMessage = null;
					return async ({ result }) => {
						submitting = false;
						if (result.type === 'success' && typeof result.data?.resetLink === 'string') {
							resetLink = result.data.resetLink;
						} else if (result.type === 'failure') {
							errorMessage =
								(result.data?.resetError as string | undefined) ??
								'Failed to generate the recovery link.';
						} else {
							errorMessage = 'An unexpected error occurred.';
						}
					};
				}}
			>
				<input type="hidden" name="user_id" value={user?.user_id ?? ''} />

				<Dialog.Header>
					<Dialog.Title>Reset Password</Dialog.Title>
					<Dialog.Description>
						Generate a password recovery link for
						{user ? getUserDisplayName(user) : 'this user'}
						{user?.email ? ` (${user.email})` : ''}. Their current password stops working once the
						reset is completed.
					</Dialog.Description>
				</Dialog.Header>

				<div
					class="mt-2 flex items-start gap-3 rounded-lg border border-amber-200 bg-amber-50 p-4 dark:border-amber-900 dark:bg-amber-950"
				>
					<IconAlertTriangle class="mt-0.5 size-5 shrink-0 text-amber-600 dark:text-amber-400" />
					<p class="text-sm text-amber-800 dark:text-amber-200">
						Encrypted files stay accessible only if the user confirms their recovery key during the
						reset. Without it, fresh encryption keys are generated and old files can no longer be
						decrypted. The action is recorded in the audit log.
					</p>
				</div>

				{#if errorMessage}
					<p class="mt-3 text-sm text-destructive">{errorMessage}</p>
				{/if}

				<Dialog.Footer class="mt-4">
					<Button
						type="button"
						variant="outline"
						onclick={() => handleOpenChange(false)}
						disabled={submitting}
					>
						Cancel
					</Button>
					<Button type="submit" disabled={submitting}>
						{#if submitting}
							<Spinner data-icon="inline-start" /> Generating…
						{:else}
							<IconLockPassword data-icon="inline-start" /> Generate Reset Link
						{/if}
					</Button>
				</Dialog.Footer>
			</form>
		{/if}
	</Dialog.Content>
</Dialog.Root>
