<script lang="ts">
	import * as Dialog from '$lib/shadcn/components/ui/dialog';
	import * as Select from '$lib/shadcn/components/ui/select';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Input } from '$lib/shadcn/components/ui/input';
	import { Label } from '$lib/shadcn/components/ui/label';
	import { Textarea } from '$lib/shadcn/components/ui/textarea';
	import { formatCurrency } from '$lib/utils/formatter';
	import { EWT_RATES, PAYMENT_METHODS, computeEwtAmount, type PaymentMethod } from '../payments';

	/** Everything the parent needs to persist a payment (proof file included). */
	export interface PaymentFormValues {
		amount: number;
		official_receipt_number: string;
		payment_date: string;
		payment_method: PaymentMethod;
		ewt_rate: number | null;
		notes: string;
		proofFile: File | null;
	}

	interface Props {
		open: boolean;
		invoiceNumber: string | null;
		balance: number;
		submitting: boolean;
		onSubmit: (values: PaymentFormValues) => void;
	}

	let { open = $bindable(false), invoiceNumber, balance, submitting, onSubmit }: Props = $props();

	let amount = $state(0);
	let officialReceiptNumber = $state('');
	let paymentDate = $state('');
	let method = $state<PaymentMethod>('Cash');
	let ewtRate = $state('0');
	let notes = $state('');
	let proofFile = $state<File | null>(null);
	let fileInputEl = $state<HTMLInputElement | null>(null);

	const ewtAmount = $derived(computeEwtAmount(amount, Number(ewtRate)));

	// (Re)seed the form every time the dialog opens - stale values from a
	// previous payment must never leak into the next one.
	$effect(() => {
		if (open) {
			amount = balance > 0 ? balance : 0;
			officialReceiptNumber = '';
			paymentDate = new Date().toISOString().split('T')[0];
			method = 'Cash';
			ewtRate = '0';
			notes = '';
			proofFile = null;
			if (fileInputEl) fileInputEl.value = '';
		}
	});

	function handleSubmit() {
		onSubmit({
			amount,
			official_receipt_number: officialReceiptNumber,
			payment_date: paymentDate,
			payment_method: method,
			ewt_rate: Number(ewtRate) || null,
			notes,
			proofFile
		});
	}
</script>

<Dialog.Root bind:open>
	<Dialog.Content class="sm:max-w-md">
		<Dialog.Header>
			<Dialog.Title>Record Payment</Dialog.Title>
			<Dialog.Description>
				Record a payment against invoice {invoiceNumber ?? ''}. Balance: {formatCurrency(balance)}
			</Dialog.Description>
		</Dialog.Header>

		<div class="space-y-4 py-4">
			<div class="space-y-1.5">
				<Label for="payment-amount">Amount (₱)</Label>
				<Input id="payment-amount" type="number" min="0" step="0.01" bind:value={amount} />
			</div>

			<div class="space-y-1.5">
				<Label for="payment-date">Payment Date</Label>
				<Input id="payment-date" type="date" bind:value={paymentDate} />
			</div>

			<div class="space-y-1.5">
				<Label for="official-receipt-number"
					>Receipt # <span class="text-muted-foreground">(Optional)</span></Label
				>
				<Input
					id="official-receipt-number"
					placeholder="e.g. the official receipt or portal reference number"
					maxlength={100}
					bind:value={officialReceiptNumber}
				/>
				<p class="text-xs text-muted-foreground">
					The actual receipt number issued for this payment. When set, it is shown across the app
					instead of the system-generated ID.
				</p>
			</div>

			<div class="space-y-1.5">
				<Label for="payment-method">Payment Method</Label>
				<Select.Root type="single" bind:value={method}>
					<Select.Trigger id="payment-method" class="w-full">{method}</Select.Trigger>
					<Select.Content>
						{#each PAYMENT_METHODS as option (option)}
							<Select.Item value={option}>{option}</Select.Item>
						{/each}
					</Select.Content>
				</Select.Root>
			</div>

			<div class="space-y-1.5">
				<Label for="ewt-rate">Withholding Tax (EWT)</Label>
				<Select.Root type="single" bind:value={ewtRate}>
					<Select.Trigger id="ewt-rate" class="w-full">
						{EWT_RATES.find((r) => r.value === Number(ewtRate))?.label ?? 'None'}
					</Select.Trigger>
					<Select.Content>
						{#each EWT_RATES as rate (rate.value)}
							<Select.Item value={String(rate.value)}>{rate.label}</Select.Item>
						{/each}
					</Select.Content>
				</Select.Root>
				{#if ewtAmount > 0}
					<p class="text-xs text-amber-600 dark:text-amber-400">
						EWT Amount: {formatCurrency(ewtAmount)}
					</p>
				{/if}
			</div>

			<div class="space-y-1.5">
				<Label for="payment-notes">Notes (Optional)</Label>
				<Textarea id="payment-notes" rows={2} bind:value={notes} />
			</div>

			<div class="space-y-1.5">
				<Label for="payment-proof">Proof of Transaction (Optional)</Label>
				<Input
					id="payment-proof"
					type="file"
					accept="image/*"
					bind:ref={fileInputEl}
					onchange={(e) => {
						proofFile = e.currentTarget.files?.[0] ?? null;
					}}
				/>
			</div>
		</div>

		<Dialog.Footer>
			<Button variant="outline" onclick={() => (open = false)} disabled={submitting}>Cancel</Button>
			<Button onclick={handleSubmit} disabled={submitting || amount <= 0}>
				{submitting ? 'Recording…' : 'Record Payment'}
			</Button>
		</Dialog.Footer>
	</Dialog.Content>
</Dialog.Root>
