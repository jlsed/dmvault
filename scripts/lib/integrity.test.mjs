import { describe, expect, it } from 'vitest';
import {
	classifyFileStatus,
	summarizeResults,
	findingsOf,
	isNotFoundError,
	sha256Hex,
	shortHash,
	escapeHtml,
	buildScanAlertSubject,
	buildScanAlertEmailHtml,
	buildScanAlertEmailText,
	emptyScanCounts
} from './integrity.mjs';

describe('sha256Hex', () => {
	it('hashes bytes to lowercase hex (SHA-256 of "abc")', () => {
		expect(sha256Hex(Buffer.from('abc'))).toBe(
			'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
		);
	});
});

describe('isNotFoundError', () => {
	it('matches numeric and string 404 statuses', () => {
		expect(isNotFoundError({ statusCode: '404', message: 'Object not found' })).toBe(true);
		expect(isNotFoundError({ status: 404, message: '' })).toBe(true);
	});

	it('matches not-found messages regardless of case', () => {
		expect(isNotFoundError({ message: 'The object was not found' })).toBe(true);
	});

	it('rejects other errors', () => {
		expect(isNotFoundError({ statusCode: '500', message: 'Internal error' })).toBe(false);
		expect(isNotFoundError(null)).toBe(false);
	});
});

describe('classifyFileStatus', () => {
	it('flags a vanished blob as missing', () => {
		expect(
			classifyFileStatus({
				expectedHash: 'a'.repeat(64),
				actualHash: null,
				downloadError: { statusCode: '404', message: 'Object not found' }
			})
		).toBe('missing');
	});

	it('flags a transient download failure as error', () => {
		expect(
			classifyFileStatus({
				expectedHash: 'a'.repeat(64),
				actualHash: null,
				downloadError: { statusCode: '500', message: 'gateway timeout' }
			})
		).toBe('error');
	});

	it('flags rows without a recorded hash as no_baseline', () => {
		expect(
			classifyFileStatus({ expectedHash: null, actualHash: 'b'.repeat(64), downloadError: null })
		).toBe('no_baseline');
	});

	it('verifies matching hashes', () => {
		expect(
			classifyFileStatus({
				expectedHash: 'a'.repeat(64),
				actualHash: 'a'.repeat(64),
				downloadError: null
			})
		).toBe('verified');
	});

	it('flags differing hashes as mismatch', () => {
		expect(
			classifyFileStatus({
				expectedHash: 'a'.repeat(64),
				actualHash: 'b'.repeat(64),
				downloadError: null
			})
		).toBe('mismatch');
	});

	it('prioritizes download errors over the baseline check', () => {
		expect(
			classifyFileStatus({
				expectedHash: null,
				actualHash: null,
				downloadError: { statusCode: '404', message: 'not found' }
			})
		).toBe('missing');
	});
});

describe('summarizeResults / findingsOf', () => {
	const results = [
		{ status: 'verified' },
		{ status: 'verified' },
		{ status: 'mismatch' },
		{ status: 'missing' },
		{ status: 'error' },
		{ status: 'no_baseline' }
	];

	it('tallies every status bucket', () => {
		expect(summarizeResults(results)).toEqual({
			total: 6,
			verified: 2,
			mismatched: 1,
			missing: 1,
			errored: 1,
			noBaseline: 1
		});
	});

	it('returns zeros for an empty scan', () => {
		expect(summarizeResults([])).toEqual(emptyScanCounts());
	});

	it('findings exclude verified and no_baseline rows', () => {
		expect(findingsOf(results).map((r) => r.status)).toEqual(['mismatch', 'missing', 'error']);
	});
});

describe('shortHash / escapeHtml', () => {
	it('truncates hashes for display', () => {
		expect(shortHash('abcdef1234567890')).toBe('abcdef123456…');
		expect(shortHash(null)).toBe('—');
	});

	it('escapes HTML-significant characters', () => {
		expect(escapeHtml('<a href="x">&</a>')).toBe('&lt;a href=&quot;x&quot;&gt;&amp;&lt;/a&gt;');
	});
});

describe('alert email builders', () => {
	const counts = { total: 10, verified: 8, mismatched: 1, missing: 1, errored: 0, noBaseline: 0 };
	const findings = [
		{
			file_name: '<script>alert(1)</script>.pdf',
			version: 2,
			status: 'mismatch',
			expected_hash: 'a'.repeat(64),
			actual_hash: 'b'.repeat(64),
			error_message: null
		},
		{
			file_name: 'missing.docx',
			version: 1,
			status: 'missing',
			expected_hash: 'c'.repeat(64),
			actual_hash: null,
			error_message: 'Object not found'
		}
	];

	it('subject summarizes the issue count', () => {
		expect(buildScanAlertSubject(counts)).toBe(
			'DMVault integrity scan alert: 2 files need attention'
		);
		expect(buildScanAlertSubject({ ...counts, mismatched: 0 })).toContain('1 file needs');
	});

	it('html escapes interpolated file names and links to /files', () => {
		const html = buildScanAlertEmailHtml({
			counts,
			findings,
			origin: 'https://dmv.example.com',
			startedAt: '2026-08-15 03:00:00'
		});
		expect(html).not.toContain('<script>alert(1)</script>');
		expect(html).toContain('&lt;script&gt;');
		expect(html).toContain('https://dmv.example.com/files');
		expect(html).toContain('DMV IP CONSULTING');
	});

	it('html notes the remainder when findings exceed the render limit', () => {
		const many = Array.from({ length: 30 }, (_, i) => ({
			file_name: `file-${i}.pdf`,
			version: 1,
			status: 'mismatch',
			expected_hash: 'a'.repeat(64),
			actual_hash: 'b'.repeat(64),
			error_message: null
		}));
		const html = buildScanAlertEmailHtml({
			counts: { ...counts, mismatched: 30 },
			findings: many,
			origin: 'https://dmv.example.com',
			startedAt: '2026-08-15 03:00:00'
		});
		expect(html).toContain('and 5 more');
	});

	it('text companion lists every finding with both hashes', () => {
		const text = buildScanAlertEmailText({
			counts,
			findings,
			origin: 'https://dmv.example.com',
			startedAt: '2026-08-15 03:00:00'
		});
		expect(text).toContain('2 of 10 file(s) failed verification');
		expect(text).toContain('missing.docx (v1) — missing');
		expect(text).toContain('https://dmv.example.com/files');
	});
});
