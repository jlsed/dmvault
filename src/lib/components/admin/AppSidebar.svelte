<script lang="ts">
	import { page } from '$app/state';
	import dmvLogoDark from '$lib/assets/dmv-logo.svg';
	import dmvLogoLight from '$lib/assets/dmv-logo-light.svg';
	import { adminNav, isNavItemActive } from '$lib/constants/navigation';
	import * as Sidebar from '$lib/shadcn/components/ui/sidebar';
	import { IconShieldLock } from '@tabler/icons-svelte';
</script>

<Sidebar.Root collapsible="icon">
	<Sidebar.Header>
		<Sidebar.Menu>
			<Sidebar.MenuItem>
				<Sidebar.MenuButton size="lg" tooltipContent="DMVault - Management System">
					{#snippet child({ props })}
						<a href="/dashboard" {...props}>
							<img src={dmvLogoDark} alt="DMVault" class="size-8 object-contain dark:hidden" />
							<img
								src={dmvLogoLight}
								alt="DMVault"
								class="hidden size-8 object-contain dark:block"
							/>
							<span class="flex flex-col leading-tight">
								<span class="font-heading font-semibold">DMVault</span>
								<span class="text-xs text-muted-foreground">Management System</span>
							</span>
						</a>
					{/snippet}
				</Sidebar.MenuButton>
			</Sidebar.MenuItem>
		</Sidebar.Menu>
	</Sidebar.Header>

	<Sidebar.Content>
		{#each adminNav as group (group.label)}
			<Sidebar.Group>
				<Sidebar.GroupLabel>{group.label}</Sidebar.GroupLabel>
				<Sidebar.GroupContent>
					<Sidebar.Menu>
						{#each group.items as item (item.href)}
							<Sidebar.MenuItem>
								<Sidebar.MenuButton
									isActive={isNavItemActive(page.url.pathname, item.href)}
									tooltipContent={item.title}
								>
									{#snippet child({ props })}
										<a href={item.href} {...props}>
											<item.icon />
											<span>{item.title}</span>
										</a>
									{/snippet}
								</Sidebar.MenuButton>
							</Sidebar.MenuItem>
						{/each}
					</Sidebar.Menu>
				</Sidebar.GroupContent>
			</Sidebar.Group>
		{/each}
	</Sidebar.Content>

	<Sidebar.Footer>
		<div
			class="flex items-center gap-2 rounded-xl border border-sidebar-border p-3 group-data-[collapsible=icon]:hidden"
		>
			<IconShieldLock class="size-4 shrink-0 text-sidebar-primary" />
			<div class="flex flex-col leading-tight">
				<span class="text-xs font-medium">Zero-knowledge encryption</span>
				<span class="text-xs text-muted-foreground">AES-256-GCM at rest</span>
			</div>
		</div>
	</Sidebar.Footer>
	<Sidebar.Rail />
</Sidebar.Root>
