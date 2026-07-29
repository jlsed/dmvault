<script lang="ts">
	import phoneFormats from '$lib/constants/phone_format.json';
	import * as Popover from '$lib/shadcn/components/ui/popover';
	import { Input } from '$lib/shadcn/components/ui/input';
	import { ChevronDown, Search } from '@lucide/svelte';

	interface PhoneFormat {
		name: string;
		code: string;
		dial_code: string;
		mask: string;
		digits: number;
		formatted_length: number;
	}

	const countries: PhoneFormat[] = phoneFormats as PhoneFormat[];

	interface Props {
		value?: string;
		dialCode?: string;
		id?: string;
		name?: string;
		disabled?: boolean;
		required?: boolean;
		placeholder?: string;
		class?: string;
	}

	let {
		value = $bindable(''),
		dialCode = $bindable('+63'),
		id,
		name,
		disabled = false,
		required = false,
		placeholder,
		class: className = ''
	}: Props = $props();

	let open = $state(false);
	let searchQuery = $state('');
	let flagFailedMap = $state<Record<string, boolean>>({});

	const defaultCountry = countries.find((c) => c.dial_code === '+63') ?? countries[0];

	let activeCountry = $state<PhoneFormat>(
		countries.find((c) => c.dial_code === dialCode) ?? defaultCountry
	);

	// Sync activeCountry when dialCode changes
	$effect(() => {
		const match = countries.find((c) => c.dial_code === dialCode);
		if (match) {
			activeCountry = match;
		}
	});

	const filteredCountries = $derived(
		countries.filter(
			(c) =>
				c.name.toLowerCase().includes(searchQuery.toLowerCase()) ||
				c.dial_code.includes(searchQuery) ||
				c.code.toLowerCase().includes(searchQuery.toLowerCase())
		)
	);

	function formatPhone(raw: string, mask: string): string {
		const digits = raw.replace(/\D/g, '');
		let result = '';
		let di = 0;
		for (let i = 0; i < mask.length && di < digits.length; i++) {
			if (mask[i] === '#') {
				result += digits[di++];
			} else {
				result += mask[i];
			}
		}
		return result;
	}

	function selectCountry(country: PhoneFormat) {
		activeCountry = country;
		dialCode = country.dial_code;
		value = formatPhone(value, country.mask);
		open = false;
		searchQuery = '';
	}

	function onInput(e: Event) {
		const input = e.currentTarget as HTMLInputElement;
		const formatted = formatPhone(input.value, activeCountry.mask);
		value = formatted;
	}
</script>

<div
	class="flex w-full items-center rounded-md border border-input bg-background shadow-xs focus-within:ring-2 focus-within:ring-ring focus-within:ring-offset-2 {className}"
>
	<!-- Country Selector Popover -->
	<Popover.Root bind:open>
		<Popover.Trigger>
			{#snippet child({ props })}
				<button
					{...props}
					type="button"
					{disabled}
					class="flex h-9 shrink-0 items-center gap-1.5 rounded-l-md border-r bg-transparent px-3 text-xs font-medium text-foreground transition-colors hover:bg-muted focus:outline-hidden disabled:pointer-events-none disabled:opacity-50"
				>
					{#if !flagFailedMap[activeCountry.code]}
						<img
							src="https://flagcdn.com/w20/{activeCountry.code.toLowerCase()}.png"
							width="18"
							height="13"
							alt={activeCountry.code}
							class="rounded-xs object-cover"
							onerror={() => (flagFailedMap[activeCountry.code] = true)}
						/>
					{:else}
						<span class="text-xs font-semibold">{activeCountry.code}</span>
					{/if}
					<span class="font-mono text-xs text-muted-foreground">{activeCountry.dial_code}</span>
					<ChevronDown class="size-3 text-muted-foreground transition-transform duration-200" />
				</button>
			{/snippet}
		</Popover.Trigger>
		<Popover.Content side="bottom" align="start" class="w-72 p-2 shadow-md">
			<div class="relative mb-2">
				<Search class="absolute top-1/2 left-2.5 size-3.5 -translate-y-1/2 text-muted-foreground" />
				<Input
					type="text"
					placeholder="Search country or code..."
					bind:value={searchQuery}
					class="h-8 pl-8 text-xs"
				/>
			</div>
			<div class="max-h-56 space-y-0.5 overflow-y-auto pr-1 text-xs">
				{#each filteredCountries as country (country.code)}
					<button
						type="button"
						class="flex w-full items-center gap-2 rounded-sm px-2 py-1.5 text-left text-xs transition-colors hover:bg-accent hover:text-accent-foreground {activeCountry.code ===
						country.code
							? 'bg-accent font-semibold text-accent-foreground'
							: ''}"
						onclick={() => selectCountry(country)}
					>
						{#if !flagFailedMap[country.code]}
							<img
								src="https://flagcdn.com/w20/{country.code.toLowerCase()}.png"
								width="18"
								height="13"
								alt={country.code}
								class="rounded-xs object-cover"
								onerror={() => (flagFailedMap[country.code] = true)}
							/>
						{:else}
							<span class="w-4 text-center text-[10px] font-bold">{country.code}</span>
						{/if}
						<span class="w-10 shrink-0 font-mono text-muted-foreground">{country.dial_code}</span>
						<span class="truncate">{country.name}</span>
					</button>
				{/each}
				{#if filteredCountries.length === 0}
					<div class="py-4 text-center text-xs text-muted-foreground">No countries found</div>
				{/if}
			</div>
		</Popover.Content>
	</Popover.Root>

	<!-- Phone Number Input -->
	<input
		{id}
		{name}
		type="tel"
		placeholder={placeholder ?? activeCountry.mask.replace(/#/g, '0')}
		maxlength={activeCountry.formatted_length}
		class="flex h-9 w-full rounded-r-md bg-transparent px-3 text-sm placeholder:text-muted-foreground focus:outline-hidden disabled:cursor-not-allowed disabled:opacity-50"
		{disabled}
		{required}
		bind:value
		oninput={onInput}
	/>
</div>
