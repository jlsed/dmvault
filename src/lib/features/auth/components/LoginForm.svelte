<script lang="ts">
	import { untrack } from 'svelte';
	import { superForm, type SuperValidated } from 'sveltekit-superforms';
	import * as Field from '$lib/shadcn/components/ui/field';
	import * as Alert from '$lib/shadcn/components/ui/alert';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Input } from '$lib/shadcn/components/ui/input';
	import { Spinner } from '$lib/shadcn/components/ui/spinner';
	import { IconAlertCircle } from '@tabler/icons-svelte';
	import type { LoginFormData } from '../types';

	let { form: validated }: { form: SuperValidated<LoginFormData> } = $props();

	const { form, errors, enhance, submitting, message } = superForm(untrack(() => validated));
</script>

<div class="mx-auto w-full max-w-sm flex flex-col gap-6">
	{#if $message}
		<Alert.Root variant="destructive">
			<IconAlertCircle />
			<Alert.Description>{$message}</Alert.Description>
		</Alert.Root>
	{/if}

	<form method="POST" action="/login?/login" use:enhance>
		<Field.Group>
			<div class="flex flex-col items-center gap-2 text-center">
				<h1 class="text-2xl font-bold tracking-tight">DMVault</h1>
			</div>

			<Field.Field data-invalid={$errors.email ? true : undefined}>
				<Field.Label for="email">Email</Field.Label>
				<Input
					type="email"
					name="email"
					id="email"
					bind:value={$form.email}
					placeholder="m@example.com"
					aria-invalid={$errors.email ? true : undefined}
				/>
				{#if $errors.email}
					<Field.Error>{$errors.email[0]}</Field.Error>
				{/if}
			</Field.Field>

			<Field.Field data-invalid={$errors.password ? true : undefined}>
				<div class="flex items-center justify-between">
					<Field.Label for="password">Password</Field.Label>
					<a
						href="/forgot-password"
						class="text-sm font-medium text-primary hover:underline"
					>
						Forgot password?
					</a>
				</div>
				<Input
					type="password"
					name="password"
					id="password"
					bind:value={$form.password}
					placeholder="Enter your password"
					aria-invalid={$errors.password ? true : undefined}
				/>
				{#if $errors.password}
					<Field.Error>{$errors.password[0]}</Field.Error>
				{/if}
			</Field.Field>

			<Field.Field>
				<Button type="submit" disabled={$submitting} class="w-full">
					{#if $submitting}
						<Spinner data-icon="inline-start" />
						Logging in...
					{:else}
						Log In
					{/if}
				</Button>
			</Field.Field>
		</Field.Group>
	</form>
</div>

