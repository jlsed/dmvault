import { GeoIpResponseSchema, type GeoIpResponse } from '$lib/features/account/types';
import { formatGeoLabel, isPrivateIp } from '$lib/features/account/helpers';

/**
 * GeoIP lookups via ipwho.is. Best-effort by design: private/loopback IPs
 * resolve locally to 'Private network', unresolved public IPs return null,
 * and every request carries a hard timeout so GeoIP never blocks page load.
 */

/** One ipwho.is lookup with a hard timeout. */
async function lookupIp(ip: string, timeoutMs: number): Promise<GeoIpResponse | null> {
	try {
		const res = await fetch(
			`https://ipwho.is/${encodeURIComponent(ip)}?fields=success,city,region,country`,
			{ signal: AbortSignal.timeout(timeoutMs) }
		);
		if (!res.ok) return null;
		const parsed = GeoIpResponseSchema.safeParse(await res.json());
		if (!parsed.success || parsed.data.success === false) return null;
		return parsed.data;
	} catch {
		return null;
	}
}

/** Resolves a single IP to a "City, Country" style label. */
export async function resolveIpLocation(
	ip: string | null | undefined,
	timeoutMs = 2000
): Promise<string | null> {
	if (!ip) return null;
	if (isPrivateIp(ip)) return 'Private network';
	return formatGeoLabel(await lookupIp(ip, timeoutMs));
}

/**
 * Batch variant: resolves each unique public IP at most once, in parallel,
 * returning an ip → label lookup (private IPs included as 'Private network').
 */
export async function resolveIpLocations(
	ips: readonly (string | null | undefined)[],
	timeoutMs = 2000
): Promise<Map<string, string | null>> {
	const unique = [...new Set(ips.filter((ip): ip is string => !!ip))];
	const locations = new Map<string, string | null>();
	await Promise.all(
		unique.map(async (ip) => {
			locations.set(ip, await resolveIpLocation(ip, timeoutMs));
		})
	);
	return locations;
}
