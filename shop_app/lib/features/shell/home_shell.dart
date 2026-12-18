import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/state/cart.dart';
import '../../core/state/orders.dart';
import '../../core/state/shops.dart';
import '../../core/theme/tokens.dart';
import '../../core/update/app_update.dart';
import '../update/update_ui.dart';

/// Floating navigation: Shop · Cart · Orders · Account. Refreshes open orders
/// whenever the app comes back to the foreground.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with SingleTickerProviderStateMixin {
  late final AppLifecycleListener _life;
  late final _fade = AnimationController(
    vsync: this,
    duration: Motion.medium,
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onResume: () {
        // Pick up store changes made by the super admin.
        ref.read(shopsProvider.notifier).refresh();
        ref.read(ordersProvider.notifier).refreshOpen();
      },
    );
  }

  @override
  void didUpdateWidget(HomeShell old) {
    super.didUpdateWidget(old);
    if (old.shell.currentIndex != widget.shell.currentIndex &&
        !MediaQuery.disableAnimationsOf(context)) {
      _fade.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _life.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cartCount = ref.watch(cartProvider).length;
    final updates = ref.watch(unseenUpdatesProvider);
    // Offer an update once per launch, and only over the main tabs — never
    // in the middle of checkout.
    final offer = ref.watch(appUpdateProvider.select((u) => u.shouldPrompt));
    if (offer && (ModalRoute.of(context)?.isCurrent ?? false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) promptForUpdate(context, ref);
      });
    }
    final ease = CurvedAnimation(parent: _fade, curve: Motion.curve);
    return Scaffold(
      extendBody: true,
      body: FadeTransition(
        opacity: Tween(begin: 0.0, end: 1.0).animate(ease),
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.015),
            end: Offset.zero,
          ).animate(ease),
          child: widget.shell,
        ),
      ),
      bottomNavigationBar: _FloatingNav(
        index: widget.shell.currentIndex,
        onTap: (i) {
          HapticFeedback.selectionClick();
          widget.shell.goBranch(
            i,
            initialLocation: i == widget.shell.currentIndex,
          );
        },
        items: [
          const _NavItem(
            Icons.storefront_outlined,
            Icons.storefront_rounded,
            'Shop',
          ),
          _NavItem(
            Icons.shopping_cart_outlined,
            Icons.shopping_cart_rounded,
            'Cart',
            badge: cartCount,
          ),
          _NavItem(
            Icons.receipt_long_outlined,
            Icons.receipt_long_rounded,
            'Orders',
            badge: updates,
          ),
          const _NavItem(
            Icons.person_outline_rounded,
            Icons.person_rounded,
            'Account',
          ),
        ],
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.icon, this.activeIcon, this.label, {this.badge = 0});
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badge;
}

/// Frosted bar whose brand pill slides between tabs.
class _FloatingNav extends StatelessWidget {
  const _FloatingNav({
    required this.index,
    required this.items,
    required this.onTap,
  });
  final int index;
  final List<_NavItem> items;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final move = still ? Duration.zero : const Duration(milliseconds: 360);
    final radius = BorderRadius.circular(26);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: Shadows.floating(t.brightness),
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    height: 68,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: scheme.surface.withValues(alpha: 0.88),
                      borderRadius: radius,
                      border: Border.all(color: scheme.outline),
                    ),
                    child: Stack(
                      children: [
                        AnimatedAlign(
                          duration: move,
                          curve: Curves.easeOutBack,
                          alignment: Alignment(
                            -1 + 2 * index / (items.length - 1),
                            0,
                          ),
                          child: FractionallySizedBox(
                            widthFactor: 1 / items.length,
                            heightFactor: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: Brand.buttonGradient,
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                          ),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < items.length; i++)
                              Expanded(child: _tab(context, i)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, int i) {
    final t = Theme.of(context);
    final item = items[i];
    final on = i == index;
    final fg = on ? Colors.white : t.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(i),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: item.badge > 0,
              label: Text('${item.badge}'),
              backgroundColor: on ? Colors.white : Brand.crimson600,
              textColor: on ? Brand.crimson700 : Colors.white,
              child: Icon(on ? item.activeIcon : item.icon, color: fg),
            ),
            const SizedBox(height: 2),
            // Four fixed tabs: keep labels on one line at large text sizes.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                item.label,
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.2),
                style: t.textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
