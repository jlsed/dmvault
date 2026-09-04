import { describe, expect, it } from 'vitest';
import { parseReportQuery } from './reports';

// Fixed reference: 2026-08-14 UTC
const TODAY = new Date(Date.UTC(2026, 7, 14, 12, 0, 0));

function params(init: Record<string, string>): URLSearchParams {
	return new URLSearchParams(init);
}

describe('parseReportQuery', () => {
	it('defaults to filings + this-month with no params', () => {
		const q = parseReportQuery(params({}), TODAY);
		expect(q.report).toBe('filings');
		expect(q.preset).toBe('this-month');
		expect(q.range).toEqual({ from: '2026-08-01', to: '2026-08-31' });
	});

	it('parses a valid report type and preset', () => {
		const q = parseReportQuery(params({ report: 'integrity', preset: 'ytd' }), TODAY);
		expect(q.report).toBe('integrity');
		expect(q.preset).toBe('ytd');
		expect(q.range).toEqual({ from: '2026-01-01', to: '2026-08-14' });
	});

	it('drops invalid report types and presets', () => {
		const q = parseReportQuery(params({ report: 'evil', preset: 'hacked' }), TODAY);
		expect(q.report).toBe('filings');
		expect(q.preset).toBe('this-month');
	});

	it('resolves specific-month from the month param', () => {
		const q = parseReportQuery(params({ preset: 'specific-month', month: '2026-02' }), TODAY);
		expect(q.range).toEqual({ from: '2026-02-01', to: '2026-02-28' });
		expect(q.month).toBe('2026-02');
	});

	it('falls back to this-month when specific-month has no valid month', () => {
		const q = parseReportQuery(params({ preset: 'specific-month', month: 'nope' }), TODAY);
		expect(q.month).toBeNull();
		expect(q.range).toEqual({ from: '2026-08-01', to: '2026-08-31' });
	});

	it('resolves custom ranges from from/to params', () => {
		const q = parseReportQuery(
			params({ preset: 'custom', from: '2026-07-01', to: '2026-07-15' }),
			TODAY
		);
		expect(q.range).toEqual({ from: '2026-07-01', to: '2026-07-15' });
	});

	it('rejects malformed custom bounds and falls back', () => {
		const q = parseReportQuery(
			params({ preset: 'custom', from: '07/01/2026', to: '2026-07-15' }),
			TODAY
		);
		expect(q.from).toBeNull();
		expect(q.range).toEqual({ from: '2026-08-01', to: '2026-08-31' });
	});

	it('parses a valid client uuid and accepts the client report type', () => {
		const q = parseReportQuery(
			params({ report: 'client', client: '123e4567-e89b-12d3-a456-426614174000' }),
			TODAY
		);
		expect(q.report).toBe('client');
		expect(q.client).toBe('123e4567-e89b-12d3-a456-426614174000');
	});

	it('drops invalid client ids', () => {
		const q = parseReportQuery(params({ report: 'client', client: 'not-a-uuid' }), TODAY);
		expect(q.report).toBe('client');
		expect(q.client).toBeNull();
	});

	it('defaults client to null when absent', () => {
		const q = parseReportQuery(params({ report: 'client' }), TODAY);
		expect(q.client).toBeNull();
	});
});
