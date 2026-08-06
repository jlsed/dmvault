import type { SupabaseClient } from '@supabase/supabase-js';
import {
	BackupLogSchema,
	BackupScheduleSchema,
	type BackupLog,
	type BackupSchedule
} from '$lib/features/backups/types';

/** Fetches the newest 50 backup execution logs. RLS gates rows to `settings.view`. */
export async function fetchBackupLogs(supabase: SupabaseClient): Promise<BackupLog[]> {
	const { data, error } = await supabase
		.schema('api')
		.from('backup_logs')
		.select('*')
		.order('created_at', { ascending: false })
		.limit(50);

	if (error) throw new Error(`Failed to load backup logs: ${error.message}`);

	// Resilient row-by-row parsing — one malformed row never blanks the table.
	return (data ?? [])
		.map((row) => BackupLogSchema.safeParse(row))
		.filter((result) => result.success)
		.map((result) => result.data);
}

/** Fetches the singleton backup schedule row (id = 1). RLS gates to `settings.view`. */
export async function fetchBackupSchedule(
	supabase: SupabaseClient
): Promise<BackupSchedule | null> {
	const { data, error } = await supabase
		.schema('api')
		.from('backup_schedule')
		.select('*')
		.eq('id', 1)
		.maybeSingle();

	if (error) throw new Error(`Failed to load backup schedule: ${error.message}`);
	if (!data) return null;

	const parsed = BackupScheduleSchema.safeParse(data);
	if (!parsed.success) throw new Error('Backup schedule row failed validation.');
	return parsed.data;
}
