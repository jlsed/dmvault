import type { SupabaseClient } from '@supabase/supabase-js';
import {
	ArchivedItemsPayloadSchema,
	RestoreOutcomeListSchema,
	type ArchivedItemsPayload,
	type RestoreOutcome
} from '$lib/features/archive/types';
import type { RestoreSelection } from '$lib/features/archive/helpers';

/**
 * Fetches all archived rows visible to the caller, with relational context.
 * The RPC filters categories by the caller's *.archive permissions and raises
 * when the caller holds none of them (the page load pre-checks too).
 */
export async function fetchArchivedItems(supabase: SupabaseClient): Promise<ArchivedItemsPayload> {
	const { data, error } = await supabase.schema('api').rpc('list_archived_items');
	if (error) throw new Error(error.message);
	return ArchivedItemsPayloadSchema.parse(data);
}

/**
 * Batch-restores archived items (topological order inside the RPC).
 * Returns per-item outcomes; the caller writes audit entries.
 */
export async function restoreArchivedItems(
	supabase: SupabaseClient,
	items: RestoreSelection[]
): Promise<RestoreOutcome[]> {
	const { data, error } = await supabase
		.schema('api')
		.rpc('restore_archived_items', { p_items: items });
	if (error) throw new Error(error.message);
	return RestoreOutcomeListSchema.parse(data);
}
