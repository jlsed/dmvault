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
