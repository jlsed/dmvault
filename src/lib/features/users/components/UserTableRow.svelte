<script lang="ts">
	import * as Table from '$lib/shadcn/components/ui/table';
	import * as DropdownMenu from '$lib/shadcn/components/ui/dropdown-menu';
	import { Button } from '$lib/shadcn/components/ui/button';
	import { Badge } from '$lib/shadcn/components/ui/badge';
	import UserStatusBadge from './UserStatusBadge.svelte';
	import { getUserDisplayName, type AdminUser } from '../types';
	import { formatDate } from '$lib/utils/formatter';
	import { goto } from '$app/navigation';
	import { IconDotsVertical, IconEye, IconId, IconKey } from '@tabler/icons-svelte';

	interface Props {
		user: AdminUser;
		onQuickView: (user: AdminUser) => void;
		/** Caller holds permissions.manage → shows the Edit Access entry point. */
		canManageAccess?: boolean;
	}

	let { user, onQuickView, canManageAccess = false }: Props = $props();
</script>

<Table.Row
	class="cursor-pointer transition-colors"
	tabindex={0}
	onclick={() => onQuickView(user)}
	onkeydown={(e: KeyboardEvent) => {
		if (e.key === 'Enter' || e.key === ' ') {
			e.preventDefault();
			onQuickView(user);
		}
	}}
>
	<Table.Cell class="whitespace-nowrap">
		<div class="flex flex-col">
			<span class="font-medium">{getUserDisplayName(user)}</span>
			{#if user.middle_name}
				<span class="text-xs text-muted-foreground">{user.middle_name}</span>
			{/if}
		</div>
	</Table.Cell>
	<Table.Cell class="whitespace-nowrap text-muted-foreground">{user.email ?? 'N/A'}</Table.Cell>
	<Table.Cell>
		<Badge variant="outline">{user.role}</Badge>
	</Table.Cell>
	<Table.Cell><UserStatusBadge {user} /></Table.Cell>
	<Table.Cell class="whitespace-nowrap text-muted-foreground">
		{formatDate(user.created_at)}
	</Table.Cell>
	<Table.Cell class="w-10 text-right" onclick={(e: MouseEvent) => e.stopPropagation()}>
		<DropdownMenu.Root>
			<DropdownMenu.Trigger>
				{#snippet child({ props })}
					<Button {...props} variant="ghost" size="icon" aria-label="User actions">
						<IconDotsVertical />
					</Button>
				{/snippet}
			</DropdownMenu.Trigger>
			<DropdownMenu.Content align="end" class="w-56">
				<DropdownMenu.Group>
					<DropdownMenu.Item onclick={() => onQuickView(user)}>
						<IconEye /> Quick View
					</DropdownMenu.Item>
					<DropdownMenu.Item onclick={() => goto(`/users/${user.user_id}`)}>
						<IconId /> Open Profile
					</DropdownMenu.Item>
					{#if canManageAccess}
						<DropdownMenu.Item onclick={() => goto(`/users/${user.user_id}/permissions`)}>
							<IconKey /> Edit Access
						</DropdownMenu.Item>
					{/if}
				</DropdownMenu.Group>
			</DropdownMenu.Content>
		</DropdownMenu.Root>
	</Table.Cell>
</Table.Row>
