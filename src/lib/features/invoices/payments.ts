import { z } from 'zod';

/**
 * Everything the Record Payment workflow needs: legacy payment-method/EWT
 * constants, the strict server-side payload schema (mass-assignment guard),
 * EWT math, and payment-proof storage path helpers.
 */

// ─── Constants (ported from the legacy system) ────────────────────────────────

export const PAYMENT_METHODS = ['Cash', 'Bank Transfer', 'Check', 'Online'] as const;
export type PaymentMethod = (typeof PAYMENT_METHODS)[number];

export const EWT_RATES = [
	{ label: 'None', value: 0 },
	{ label: '2% EWT', value: 0.02 },
	{ label: '10% EWT', value: 0.1 }
] as const;

// ─── Record payment payload (server-side, strict) ─────────────────────────────

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

/** `payment-proofs` object path: "{invoice_id}/{file_uuid}.{ext}". */
export const PROOF_PATH_RE = /^[0-9a-f-]{36}\/[0-9a-f-]{36}\.[A-Za-z0-9]+$/;

export const RecordPaymentSchema = z.object({
	invoice_id: z.uuid(),
	amount: z.number().positive('Payment amount must be greater than 0.').max(99_999_999.99),
	// The real externally-issued receipt number (official receipt / portal
	// reference). Optional; blank means the UI falls back to the system ID.
	official_receipt_number: z
		.union([z.literal(''), z.string().trim().max(100, 'Receipt number is too long.')])
		.nullable()
		.default(null)
		.transform((v) => (v === '' || v === null ? null : v)),
	payment_date: z.string().regex(DATE_RE, 'Payment date is required.'),
	payment_method: z.enum(PAYMENT_METHODS),
	ewt_rate: z.union([z.literal(0), z.literal(0.02), z.literal(0.1)]).nullable(),
	ewt_amount: z.number().min(0).max(99_999_999.99),
	notes: z.string().trim().max(1000).default(''),
	proof_image_path: z
		.string()
		.regex(PROOF_PATH_RE, 'Invalid proof image path.')
		.nullable()
		.default(null)
});

export type RecordPaymentPayload = z.infer<typeof RecordPaymentSchema>;

/** EWT withheld on a payment of `amount` at `rate` (2-decimal rounding). */
export function computeEwtAmount(amount: number, rate: number | null): number {
	if (!rate || rate <= 0 || !Number.isFinite(amount) || amount <= 0) return 0;
	return Math.round(amount * rate * 100) / 100;
}

/**
 * True when `path` is a well-formed proof path belonging to `invoiceId`.
 * The server re-checks this before persisting - a client can only ever
 * reference proofs it uploaded under the current invoice's prefix.
 */
export function isProofPathForInvoice(path: string, invoiceId: string): boolean {
	return PROOF_PATH_RE.test(path) && path.startsWith(`${invoiceId}/`);
}

/** Builds the storage path for a new proof upload (client-side helper). */
export function buildProofPath(invoiceId: string, fileName: string): string {
	const ext = fileName.split('.').pop()?.toLowerCase() ?? 'png';
	return `${invoiceId}/${crypto.randomUUID()}.${ext}`;
}
