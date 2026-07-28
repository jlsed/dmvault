<script lang="ts">
	import LandingNavBar from '$lib/components/landing/LandingNavBar.svelte';

	let { children } = $props();
</script>

<LandingNavBar />

{@render children()}
