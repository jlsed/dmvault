<script lang="ts">
	import './layout.css';
	import dmvLogo from '$lib/assets/dmv-logo-light.svg';
	import LandingNavBar from '$lib/components/landing/LandingNavBar.svelte';

	let { children } = $props();
</script>

<svelte:head><link rel="icon" href={dmvLogo} /></svelte:head>

<LandingNavBar />

{@render children()}
