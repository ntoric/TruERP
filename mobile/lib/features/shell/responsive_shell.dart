import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/permissions.dart';
import '../../core/auth/session_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/update/app_update.dart';
import '../update/update_dialog.dart';

class ShellDest {
  const ShellDest(this.label, this.icon, this.selectedIcon, this.location);
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// The branch's root route; decides whether the tab shows for a role.
  final String location;
}

/// One per shell branch, in branch order (see app_router.dart).
const _dests = [
  ShellDest(
    'Home',
    Icons.space_dashboard_outlined,
    Icons.space_dashboard_rounded,
    '/home',
  ),
  ShellDest(
    'Sales',
    Icons.receipt_long_outlined,
    Icons.receipt_long_rounded,
    '/tab/sales',
  ),
  ShellDest(
    'Purchases',
    Icons.shopping_bag_outlined,
    Icons.shopping_bag_rounded,
    '/tab/purchases',
  ),
  ShellDest(
    'Parties',
    Icons.groups_outlined,
    Icons.groups_rounded,
    '/tab/parties',
  ),
  ShellDest('More', Icons.apps_outlined, Icons.apps_rounded, '/more'),
];

/// Bottom navigation on phones, a navigation rail on tablets
/// (labels shown on wide screens).
class ResponsiveShell extends ConsumerWidget {
  const ResponsiveShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  void _go(int branch) =>
      shell.goBranch(branch, initialLocation: branch == shell.currentIndex);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    // Keying on the store makes every tab rebuild (and refetch) after a switch.
    final storeId = ref.watch(activeStoreIdProvider);
    // Keeps update checks running while signed in and opens the popup when
    // one is found. Compiled out of store builds.
    if (kInAppUpdates) {
      ref.listen(appUpdateProvider.select((s) => s.shouldPrompt), (_, ask) {
        if (!ask) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) promptForUpdate(context, ref);
        });
      });
    }
    final body = KeyedSubtree(key: ValueKey(storeId), child: shell);
    // Tabs the role can open, with their branch index.
    final user = ref.watch(currentUserProvider);
    final tabs = [
      for (final (i, d) in _dests.indexed)
        if (user?.canOpen(d.location) ?? false) (i, d),
    ];
    final selected = tabs.indexWhere((t) => t.$1 == shell.currentIndex);
    void select(int i) => _go(tabs[i].$1);
    final dests = [for (final t in tabs) t.$2];

    if (width < Breakpoints.compact) {
      return Scaffold(
        body: body,
        bottomNavigationBar: FluidNavBar(
          dests: dests,
          selectedIndex: selected,
          onSelected: select,
        ),
      );
    }

    final extended = width >= Breakpoints.expanded;
    return Scaffold(
      body: Row(
        children: [
          SafeArea(
            right: false,
            child: NavigationRail(
              extended: extended,
              minExtendedWidth: 200,
              selectedIndex: selected < 0 ? null : selected,
              onDestinationSelected: select,
              labelType: extended
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: Spacing.lg),
                child: extended
                    ? Row(
                        children: [
                          const _RailLogo(),
                          const SizedBox(width: Spacing.md),
                          Text(
                            'TruERP',
                            style: context.text.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      )
                    : const _RailLogo(),
              ),
              destinations: [
                for (final d in dests)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
              ],
            ),
          ),
          VerticalDivider(width: 1, color: context.colors.outlineVariant),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _RailLogo extends StatelessWidget {
  const _RailLogo();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      boxShadow: Shadows.sm(Theme.of(context).brightness == Brightness.dark),
    ),
    child: Image.asset('assets/logo.png', height: 28),
  );
}

/// Phone tab bar: frosted surface, a brand-gradient pill that glides to the
/// selected tab, and a springy icon pop. Mirrors [NavigationBar]'s API.
class FluidNavBar extends StatelessWidget {
  const FluidNavBar({
    super.key,
    required this.dests,
    required this.selectedIndex,
    required this.onSelected,
  });
  final List<ShellDest> dests;

  /// Index into [dests]; -1 hides the indicator.
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = context.colors.surface;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : Brand.crimson900).withValues(
              alpha: dark ? 0.4 : 0.06,
            ),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
        border: Border(
          top: BorderSide(
            color: context.colors.outlineVariant.withValues(alpha: 0.7),
            width: 0.6,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth / dests.length;
              return Stack(
                children: [
                  // Gliding indicator behind the selected icon.
                  if (selectedIndex >= 0)
                    AnimatedPositioned(
                      duration: Motion.slow,
                      curve: Curves.easeOutBack,
                      left: w * selectedIndex + (w - 56) / 2,
                      top: 8,
                      width: 56,
                      height: 32,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: Brand.buttonGradient,
                          borderRadius: BorderRadius.circular(Radii.pill),
                          boxShadow: Shadows.accent(strength: 0.75),
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      for (final (i, d) in dests.indexed)
                        Expanded(
                          child: _NavItem(
                            dest: d,
                            selected: i == selectedIndex,
                            onTap: () {
                              if (i != selectedIndex) {
                                HapticFeedback.selectionClick();
                              }
                              onSelected(i);
                            },
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.dest,
    required this.selected,
    required this.onTap,
  });
  final ShellDest dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = context.colors.onSurfaceVariant;
    return Semantics(
      selected: selected,
      button: true,
      label: dest.label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        highlightShape: BoxShape.circle,
        child: Column(
          children: [
            const SizedBox(height: 8),
            SizedBox(
              height: 32,
              child: Center(
                child: AnimatedScale(
                  scale: selected ? 1.08 : 1,
                  duration: Motion.medium,
                  curve: Motion.spring,
                  child: AnimatedSwitcher(
                    duration: Motion.fast,
                    child: Icon(
                      selected ? dest.selectedIcon : dest.icon,
                      key: ValueKey(selected),
                      size: 22,
                      color: selected ? Colors.white : muted,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            AnimatedDefaultTextStyle(
              duration: Motion.medium,
              curve: Motion.ease,
              style: context.text.labelSmall!.copyWith(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? context.colors.primary : muted,
                letterSpacing: 0.1,
              ),
              child: Text(dest.label, maxLines: 1),
            ),
          ],
        ),
      ),
    );
  }
}
