<script lang="ts">
	import type { PageProps } from './$types';

	let { data }: PageProps = $props();
</script>

<div class="flex flex-col gap-2">
	<h2 class="font-heading text-2xl font-bold">Dashboard</h2>
	<p class="text-muted-foreground">
		Signed in as <span class="font-medium text-foreground">{data.user?.email}</span>
	</p>
	<p class="text-sm text-muted-foreground">
		Full dashboard coming soon — this stub exists to verify the admin layout.
	</p>
</div>
