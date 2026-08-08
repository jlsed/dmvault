import { describe, expect, it } from 'vitest';
import { buildProsecutionMilestones, getUpcomingTasks } from './prosecution';
import type { ApplicationStatus } from './types';
import type { ApplicationTask } from '$lib/features/timeline/types';

const TODAY = '2026-08-08';

interface AppFixture {
	created_at: string;
	filling_date: string | null;
	mailing_date: string | null;
	publication_date: string | null;
	deadline: string | null;
	status: ApplicationStatus;
	type_of_office_action: { id: number; name: string } | null;
}

function makeApp(overrides: Partial<AppFixture> = {}): AppFixture {
	return {
		created_at: '2026-01-05T08:00:00Z',
		filling_date: null,
		mailing_date: null,
		publication_date: null,
		deadline: null,
		status: 'Drafting',
		type_of_office_action: null,
		...overrides
	};
}

function makeTask(overrides: Partial<ApplicationTask> = {}): ApplicationTask {
	return {
		task_id: crypto.randomUUID(),
		application_id: crypto.randomUUID(),
		title: 'Task',
		description: null,
		is_completed: false,
		completed_by: null,
		completed_at: null,
		created_by: crypto.randomUUID(),
		created_at: '2026-08-01T00:00:00Z',
		assigned_to: null,
		due_date: null,
		...overrides
	};
}

describe('buildProsecutionMilestones', () => {
	it('always marks Recorded done and orders the lifecycle', () => {
		const milestones = buildProsecutionMilestones(makeApp(), TODAY);
		expect(milestones.map((m) => m.id)).toEqual([
			'recorded',
			'filed',
			'office-action',
			'published',
			'deadline',
			'grant'
		]);
		expect(milestones[0].state).toBe('done');
	});

	it('marks date-recorded stages done', () => {
		const milestones = buildProsecutionMilestones(
			makeApp({ filling_date: '2026-02-01', mailing_date: '2026-05-01' }),
			TODAY
		);
		expect(milestones.find((m) => m.id === 'filed')?.state).toBe('done');
		expect(milestones.find((m) => m.id === 'office-action')?.state).toBe('done');
		expect(milestones.find((m) => m.id === 'published')?.state).toBe('upcoming');
	});

	it('back-fills Filed/Published from the pipeline status when dates are missing', () => {
		const milestones = buildProsecutionMilestones(makeApp({ status: 'Grant' }), TODAY);
		expect(milestones.find((m) => m.id === 'filed')?.state).toBe('done');
		expect(milestones.find((m) => m.id === 'published')?.state).toBe('done');
		expect(milestones.find((m) => m.id === 'grant')?.state).toBe('done');
	});

	it('keeps Office Action date-driven (Examination alone does not complete it)', () => {
		const milestones = buildProsecutionMilestones(makeApp({ status: 'Examination' }), TODAY);
		expect(milestones.find((m) => m.id === 'filed')?.state).toBe('done');
		expect(milestones.find((m) => m.id === 'office-action')?.state).toBe('upcoming');
		expect(milestones.find((m) => m.id === 'published')?.state).toBe('upcoming');
	});

	it('carries the office action type as the milestone detail', () => {
		const milestones = buildProsecutionMilestones(
			makeApp({ type_of_office_action: { id: 1, name: 'Substantive Examination' } }),
			TODAY
		);
		expect(milestones.find((m) => m.id === 'office-action')?.detail).toBe(
			'Substantive Examination'
		);
	});

	it('flags the statutory deadline current/overdue/done by urgency', () => {
		const future = buildProsecutionMilestones(makeApp({ deadline: '2026-08-20' }), TODAY);
		expect(future.find((m) => m.id === 'deadline')?.state).toBe('current');

		const past = buildProsecutionMilestones(makeApp({ deadline: '2026-08-01' }), TODAY);
		expect(past.find((m) => m.id === 'deadline')?.state).toBe('overdue');

		const done = buildProsecutionMilestones(
			makeApp({ deadline: '2026-08-01', status: 'Completed' }),
			TODAY
		);
		expect(done.find((m) => m.id === 'deadline')?.state).toBe('done');

		const unset = buildProsecutionMilestones(makeApp(), TODAY);
		expect(unset.find((m) => m.id === 'deadline')?.state).toBe('upcoming');
	});

	it('labels the final node Completed only for completed cases', () => {
		const completed = buildProsecutionMilestones(makeApp({ status: 'Completed' }), TODAY);
		expect(completed.find((m) => m.id === 'grant')?.label).toBe('Completed');

		const granted = buildProsecutionMilestones(makeApp({ status: 'Grant' }), TODAY);
		expect(granted.find((m) => m.id === 'grant')?.label).toBe('Grant');
	});
});

describe('getUpcomingTasks', () => {
	it('drops completed and undated tasks', () => {
		const tasks = [
			makeTask({ due_date: '2026-08-10', is_completed: true }),
			makeTask({ due_date: null }),
			makeTask({ due_date: '2026-08-12' })
		];
		const upcoming = getUpcomingTasks(tasks, TODAY);
		expect(upcoming).toHaveLength(1);
		expect(upcoming[0].task.due_date).toBe('2026-08-12');
	});

	it('sorts soonest first (overdue leads) and maps urgency', () => {
		const tasks = [
			makeTask({ due_date: '2026-08-20' }),
			makeTask({ due_date: '2026-08-01' }),
			makeTask({ due_date: '2026-08-08' })
		];
		const upcoming = getUpcomingTasks(tasks, TODAY);
		expect(upcoming.map((u) => u.task.due_date)).toEqual([
			'2026-08-01',
			'2026-08-08',
			'2026-08-20'
		]);
		expect(upcoming.map((u) => u.urgency)).toEqual(['overdue', 'today', 'later']);
	});

	it('caps the strip at the limit', () => {
		const tasks = Array.from({ length: 6 }, (_, i) =>
			makeTask({ due_date: `2026-08-${String(10 + i).padStart(2, '0')}` })
		);
		expect(getUpcomingTasks(tasks, TODAY, 4)).toHaveLength(4);
	});
});
