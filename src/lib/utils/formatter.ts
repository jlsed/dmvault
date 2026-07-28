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
