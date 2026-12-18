import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/models.dart';
import '../../core/state/orders.dart';
import '../../core/state/shops.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../shared/fluid.dart';
import '../../shared/widgets.dart';
import 'order_actions.dart';

enum OrderFilter {
  active('Active'),
  delivered('Delivered'),
  cancelled('Cancelled'),
  all('All');

  const OrderFilter(this.label);
  final String label;

  bool matches(OrderStatus s) => switch (this) {
    active => s.isOpen,
    delivered => s == OrderStatus.delivered,
    cancelled => s == OrderStatus.cancelled,
    all => true,
  };
}

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  OrderFilter _filter = OrderFilter.active;
  bool _allShops = true;
  bool _syncing = false;
  final _seen = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  Future<void> _sync({bool force = false}) async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final r = await ref.read(ordersProvider.notifier).refreshOpen(force: force);
    if (!mounted) return;
    setState(() => _syncing = false);
    if (force && r.error != null) {
      showSnack(context, r.error!, error: true);
    } else if (r.updated > 0) {
      showSnack(
        context,
        '${r.updated} order${r.updated == 1 ? '' : 's'} updated',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(ordersProvider);
    final shops = ref.watch(shopsProvider);
    // The store filter only makes sense when buyers can switch stores.
    final multiShop = shops.canSwitch;
    final mixedHistory = all.map((o) => o.slug).toSet().length > 1;
    final scoped = multiShop && !_allShops
        ? all.where((o) => o.slug == shops.active?.slug).toList()
        : all;
    final orders = scoped.where((o) => _filter.matches(o.status)).toList();
    final counts = {
      for (final f in OrderFilter.values)
        f: scoped.where((o) => f.matches(o.status)).length,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('My orders'),
        actions: [
          if (_syncing)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              tooltip: 'Refresh',
              onPressed: () => _sync(force: true),
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: bottomInset(context)),
        child: FilledButton.icon(
          onPressed: () async {
            final key = await showTrackOrderSheet(context);
            if (key != null && context.mounted) {
              context.push('/orders/${Uri.encodeComponent(key)}');
            }
          },
          icon: const Icon(Icons.manage_search_rounded),
          label: const Text('Track order'),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => _sync(force: true),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SizedBox(
                height: 60,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.lg,
                    vertical: 10,
                  ),
                  children: [
                    for (final f in OrderFilter.values)
                      Padding(
                        padding: const EdgeInsets.only(right: Spacing.sm),
                        child: PillChip(
                          label: f.label,
                          count: counts[f]!,
                          selected: _filter == f,
                          onTap: () => setState(() => _filter = f),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (multiShop)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.lg,
                    0,
                    Spacing.lg,
                    Spacing.sm,
                  ),
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: [
                      const ButtonSegment(
                        value: true,
                        label: Text('All stores'),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text(
                          shops.active?.name ?? 'This store',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    selected: {_allShops},
                    onSelectionChanged: (s) =>
                        setState(() => _allShops = s.first),
                  ),
                ),
              ),
            if (orders.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: EdgeInsets.only(bottom: 72 + bottomInset(context)),
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: all.isEmpty
                        ? 'No orders yet'
                        : 'No ${_filter.label.toLowerCase()} orders',
                    message: all.isEmpty
                        ? 'Orders you place in the app show up here so you can track them. Ordered on the website? Tap Track order.'
                        : null,
                    action: all.isEmpty
                        ? FilledButton.icon(
                            onPressed: () => context.go('/shop'),
                            icon: const Icon(Icons.storefront_outlined),
                            label: const Text('Start an order'),
                          )
                        : null,
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  Spacing.lg,
                  Spacing.xs,
                  Spacing.lg,
                  96 + bottomInset(context),
                ),
                sliver: SliverList.separated(
                  itemCount: orders.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: Spacing.md),
                  itemBuilder: (_, i) => Entrance(
                    key: ValueKey(orders[i].key),
                    index: i,
                    enabled: _seen.add(orders[i].key),
                    child: OrderCard(
                      order: orders[i],
                      showShop: mixedHistory && (!multiShop || _allShops),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.order, this.showShop = false});
  final LocalOrder order;
  final bool showShop;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final o = order;
    return Pressable(
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: () => context.push('/orders/${Uri.encodeComponent(o.key)}'),
          child: Padding(
            padding: const EdgeInsets.all(Spacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconTile(
                      statusIcon(o.status),
                      color: StatusColors.on(context, statusColor(o.status)),
                    ),
                    const SizedBox(width: Spacing.md),
                    if (o.hasUpdate)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: t.colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          o.orderNumber,
                          style: t.textTheme.titleMedium,
                        ),
                      ),
                    ),
                    const SizedBox(width: Spacing.sm),
                    StatusChip(o.status),
                  ],
                ),
                const SizedBox(height: Spacing.sm),
                Text(
                  [
                    if (showShop) o.shopName,
                    o.buyerName,
                    relativeDay(o.placedAt),
                  ].where((e) => e.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.bodySmall,
                ),
                const SizedBox(height: Spacing.md),
                StatusProgress(status: o.status),
                const SizedBox(height: Spacing.md),
                Row(
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 16,
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${o.count} product${o.count == 1 ? '' : 's'}',
                      style: t.textTheme.bodySmall,
                    ),
                    if (o.tracked?.invoiced == true) ...[
                      const SizedBox(width: Spacing.md),
                      Icon(
                        Icons.receipt_outlined,
                        size: 16,
                        color: StatusColors.on(context, StatusColors.success),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Invoiced',
                        style: t.textTheme.bodySmall?.copyWith(
                          color: StatusColors.on(context, StatusColors.success),
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (o.total != null)
                      Text(
                        money(o.total!),
                        style: t.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Five-segment bar across pending → delivered; a red bar when cancelled.
class StatusProgress extends StatelessWidget {
  const StatusProgress({super.key, required this.status});
  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final idx = OrderStatus.flow.indexOf(status);
    return Row(
      children: [
        for (var i = 0; i < OrderStatus.flow.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: AnimatedContainer(
              duration: Motion.slow,
              curve: Motion.curve,
              height: 6,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                color: status == OrderStatus.cancelled
                    ? StatusColors.danger.withValues(alpha: 0.5)
                    : i <= idx
                    ? statusColor(status)
                    : scheme.surfaceContainerHigh,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
