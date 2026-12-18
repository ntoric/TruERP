import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/state/buyers.dart';
import '../../core/state/shops.dart';
import '../../core/theme/tokens.dart';
import '../../shared/fluid.dart';
import '../../shared/widgets.dart';
import '../catalog/catalog_screen.dart';
import '../orders/order_actions.dart';
import '../update/update_ui.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final shops = ref.watch(shopsProvider);
    final shop = ref.watch(activeShopProvider).value;
    final active = shops.active;
    final book = ref.watch(buyersProvider);
    final theme = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          Spacing.lg,
          Spacing.sm,
          Spacing.lg,
          Spacing.xl + bottomInset(context),
        ),
        children: [
          if (active != null) ...[
            BrandBackdrop(
              radius: BorderRadius.circular(Radii.sheet),
              shadow: t.brightness == Brightness.light,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(21),
                      ),
                      child: ShopLogo(active.logoUrl, size: 58),
                    ),
                    const SizedBox(width: Spacing.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            active.name,
                            style: t.textTheme.titleLarge?.copyWith(
                              color: Colors.white,
                              fontSize: 20,
                            ),
                          ),
                          if (active.location.isNotEmpty)
                            Text(
                              active.location,
                              style: t.textTheme.bodyMedium?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          if (shops.canSwitch)
                            const SizedBox(height: Spacing.sm),
                          if (shops.canSwitch)
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.18,
                                ),
                              ),
                              onPressed: () => showShopSwitcher(context),
                              child: const Text('Switch'),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SectionLabel('Store'),
            Card(
              child: Column(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: Spacing.lg,
                      vertical: Spacing.xs,
                    ),
                    leading: const IconTile(Icons.support_agent_rounded),
                    title: const Text('Contact seller'),
                    subtitle: Text(
                      [
                        shop?.contactPhone ?? '',
                        shop?.contactEmail ?? '',
                      ].where((e) => e.isNotEmpty).join(' · '),
                    ),
                    onTap: () => contactSeller(context, ref, active.slug),
                  ),
                  if ((shop?.terms ?? '').trim().isNotEmpty)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: Spacing.lg,
                        vertical: Spacing.xs,
                      ),
                      leading: const IconTile(Icons.gavel_outlined),
                      title: const Text('Seller terms'),
                      onTap: () => showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text('Terms of ${shop!.name}'),
                          content: SingleChildScrollView(
                            child: Text(shop.terms.trim()),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Close'),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SectionLabel('Ordering for'),
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: Spacing.lg,
                  vertical: Spacing.xs,
                ),
                leading: book.active == null
                    ? const IconTile(Icons.business_outlined)
                    : BusinessAvatar(book.active!.name),
                title: Text(book.active?.name ?? 'No business selected'),
                subtitle: Text('${book.buyers.length} saved for this store'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/businesses'),
              ),
            ),
          ],
          const SectionLabel('App'),
          const UpdateTile(),
          Card(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(Spacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          IconTile(Icons.dark_mode_outlined),
                          SizedBox(width: Spacing.lg),
                          Text('Theme'),
                        ],
                      ),
                      const SizedBox(height: Spacing.md),
                      SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('Auto'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('Light'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('Dark'),
                          ),
                        ],
                        selected: {theme},
                        onSelectionChanged: (s) =>
                            ref.read(themeModeProvider.notifier).set(s.first),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.lg),
          Center(
            child: Text(
              'Your cart, businesses and order history are stored on this phone.',
              style: t.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
