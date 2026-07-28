<script lang="ts">
	import { enhance } from '$app/forms';
	import { Button } from '$lib/shadcn/components/ui/button';
	import type { PageProps } from './$types';

	let { data }: PageProps = $props();
</script>

<div class="flex min-h-[calc(100svh-4rem)] flex-col items-center justify-center gap-4 p-8">
	<h1 class="text-2xl font-bold">Dashboard</h1>
	<p class="text-muted-foreground">
		Signed in as <span class="font-medium text-foreground">{data.user?.email}</span>
	</p>
	<p class="text-sm text-muted-foreground">
		Full dashboard coming soon — this stub exists to verify the auth flow.
	</p>
	<form method="POST" action="?/logout" use:enhance>
		<Button type="submit" variant="outline">Log Out</Button>
	</form>
</div>
