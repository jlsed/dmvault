import {
	IconArchive,
	IconBuilding,
	IconChartBar,
	IconClipboardList,
	IconDatabaseExport,
	IconFileDescription,
	IconFolder,
	IconForms,
	IconHeartbeat,
	IconLayoutDashboard,
	IconReceipt,
	IconUserCog,
	IconUsers,
	IconTimeline,
	type Icon as TablerIcon
} from '@tabler/icons-svelte';

export interface NavItem {
	title: string;
	href: string;
	icon: TablerIcon;
}

export interface NavGroup {
	label: string;
	items: NavItem[];
}

/** Admin sidebar navigation. Routes are built out over later milestones. */
export const adminNav: NavGroup[] = [
	{
		label: 'Overview',
		items: [{ title: 'Dashboard', href: '/dashboard', icon: IconLayoutDashboard }]
	},
	{
		label: 'Quick Actions',
		items: [
			{ title: 'New Filing', href: '/new-filing', icon: IconForms },
			{ title: 'Case Timeline', href: '/application/timeline', icon: IconTimeline }
		]
	},
	{
		label: 'Management',
		items: [
			{ title: 'Clients', href: '/client', icon: IconUsers },
			{ title: 'Applications', href: '/application', icon: IconFileDescription },
			{ title: 'Files', href: '/files', icon: IconFolder },
			{ title: 'Invoices', href: '/invoices', icon: IconReceipt },
			{ title: 'Reports', href: '/reports', icon: IconChartBar }
		]
	},
	{
		label: 'System',
		items: [
			{ title: 'Users', href: '/users', icon: IconUserCog },
			{ title: 'Audit Logs', href: '/audit-logs', icon: IconClipboardList },
			{ title: 'System Health', href: '/system/health', icon: IconHeartbeat },
			{ title: 'Company Details', href: '/settings', icon: IconBuilding },
			{ title: 'Backups & Recovery', href: '/settings/backups', icon: IconDatabaseExport },
			{ title: 'Archives', href: '/archive', icon: IconArchive }
		]
	}
];

/** Flat list of all admin nav items (page-title lookup, active-state checks). */
export const adminNavItems: NavItem[] = adminNav.flatMap((group) => group.items);

/**
 * Titles for routes that intentionally have no sidebar entry (e.g. personal
 * account pages, reachable from the navbar user dropdown). Longest-prefix
 * matched like sidebar items.
 */
export const routeTitles: Record<string, string> = {
	'/account/settings': 'Account Settings',
	'/application/timeline': 'Application Timeline'
};

/** True when `pathname` is exactly `href` or a nested route under it. */
export function isNavItemActive(pathname: string, href: string): boolean {
	return pathname === href || pathname.startsWith(href + '/');
}

/**
 * Resolves the navbar page title from the pathname (longest prefix match).
 * Explicit routeTitles win over sidebar items — a nested page like
 * /application/timeline keeps its own title instead of inheriting "Applications".
 */
export function getNavTitle(pathname: string): string {
	const explicit = Object.keys(routeTitles)
		.filter((route) => isNavItemActive(pathname, route))
		.sort((a, b) => b.length - a.length)[0];
	if (explicit) return routeTitles[explicit];

	const match = adminNavItems
		.filter((item) => isNavItemActive(pathname, item.href))
		.sort((a, b) => b.href.length - a.href.length)[0];
	return match ? match.title : 'Dashboard';
}
