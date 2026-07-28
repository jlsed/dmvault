import type { IpApplication } from './types';

/** Display name of the application's client ("First Last"), or 'N/A'. */
export function getClientName(app: IpApplication): string {
	const parts = [app.client_profiles?.first_name, app.client_profiles?.last_name].filter(Boolean);
	return parts.length > 0 ? parts.join(' ') : 'N/A';
}
