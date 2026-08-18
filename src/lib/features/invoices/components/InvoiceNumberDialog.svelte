<script lang="ts">
	import * as Dialog from '$lib/shadcn/components/ui/dialog';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Input } from '$lib/shadcn/components/ui/input';
	import { Label } from '$lib/shadcn/components/ui/label';
	import { enhance } from '$app/forms';
	import { invalidate } from '$app/navigation';
	import { toast } from 'svelte-sonner';
	import type { Invoice } from '../types';

	interface Props {
		open: boolean;
		invoice: Invoice;
	}

	let { open = $bindable(false), invoice }: Props = $props();

	let officialNumber = $state('');
	let submitting = $state(false);

	// (Re)seed from the current record every time the dialog opens.
	$effect(() => {
		if (open) officialNumber = invoice.official_invoice_number ?? '';
	});
</script>

<Dialog.Root bind:open>
	<Dialog.Content class="sm:max-w-md">
		<Dialog.Header>
			<Dialog.Title>Edit Invoice #</Dialog.Title>
			<Dialog.Description>
				The actual invoice number issued to the client (BIR invoice or payment portal). It is shown
				across the app instead of the system-generated ID
				<span class="font-mono">{invoice.invoice_number}</span>. Leave blank to clear it.
			</Dialog.Description>
		</Dialog.Header>

		<form
			method="POST"
			action="?/updateInvoiceNumber"
			use:enhance={() => {
				submitting = true;
				return async ({ result }) => {
					submitting = false;
					if (result.type === 'failure') {
						toast.error((result.data as { message?: string })?.message ?? 'Failed to save.');
						return;
					}
					toast.success('Invoice number saved.');
					open = false;
					await invalidate('db:invoice-detail');
				};
			}}
		>
			<input type="hidden" name="invoice_id" value={invoice.invoice_id} />

			<div class="space-y-1.5 py-4">
				<Label for="edit-official-invoice-number">Invoice #</Label>
				<Input
					id="edit-official-invoice-number"
					name="official_invoice_number"
					placeholder="e.g. the number on the issued BIR invoice or payment portal"
					maxlength={100}
					bind:value={officialNumber}
				/>
			</div>

			<Dialog.Footer>
				<Button
					variant="outline"
					type="button"
					onclick={() => (open = false)}
					disabled={submitting}
				>
					Cancel
				</Button>
				<Button type="submit" disabled={submitting}>
					{submitting ? 'Saving…' : 'Save Invoice #'}
				</Button>
			</Dialog.Footer>
		</form>
	</Dialog.Content>
</Dialog.Root>
