<script lang="ts">
	import * as Dialog from '$lib/shadcn/components/ui/dialog';
	import { Badge } from '$lib/shadcn/components/ui/badge';
	import { Spinner } from '$lib/shadcn/components/ui/spinner';
	import { IconUsers } from '@tabler/icons-svelte';
	import { createBrowserSupabaseClient } from '$lib/services/supabase/client';
	import { formatDate, formatName } from '$lib/utils/formatter';
	import type { ApplicationFile, KeyDirectoryEntry } from '../types';
	import { fetchAccessList, fetchKeyDirectory, type AccessEntry } from '../crypto/share';

	interface Props {
		open: boolean;
		file: ApplicationFile | null;
		onClose: () => void;
	}

	interface AccessRow {
		name: string;
		role: string;
		grantedAt: string;
	}

	let { open = $bindable(false), file, onClose }: Props = $props();

	let loading = $state(false);
	let rows = $state<AccessRow[] | null>(null);

	$effect(() => {
		if (open && file && rows === null && !loading) {
			loading = true;
			void load(file.file_id).then((r) => {
				rows = r;
				loading = false;
			});
		}
		if (!open) {
			rows = null;
			loading = false;
		}
	});

	async function load(fileId: string): Promise<AccessRow[]> {
		const supabase = createBrowserSupabaseClient();
		const [access, directory] = await Promise.all([
			fetchAccessList(supabase, fileId),
			fetchKeyDirectory(supabase)
		]);
		const byId = new Map<string, KeyDirectoryEntry>(directory.map((d) => [d.user_id, d]));
		return access.map((entry: AccessEntry) => {
			const user = byId.get(entry.user_id);
			return {
				name: user
					? formatName(user.first_name ?? '', user.middle_name, user.last_name ?? '')
					: 'Unknown user',
				role: user?.role ?? 'N/A',
				grantedAt: formatDate(entry.created_at)
			};
		});
	}

	function handleOpenChange(isOpen: boolean): void {
		open = isOpen;
		if (!isOpen) onClose();
	}
</script>

<Dialog.Root {open} onOpenChange={handleOpenChange}>
	<Dialog.Content class="sm:max-w-md">
		<Dialog.Header>
			<Dialog.Title class="flex items-center gap-2">
				<IconUsers class="size-5" />
				File Access
			</Dialog.Title>
			<Dialog.Description>
				Users holding a wrapped key for <span class="font-medium">{file?.file_name}</span>. Only
				they can decrypt it.
			</Dialog.Description>
		</Dialog.Header>

		<div class="mt-2">
			{#if loading || rows === null}
				<div class="flex items-center gap-2 py-6 text-sm text-muted-foreground">
					<Spinner class="size-4" /> Loading access list…
				</div>
			{:else if rows.length === 0}
				<p class="py-4 text-sm text-muted-foreground">No one has access to this file.</p>
			{:else}
				<ul class="max-h-64 space-y-1 overflow-y-auto rounded-md border p-2">
					{#each rows as row (row.name + row.grantedAt)}
						<li class="flex items-center gap-2 px-1 py-1 text-sm">
							<span class="truncate">{row.name}</span>
							<Badge variant="secondary" class="ml-auto shrink-0 text-xs">{row.role}</Badge>
							<span class="shrink-0 text-xs text-muted-foreground">{row.grantedAt}</span>
						</li>
					{/each}
				</ul>
			{/if}
		</div>
	</Dialog.Content>
</Dialog.Root>
