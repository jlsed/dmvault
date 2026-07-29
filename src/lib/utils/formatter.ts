/**
 * Formats an ISO date/timestamp string as "Mar 15, 2026". Null-safe.
 */
export function formatDate(dateString: string | null | undefined): string {
	if (!dateString) return 'N/A';
	const date = new Date(dateString);
	if (Number.isNaN(date.getTime())) return 'N/A';
	return date.toLocaleDateString('en-US', {
		month: 'short',
		day: 'numeric',
		year: 'numeric'
	});
}

/**
 * Formats a byte count as "1.2 MB". Null-safe, base-1024.
 */
export function formatBytes(bytes: number | null | undefined): string {
	if (bytes === null || bytes === undefined || Number.isNaN(bytes)) return 'N/A';
	if (bytes < 1024) return `${bytes} B`;
	const units = ['KB', 'MB', 'GB', 'TB'];
	let value = bytes;
	let unit = -1;
	do {
		value /= 1024;
		unit++;
	} while (value >= 1024 && unit < units.length - 1);
	return `${value.toFixed(1)} ${units[unit]}`;
}

/**
 * Formats a person's name as "F. M. Last" — first/middle initials + surname.
 * Matches the display format used in audit log entries.
 */

export function formatName(firstName: string, middleName: string | null, lastName: string): string {
	return (
		(firstName ? `${firstName[0]}. ` : '') +
		(middleName ? `${middleName[0]}. ` : '') +
		lastName
	).trim();
}
