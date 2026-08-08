import { APPLICATION_STATUS, type IpApplication } from './types';
import type { ApplicationTask } from '$lib/features/timeline/types';
import {
	getDeadlineUrgency,
	getTaskUrgency,
	type DeadlineUrgency
} from '$lib/features/timeline/helpers';

/**
 * Pure builders for the prosecution timeline on the application detail page.
 * The lifecycle is derived from the record's date fields plus its pipeline
 * status (no audit-log parsing): a milestone is 'done' when its date is
 * recorded - or when the pipeline status has provably moved past that stage -
 * and the statutory deadline carries the urgency semantics shared with the
 * timeline page. Everything here is side-effect free for unit testing.
 */

export type MilestoneState = 'done' | 'current' | 'upcoming' | 'overdue';

export interface ProsecutionMilestone {
	id: 'recorded' | 'filed' | 'office-action' | 'published' | 'deadline' | 'grant';
	label: string;
	/** Secondary context line (e.g. the office action type name). */
	detail: string | null;
	/** ISO date/timestamp when recorded; null when not yet set. */
	date: string | null;
	state: MilestoneState;
	/** True for the statutory deadline node (renders the countdown badge). */
	isDeadline: boolean;
}

export interface UpcomingTask {
	task: ApplicationTask;
	urgency: DeadlineUrgency;
}

const EXAMINATION_INDEX = APPLICATION_STATUS.indexOf('Examination');
const GRANT_INDEX = APPLICATION_STATUS.indexOf('Grant');

/**
 * Ordered lifecycle milestones: Recorded → Filed → Office Action → Published
 * → Statutory Deadline → Grant/Completed.
 *
 * Date presence marks a stage 'done'; for Filed and Published the pipeline
 * status back-fills completion (an application in Examination was filed even
 * when its filing date was never recorded). Office Action stays date-driven -
 * Examination does not guarantee one was mailed.
 */
export function buildProsecutionMilestones(
	app: Pick<
		IpApplication,
		| 'created_at'
		| 'filling_date'
		| 'mailing_date'
		| 'publication_date'
		| 'deadline'
		| 'status'
		| 'type_of_office_action'
	>,
	todayISO: string
): ProsecutionMilestone[] {
	const statusIndex = APPLICATION_STATUS.indexOf(app.status);
	const completed = app.status === 'Completed';
	const deadlineUrgency = getDeadlineUrgency(app.deadline, app.status, todayISO);

	const deadlineState: MilestoneState = !app.deadline
		? 'upcoming'
		: completed
			? 'done'
			: deadlineUrgency === 'overdue'
				? 'overdue'
				: 'current';

	return [
		{
			id: 'recorded',
			label: 'Recorded',
			detail: null,
			date: app.created_at,
			state: 'done',
			isDeadline: false
		},
		{
			id: 'filed',
			label: 'Filed',
			detail: null,
			date: app.filling_date,
			state: app.filling_date !== null || statusIndex >= EXAMINATION_INDEX ? 'done' : 'upcoming',
			isDeadline: false
		},
		{
			id: 'office-action',
			label: 'Office Action',
			detail: app.type_of_office_action?.name ?? null,
			date: app.mailing_date,
			state: app.mailing_date !== null ? 'done' : 'upcoming',
			isDeadline: false
		},
		{
			id: 'published',
			label: 'Published',
			detail: null,
			date: app.publication_date,
			state: app.publication_date !== null || statusIndex >= GRANT_INDEX ? 'done' : 'upcoming',
			isDeadline: false
		},
		{
			id: 'deadline',
			label: 'Statutory Deadline',
			detail: null,
			date: app.deadline,
			state: deadlineState,
			isDeadline: true
		},
		{
			id: 'grant',
			label: completed ? 'Completed' : 'Grant',
			detail: null,
			date: null,
			state: statusIndex >= GRANT_INDEX ? 'done' : 'upcoming',
			isDeadline: false
		}
	];
}

/**
 * Open tasks with a due date, soonest first (overdue dates sort earliest, so
 * the most urgent chips always lead), capped at `limit` for the strip.
 */
export function getUpcomingTasks(
	tasks: ApplicationTask[],
	todayISO: string,
	limit = 4
): UpcomingTask[] {
	return tasks
		.filter(
			(task): task is ApplicationTask & { due_date: string } =>
				!task.is_completed && task.due_date !== null
		)
		.sort((a, b) => a.due_date.localeCompare(b.due_date))
		.slice(0, limit)
		.map((task) => ({ task, urgency: getTaskUrgency(task, todayISO) }));
}
