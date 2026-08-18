import { describe, expect, it } from 'vitest';
import { computeEwtAmount, isProofPathForInvoice, RecordPaymentSchema } from './payments';
import {
	getAgingAlertDays,
	getInvoiceDisplayNumber,
	getReceiptDisplayNumber,
	type Invoice
} from './types';

const INVOICE_ID = '11111111-1111-4111-8111-111111111111';
const OTHER_ID = '22222222-2222-4222-8222-222222222222';

const VALID_PAYLOAD = {
	invoice_id: INVOICE_ID,
	amount: 11200,
	payment_date: '2026-08-03',
	payment_method: 'Bank Transfer',
	ewt_rate: 0.02,
	ewt_amount: 224,
	notes: 'BDO deposit',
	proof_image_path: `${INVOICE_ID}/33333333-3333-4333-8333-333333333333.jpg`
};

// ─── RecordPaymentSchema ─────────────────────────────────────────────────────

describe('RecordPaymentSchema', () => {
	it('accepts a valid payload', () => {
		const result = RecordPaymentSchema.safeParse(VALID_PAYLOAD);
		expect(result.success).toBe(true);
	});

	it('defaults notes and proof path when omitted', () => {
		const rest: Record<string, unknown> = { ...VALID_PAYLOAD };
		delete rest.proof_image_path;
		delete rest.notes;
		const result = RecordPaymentSchema.safeParse(rest);
		expect(result.success).toBe(true);
		if (result.success) {
			expect(result.data.notes).toBe('');
			expect(result.data.proof_image_path).toBeNull();
		}
	});

	it('rejects a zero or negative amount', () => {
		expect(RecordPaymentSchema.safeParse({ ...VALID_PAYLOAD, amount: 0 }).success).toBe(false);
		expect(RecordPaymentSchema.safeParse({ ...VALID_PAYLOAD, amount: -5 }).success).toBe(false);
	});

	it('rejects unknown payment methods and EWT rates', () => {
		expect(
			RecordPaymentSchema.safeParse({ ...VALID_PAYLOAD, payment_method: 'Crypto' }).success
		).toBe(false);
		expect(RecordPaymentSchema.safeParse({ ...VALID_PAYLOAD, ewt_rate: 0.05 }).success).toBe(false);
	});

	it('rejects a malformed payment date', () => {
		expect(
			RecordPaymentSchema.safeParse({ ...VALID_PAYLOAD, payment_date: '08/03/2026' }).success
		).toBe(false);
	});

	it('rejects a proof path outside the expected shape', () => {
		expect(
			RecordPaymentSchema.safeParse({ ...VALID_PAYLOAD, proof_image_path: 'receipts/x.jpg' })
				.success
		).toBe(false);
	});

	it('strips unknown keys (mass-assignment guard)', () => {
		const result = RecordPaymentSchema.safeParse({
			...VALID_PAYLOAD,
			recorded_by: OTHER_ID,
			receipt_number: 'RCT-2026-999999'
		});
		expect(result.success).toBe(true);
		if (result.success) {
			expect(result.data).not.toHaveProperty('recorded_by');
			// The system receipt number stays trigger-assigned - never client input.
			expect(result.data).not.toHaveProperty('receipt_number');
		}
	});

	it('accepts an official receipt number and trims it', () => {
		const result = RecordPaymentSchema.parse({
			...VALID_PAYLOAD,
			official_receipt_number: '  OR-0004321  '
		});
		expect(result.official_receipt_number).toBe('OR-0004321');
	});

	it('normalizes a blank or omitted official receipt number to null', () => {
		expect(
			RecordPaymentSchema.parse({ ...VALID_PAYLOAD, official_receipt_number: '' })
				.official_receipt_number
		).toBeNull();
		expect(RecordPaymentSchema.parse(VALID_PAYLOAD).official_receipt_number).toBeNull();
	});

	it('rejects an official receipt number over 100 characters', () => {
		expect(
			RecordPaymentSchema.safeParse({
				...VALID_PAYLOAD,
				official_receipt_number: 'R'.repeat(101)
			}).success
		).toBe(false);
	});
});

// ─── computeEwtAmount ────────────────────────────────────────────────────────

describe('computeEwtAmount', () => {
	it('returns 0 for a null or zero rate', () => {
		expect(computeEwtAmount(11200, null)).toBe(0);
		expect(computeEwtAmount(11200, 0)).toBe(0);
	});

	it('computes 2% and 10% withholding', () => {
		expect(computeEwtAmount(11200, 0.02)).toBe(224);
		expect(computeEwtAmount(11200, 0.1)).toBe(1120);
	});

	it('rounds to two decimals', () => {
		expect(computeEwtAmount(333.33, 0.02)).toBe(6.67);
	});

	it('returns 0 for non-positive or non-finite amounts', () => {
		expect(computeEwtAmount(0, 0.02)).toBe(0);
		expect(computeEwtAmount(Number.NaN, 0.02)).toBe(0);
	});
});

// ─── isProofPathForInvoice ───────────────────────────────────────────────────

describe('isProofPathForInvoice', () => {
	it('accepts a well-formed path under the invoice prefix', () => {
		expect(
			isProofPathForInvoice(`${INVOICE_ID}/33333333-3333-4333-8333-333333333333.png`, INVOICE_ID)
		).toBe(true);
	});

	it('rejects a path belonging to a different invoice', () => {
		expect(
			isProofPathForInvoice(`${OTHER_ID}/33333333-3333-4333-8333-333333333333.png`, INVOICE_ID)
		).toBe(false);
	});

	it('rejects malformed paths', () => {
		expect(isProofPathForInvoice('receipts/x.png', INVOICE_ID)).toBe(false);
		expect(isProofPathForInvoice(`${INVOICE_ID}/../etc/passwd`, INVOICE_ID)).toBe(false);
	});
});

// ─── getAgingAlertDays ───────────────────────────────────────────────────────

function invoiceWith(overrides: Partial<Invoice>): Invoice {
	return {
		invoice_id: INVOICE_ID,
		invoice_number: 'INV-2026-000001',
		official_invoice_number: null,
		client_id: OTHER_ID,
		application_id: OTHER_ID,
		issue_date: '2026-07-01',
		due_date: '2026-07-20',
		status: 'Issued',
		notes: null,
		vatable_sales: 10000,
		vat_amount: 1200,
		vat_exempt_sales: 0,
		zero_rated_sales: 0,
		total_amount: 11200,
		amount_paid: 0,
		ewt_amount: 0,
		created_by: OTHER_ID,
		created_at: '2026-07-01T00:00:00Z',
		updated_at: '2026-07-01T00:00:00Z',
		...overrides
	} as Invoice;
}

describe('getAgingAlertDays', () => {
	const today = new Date('2026-08-03T12:00:00');

	it('returns whole days overdue for an open receivable past its due date', () => {
		expect(getAgingAlertDays(invoiceWith({ status: 'Overdue' }), today)).toBe(14);
	});

	it('alerts for a Partially Paid invoice past its due date', () => {
		expect(
			getAgingAlertDays(invoiceWith({ status: 'Partially Paid', amount_paid: 5000 }), today)
		).toBe(14);
	});

	it('alerts for an Issued invoice whose status flag never flipped (drift case)', () => {
		expect(getAgingAlertDays(invoiceWith({ status: 'Issued' }), today)).toBe(14);
	});

	it('returns 0 when the invoice is not yet due', () => {
		expect(getAgingAlertDays(invoiceWith({ due_date: '2026-08-20' }), today)).toBe(0);
	});

	it('returns 0 without a due date', () => {
		expect(getAgingAlertDays(invoiceWith({ due_date: null }), today)).toBe(0);
	});

	it('returns 0 for non-receivable statuses even when past due', () => {
		expect(getAgingAlertDays(invoiceWith({ status: 'Draft' }), today)).toBe(0);
		expect(getAgingAlertDays(invoiceWith({ status: 'Paid', amount_paid: 11200 }), today)).toBe(0);
		expect(getAgingAlertDays(invoiceWith({ status: 'Cancelled' }), today)).toBe(0);
	});
});

// ─── Display number helpers ──────────────────────────────────────────────────

describe('getInvoiceDisplayNumber', () => {
	it('prefers the official number when one is recorded', () => {
		expect(
			getInvoiceDisplayNumber({
				invoice_number: 'INV-2026-000001',
				official_invoice_number: 'SI-0001234'
			})
		).toBe('SI-0001234');
	});

	it('falls back to the system number when blank or missing', () => {
		expect(
			getInvoiceDisplayNumber({ invoice_number: 'INV-2026-000001', official_invoice_number: null })
		).toBe('INV-2026-000001');
		expect(
			getInvoiceDisplayNumber({ invoice_number: 'INV-2026-000001', official_invoice_number: '  ' })
		).toBe('INV-2026-000001');
		expect(getInvoiceDisplayNumber({ invoice_number: 'INV-2026-000001' })).toBe('INV-2026-000001');
	});

	it('returns null when neither number exists', () => {
		expect(
			getInvoiceDisplayNumber({ invoice_number: null, official_invoice_number: null })
		).toBeNull();
	});
});

describe('getReceiptDisplayNumber', () => {
	it('prefers the official number when one is recorded', () => {
		expect(
			getReceiptDisplayNumber({
				receipt_number: 'RCT-2026-000001',
				official_receipt_number: 'OR-0004321'
			})
		).toBe('OR-0004321');
	});

	it('falls back to the system number when blank or missing', () => {
		expect(
			getReceiptDisplayNumber({ receipt_number: 'RCT-2026-000001', official_receipt_number: null })
		).toBe('RCT-2026-000001');
		expect(getReceiptDisplayNumber({ receipt_number: 'RCT-2026-000001' })).toBe('RCT-2026-000001');
	});
});
