import { z } from 'zod';

/** Mirrors `private.ip_application_status` (order = pipeline order). */
export const APPLICATION_STATUS = [
	'Client Intake',
	'Drafting',
	'Filing',
	'Examination',
	'Publication',
	'Grant',
	'Completed'
] as const;

export type ApplicationStatus = (typeof APPLICATION_STATUS)[number];

/** Columns the applications table can sort by (whitelist — never trust the URL). */
export const SORTABLE_COLUMNS = [
	'application_number',
	'title_of_invention',
	'client',
	'status',
	'created_at'
] as const;

export type ApplicationSortColumn = (typeof SORTABLE_COLUMNS)[number];

/** Shared shape of the three application lookup tables (id + name). */
export const LookupEntrySchema = z.object({
	id: z.number().int(),
	name: z.string()
});

export type LookupEntry = z.infer<typeof LookupEntrySchema>;

const LookupRelationSchema = z
	.object({
		id: z.number().int(),
		name: z.string()
	})
	.nullable()
	.optional();

const EmbeddedClientSchema = z
	.object({
		first_name: z.string(),
		last_name: z.string(),
		email: z.string().nullable()
	})
	.nullable()
	.optional();

/** Row shape of `api.ip_applications` with embedded relations. */
export const IpApplicationSchema = z.object({
	application_id: z.uuid(),
	application_number: z.string().nullable(),
	client_id: z.uuid(),
	title_of_invention: z.string(),
	type_of_invention_id: z.number().int(),
	pre_protection_status_id: z.number().int().nullable(),
	type_of_office_action_id: z.number().int().nullable(),
	status: z.enum(APPLICATION_STATUS),
	filling_date: z.string().nullable(),
	ipophil_link: z.string().nullable(),
	fees: z.coerce.number().nullable(),
	deadline: z.string().nullable(),
	mailing_date: z.string().nullable(),
	publication_date: z.string().nullable(),
	inventor_names: z.array(z.string()),
	contact_details: z.array(z.string()),
	link_to_folder: z.string().nullable(),
	remarks: z.string().nullable(),
	team_assigned: z.string().nullable(),
	is_archived: z.boolean(),
	archived_at: z.string().nullable(),
	created_at: z.string(),
	updated_at: z.string(),
	// Embedded relations (present when fetched with joins)
	type_of_invention: LookupRelationSchema,
	pre_protection_status: LookupRelationSchema,
	type_of_office_action: LookupRelationSchema,
	client_profiles: EmbeddedClientSchema
});

export type IpApplication = z.infer<typeof IpApplicationSchema>;
