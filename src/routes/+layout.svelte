<script lang="ts">
	import './layout.css';
	import { ModeWatcher } from 'mode-watcher';
	import { Toaster } from '$lib/shadcn/components/ui/sonner';
	import dmvLogo from '$lib/assets/dmv-logo-light.svg';

	let { children } = $props();
</script>

<svelte:head><link rel="icon" href={dmvLogo} /></svelte:head>

<ModeWatcher />
<Toaster richColors closeButton />

{@render children()}
