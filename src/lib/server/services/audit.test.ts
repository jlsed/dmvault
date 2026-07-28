import type { SupabaseClient } from '@supabase/supabase-js';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { insertAuditLog } from './audit';

describe('insertAuditLog', () => {
	afterEach(() => {
		vi.restoreAllMocks();
	});

	it('inserts the mapped audit log payload with defaults', async () => {
		const insert = vi.fn().mockResolvedValue({ error: null });
		const from = vi.fn().mockReturnValue({ insert });
		const schema = vi.fn().mockReturnValue({ from });
		const supabase = { schema } as unknown as SupabaseClient;

		await insertAuditLog(supabase, {
			actorId: 'user-id',
			details: 'Changed settings',
			eventType: 'user.update'
		});

		expect(schema).toHaveBeenCalledWith('api');
		expect(from).toHaveBeenCalledWith('audit_logs');
		expect(insert).toHaveBeenCalledWith({
			actor_id: 'user-id',
			details: 'Changed settings',
			changes: null,
			severity_level: 'neutral',
			ip_address: null,
			event_type: 'user.update'
		});
	});

	it('preserves optional changes, severity, and IP address', async () => {
		const insert = vi.fn().mockResolvedValue({ error: null });
		const supabase = {
			schema: vi.fn().mockReturnValue({
				from: vi.fn().mockReturnValue({ insert })
			})
		} as unknown as SupabaseClient;
		const changes = { role: { old: 'user', new: 'admin' } };

		await insertAuditLog(supabase, {
			actorId: 'admin-id',
			details: 'Promoted user',
			changes,
			severityLevel: 'notice',
			ipAddress: '127.0.0.1',
			eventType: 'user.role.update'
		});

		expect(insert).toHaveBeenCalledWith(
			expect.objectContaining({
				changes,
				severity_level: 'notice',
				ip_address: '127.0.0.1'
			})
		);
	});

	it('logs database errors without throwing', async () => {
		const databaseError = new Error('database unavailable');
		const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
		const insert = vi.fn().mockResolvedValue({ error: databaseError });
		const supabase = {
			schema: vi.fn().mockReturnValue({
				from: vi.fn().mockReturnValue({ insert })
			})
		} as unknown as SupabaseClient;

		await expect(
			insertAuditLog(supabase, {
				actorId: 'user-id',
				details: 'Failed write',
				eventType: 'audit.test'
			})
		).resolves.toBeUndefined();
		expect(error).toHaveBeenCalledWith('Failed to insert audit log:', databaseError);
	});
});
