<script lang="ts">
	import { enhance } from '$app/forms';
	import * as Alert from '$lib/shadcn/components/ui/alert';
	import * as Field from '$lib/shadcn/components/ui/field';
	import * as InputOTP from '$lib/shadcn/components/ui/input-otp';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Spinner } from '$lib/shadcn/components/ui/spinner';
	import { IconAlertCircle, IconMail, IconShieldCheck } from '@tabler/icons-svelte';
	import type { PageProps } from './$types';

	let { data }: PageProps = $props();

	let method = $state<'authenticator' | 'email'>('authenticator');
	let code = $state('');
	let isSubmitting = $state(false);
	let sending = $state(false);
	let codeSent = $state(false);
	let errorMessage = $state('');

	function switchToEmail() {
		method = 'email';
		code = '';
		codeSent = false;
		errorMessage = '';
	}

	function switchToAuthenticator() {
		method = 'authenticator';
		code = '';
		codeSent = false;
		errorMessage = '';
	}
</script>

<div
	class="flex min-h-[calc(100svh-4rem)] w-full flex-col items-center justify-center gap-6 bg-muted/40 p-6 md:p-10"
>
	<div class="flex w-full max-w-sm flex-col gap-6">
		<div class="flex flex-col items-center gap-2 text-center">
			{#if method === 'authenticator'}
				<IconShieldCheck class="size-8 text-primary" />
				<h1 class="text-2xl font-bold tracking-tight">Two-Factor Verification</h1>
				<p class="text-sm text-muted-foreground">
					Enter the 6-digit code from your authenticator app to continue.
				</p>
			{:else}
				<IconMail class="size-8 text-primary" />
				<h1 class="text-2xl font-bold tracking-tight">Verify by Email</h1>
				<p class="text-sm text-muted-foreground">
					We'll send a 6-digit code to {data.email ?? 'your email'} to confirm it's you.
				</p>
			{/if}
		</div>

		{#if errorMessage}
			<Alert.Root variant="destructive">
				<IconAlertCircle />
				<Alert.Description>{errorMessage}</Alert.Description>
			</Alert.Root>
		{/if}

		{#if method === 'authenticator'}
			<form
				method="POST"
				action="?/verify"
				use:enhance={() => {
					isSubmitting = true;
					errorMessage = '';
					return async ({ result, update }) => {
						isSubmitting = false;
						if (result.type === 'failure') {
							errorMessage = (result.data as { error?: string })?.error ?? 'Verification failed.';
						}
						update();
					};
				}}
			>
				<Field.Group>
					<input type="hidden" name="factorId" value={data.factorId} />

					<Field.Field>
						<Field.Label for="totp_code" class="mx-auto">Verification Code</Field.Label>
						<InputOTP.Root
							maxlength={6}
							id="totp_code"
							name="code"
							bind:value={code}
							disabled={isSubmitting}
							class="justify-center gap-4"
						>
							{#snippet children({ cells })}
								<InputOTP.Group
									class="gap-2.5 *:data-[slot=input-otp-slot]:h-16 *:data-[slot=input-otp-slot]:w-12 *:data-[slot=input-otp-slot]:rounded-md *:data-[slot=input-otp-slot]:border *:data-[slot=input-otp-slot]:text-xl"
								>
									{#each cells.slice(0, 3) as cell (cell)}
										<InputOTP.Slot {cell} />
									{/each}
								</InputOTP.Group>
								<InputOTP.Separator />
								<InputOTP.Group
									class="gap-2.5 *:data-[slot=input-otp-slot]:h-16 *:data-[slot=input-otp-slot]:w-12 *:data-[slot=input-otp-slot]:rounded-md *:data-[slot=input-otp-slot]:border *:data-[slot=input-otp-slot]:text-xl"
								>
									{#each cells.slice(3, 6) as cell (cell)}
										<InputOTP.Slot {cell} />
									{/each}
								</InputOTP.Group>
							{/snippet}
						</InputOTP.Root>
					</Field.Field>

					<Field.Field>
						<Button
							type="submit"
							disabled={isSubmitting || code.length !== 6}
							class="w-full"
							size="lg"
						>
							{#if isSubmitting}
								<Spinner data-icon="inline-start" />
								Verifying...
							{:else}
								Verify & Log In
							{/if}
						</Button>
					</Field.Field>
				</Field.Group>
			</form>

			<button
				type="button"
				onclick={switchToEmail}
				class="text-center text-sm font-medium text-primary hover:underline"
			>
				Other way to verify
			</button>
		{:else}
			<form
				method="POST"
				action="?/sendCode"
				use:enhance={() => {
					sending = true;
					errorMessage = '';
					return async ({ result, update }) => {
						sending = false;
						if (result.type === 'failure') {
							errorMessage =
								(result.data as { error?: string })?.error ?? 'Could not send the code.';
						} else {
							codeSent = true;
						}
						update();
					};
				}}
			>
				<Field.Group>
					<Field.Field>
						<Button type="submit" disabled={sending} class="w-full" size="lg">
							{#if sending}
								<Spinner data-icon="inline-start" />
								Sending code...
							{:else}
								Send code to my email
							{/if}
						</Button>
					</Field.Field>
				</Field.Group>
			</form>

			{#if codeSent}
				<form
					method="POST"
					action="?/verifyCode"
					use:enhance={() => {
						isSubmitting = true;
						errorMessage = '';
						return async ({ result, update }) => {
							isSubmitting = false;
							if (result.type === 'failure') {
								errorMessage = (result.data as { error?: string })?.error ?? 'Verification failed.';
							}
							update();
						};
					}}
				>
					<Field.Group>
						<Field.Field>
							<Field.Label for="email_code" class="mx-auto">Verification Code</Field.Label>
							<InputOTP.Root
								maxlength={6}
								id="email_code"
								name="code"
								bind:value={code}
								disabled={isSubmitting}
								class="justify-center gap-4"
							>
								{#snippet children({ cells })}
									<InputOTP.Group
										class="gap-2.5 *:data-[slot=input-otp-slot]:h-16 *:data-[slot=input-otp-slot]:w-12 *:data-[slot=input-otp-slot]:rounded-md *:data-[slot=input-otp-slot]:border *:data-[slot=input-otp-slot]:text-xl"
									>
										{#each cells.slice(0, 3) as cell (cell)}
											<InputOTP.Slot {cell} />
										{/each}
									</InputOTP.Group>
									<InputOTP.Separator />
									<InputOTP.Group
										class="gap-2.5 *:data-[slot=input-otp-slot]:h-16 *:data-[slot=input-otp-slot]:w-12 *:data-[slot=input-otp-slot]:rounded-md *:data-[slot=input-otp-slot]:border *:data-[slot=input-otp-slot]:text-xl"
									>
										{#each cells.slice(3, 6) as cell (cell)}
											<InputOTP.Slot {cell} />
										{/each}
									</InputOTP.Group>
								{/snippet}
							</InputOTP.Root>
						</Field.Field>

						<Field.Field>
							<Button
								type="submit"
								disabled={isSubmitting || code.length !== 6}
								class="w-full"
								size="lg"
							>
								{#if isSubmitting}
									<Spinner data-icon="inline-start" />
									Verifying...
								{:else}
									Verify & Log In
								{/if}
							</Button>
						</Field.Field>
					</Field.Group>
				</form>
			{/if}

			<button
				type="button"
				onclick={switchToAuthenticator}
				class="text-center text-sm font-medium text-primary hover:underline"
			>
				Back to authenticator app
			</button>
		{/if}
	</div>
</div>
