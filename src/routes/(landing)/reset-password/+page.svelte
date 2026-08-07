<script lang="ts">
	import ResetPasswordForm from '$lib/features/auth/components/ResetPasswordForm.svelte';
	import type { PageProps } from './$types';

	let { data }: PageProps = $props();
</script>

<div
	class="flex min-h-[calc(100svh-4rem)] w-full flex-col items-center justify-center gap-6 bg-muted/40 p-6 md:p-10"
>
	<div class="w-full max-w-sm">
		<ResetPasswordForm
			form={data.form}
			hasRecoveryKey={data.hasRecoveryKey}
			recoveryData={data.recoveryData}
		/>
	</div>
</div>
