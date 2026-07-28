import type { SupabaseClient } from '@supabase/supabase-js';
import {
	APPLICATION_STATUS,
	IpApplicationSchema,
	LookupEntrySchema,
	SORTABLE_COLUMNS,
	type ApplicationSortColumn,
	type ApplicationStatus,
	type IpApplication,
	type LookupEntry
} from '$lib/features/applications/types';

export const PAGE_SIZE = 10;

export type { ApplicationSortColumn };

export interface ApplicationQueryParams {
	page: number;
	search: string;
	status: ApplicationStatus | 'all';
	typeId: number | 'all';
	missingAppNum: boolean;
	sort: ApplicationSortColumn;
	dir: 'asc' | 'desc';
}

export interface ApplicationPage {
	applications: IpApplication[];
	totalCount: number;
	pageCount: number;
}

const DEFAULT_PARAMS: ApplicationQueryParams = {
	page: 1,
	search: '',
	status: 'all',
	typeId: 'all',
	missingAppNum: false,
	sort: 'created_at',
	dir: 'desc'
};

/** Parses & validates the applications list URL search params. Pure. */
export function parseApplicationQuery(searchParams: URLSearchParams): ApplicationQueryParams {
	const rawPage = Number.parseInt(searchParams.get('page') ?? '', 10);
	const page = Number.isFinite(rawPage) && rawPage > 0 ? rawPage : DEFAULT_PARAMS.page;

	const search = (searchParams.get('search') ?? '').slice(0, 100).trim();

	const rawStatus = searchParams.get('status') ?? '';
	const status = (APPLICATION_STATUS as readonly string[]).includes(rawStatus)
		? (rawStatus as ApplicationStatus)
		: DEFAULT_PARAMS.status;

	const rawType = Number.parseInt(searchParams.get('type') ?? '', 10);
	const typeId = Number.isFinite(rawType) && rawType > 0 ? rawType : DEFAULT_PARAMS.typeId;

	const missingAppNum = ['1', 'true'].includes(searchParams.get('missingAppNum') ?? '');

	const rawSort = searchParams.get('sort') ?? '';
	const sort = (SORTABLE_COLUMNS as readonly string[]).includes(rawSort)
		? (rawSort as ApplicationSortColumn)
		: DEFAULT_PARAMS.sort;

	const dir = searchParams.get('dir') === 'asc' ? 'asc' : DEFAULT_PARAMS.dir;

	return { page, search, status, typeId, missingAppNum, sort, dir };
}

/**
 * Strips PostgREST filter metacharacters and ILIKE wildcards from user input
 * before it is interpolated into `.or()` filter strings (injection guard).
 */
export function sanitizeSearchTerm(term: string): string {
	return term
		.replace(/[%_,()."'\\]/g, ' ')
		.replace(/\s+/g, ' ')
		.trim();
}

/**
 * Parses raw DB rows one-by-one. Malformed rows are logged and skipped instead
 * of failing the whole page (resilient parsing rule).
 */
export function parseApplicationRows(rows: unknown[]): IpApplication[] {
	const applications: IpApplication[] = [];
	for (const row of rows) {
		const parsed = IpApplicationSchema.safeParse(row);
		if (parsed.success) {
			applications.push(parsed.data);
		} else {
			console.warn(
				'Skipping malformed ip_applications row:',
				JSON.stringify(parsed.error.issues[0] ?? {})
			);
		}
	}
	return applications;
}

/** Resolves client ids whose name/email matches the search term (for cross-table search). */
async function findMatchingClientIds(supabase: SupabaseClient, term: string): Promise<string[]> {
	const { data, error } = await supabase
		.schema('api')
		.from('client_profiles')
		.select('client_id')
		.or(`first_name.ilike.%${term}%,last_name.ilike.%${term}%,email.ilike.%${term}%`)
		.limit(50);

	if (error) {
		console.error('Client search failed:', error);
		return [];
	}
	return (data ?? []).map((row: { client_id: string }) => row.client_id);
}

/**
 * Fetches one page of applications from Supabase with all filtering, searching,
 * sorting, and pagination performed server-side (RLS-gated session client).
 */
export async function fetchApplications(
	supabase: SupabaseClient,
	params: ApplicationQueryParams
): Promise<ApplicationPage> {
	let query = supabase
		.schema('api')
		.from('ip_applications')
		.select(
			`*,
			client_profiles!left (first_name, last_name, email),
			type_of_invention!left (id, name),
			pre_protection_status!left (id, name),
			type_of_office_action!left (id, name)`,
			{ count: 'exact' }
		);

	if (params.status !== 'all') query = query.eq('status', params.status);
	if (params.typeId !== 'all') query = query.eq('type_of_invention_id', params.typeId);
	if (params.missingAppNum) {
		query = query.or('application_number.is.null,application_number.eq.');
	}

	const term = sanitizeSearchTerm(params.search);
	if (term) {
		const clientIds = await findMatchingClientIds(supabase, term);
		const orParts = [`title_of_invention.ilike.%${term}%`, `application_number.ilike.%${term}%`];
		if (clientIds.length > 0) orParts.push(`client_id.in.(${clientIds.join(',')})`);
		query = query.or(orParts.join(','));
	}

	if (params.sort === 'client') {
		query = query.order('first_name', {
			referencedTable: 'client_profiles',
			ascending: params.dir === 'asc'
		});
	} else {
		query = query.order(params.sort, {
			ascending: params.dir === 'asc',
			nullsFirst: false
		});
	}
	// Stable tie-breaker (also the default ordering)
	if (params.sort !== 'created_at') {
		query = query.order('created_at', { ascending: false });
	}

	const from = (params.page - 1) * PAGE_SIZE;
	query = query.range(from, from + PAGE_SIZE - 1);

	const { data, error, count } = await query;

	if (error) {
		console.error('Failed to fetch applications:', error);
		throw new Error('applications.fetch_failed', { cause: error });
	}

	const totalCount = count ?? 0;
	return {
		applications: parseApplicationRows(data ?? []),
		totalCount,
		pageCount: Math.max(1, Math.ceil(totalCount / PAGE_SIZE))
	};
}

/** Fetches the invention-type lookup list for the filter popover. */
export async function fetchInventionTypes(supabase: SupabaseClient): Promise<LookupEntry[]> {
	const { data, error } = await supabase
		.schema('api')
		.from('type_of_invention')
		.select('id, name')
		.order('id', { ascending: true });

	if (error) {
		console.error('Failed to fetch invention types:', error);
		return [];
	}

	return (data ?? []).flatMap((row) => {
		const parsed = LookupEntrySchema.safeParse(row);
		if (parsed.success) return [parsed.data];
		console.warn('Skipping malformed type_of_invention row:', row);
		return [];
	});
}
