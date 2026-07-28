<script lang="ts">
	import AdminNavBar from '$lib/components/admin/AdminNavBar.svelte';
	import AppSidebar from '$lib/components/admin/AppSidebar.svelte';
	import * as Sidebar from '$lib/shadcn/components/ui/sidebar';
	import type { LayoutProps } from './$types';

	let { data, children }: LayoutProps = $props();
</script>

<Sidebar.Provider>
	<AppSidebar />
	<Sidebar.Inset>
		<AdminNavBar user={data.user} profile={data.profile} />
		<main class="flex flex-1 flex-col gap-4 p-4 md:p-6">
			{@render children()}
		</main>
	</Sidebar.Inset>
</Sidebar.Provider>
