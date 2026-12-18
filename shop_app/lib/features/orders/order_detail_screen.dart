import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/shop_api.dart';
import '../../core/models/models.dart';
import '../../core/state/orders.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../shared/fluid.dart';
import '../../shared/widgets.dart';
import 'order_actions.dart';

class OrderDetailScreen extends ConsumerStatefulWidget {
  const OrderDetailScreen({super.key, required this.orderKey});
  final String orderKey;

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(ordersProvider.notifier).markSeen(widget.orderKey);
      _refresh();
    });
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(ordersProvider.notifier)
          .refresh(widget.orderKey, markSeen: true);
    } on ShopApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final o = ref.watch(
      ordersProvider.select(
        (list) => list.where((e) => e.key == widget.orderKey).firstOrNull,
      ),
    );
    if (o == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.receipt_long_outlined,
          title: 'Order not found',
        ),
      );
    }
    final tracked = o.tracked;
    final lines = o.displayLines;
    final address = [
      tracked?.shippingAddress ?? '',
      tracked?.city ?? '',
    ].where((e) => e.trim().isNotEmpty).join(', ');

    return Scaffold(
      appBar: AppBar(
        title: Text(o.orderNumber),
        actions: [
          IconButton(
            tooltip: 'Share',
            onPressed: () => shareOrder(o),
            icon: const Icon(Icons.share_outlined),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'copy') {
                await Clipboard.setData(ClipboardData(text: o.orderNumber));
                if (context.mounted) showSnack(context, 'Order number copied');
              }
              if (v == 'remove' && context.mounted) {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Remove from this phone?'),
                    content: const Text(
                      'The order stays with the seller. You can add it back with its number and phone.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Remove'),
                      ),
                    ],
                  ),
                );
                if (ok == true && context.mounted) {
                  ref.read(ordersProvider.notifier).remove(o.key);
                  context.pop();
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'copy', child: Text('Copy order number')),
              PopupMenuItem(
                value: 'remove',
                child: Text('Remove from history'),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.sm,
            Spacing.lg,
            Spacing.xxl,
          ),
          children: [
            _StatusHeader(order: o, loading: _loading),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: Spacing.sm),
                child: Text(
                  'Couldn\'t refresh: $_error',
                  style: t.textTheme.bodySmall?.copyWith(
                    color: StatusColors.on(context, StatusColors.danger),
                  ),
                ),
              ),
            if (!o.verified && o.status == OrderStatus.pending)
              Padding(
                padding: const EdgeInsets.only(top: Spacing.md),
                child: Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.info_outline_rounded,
                      color: StatusColors.warning,
                    ),
                    title: const Text('Seller will confirm your business'),
                    subtitle: Text(
                      '${o.shopName} matched this order to an existing account and will verify it before confirming.',
                    ),
                  ),
                ),
              ),
            const SectionLabel('Progress'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(Spacing.lg),
                child: _Timeline(order: o),
              ),
            ),
            SectionLabel('Items (${lines.length})'),
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < lines.length; i++) ...[
                    if (i > 0)
                      const Divider(indent: Spacing.lg, endIndent: Spacing.lg),
                    ListTile(
                      title: Text(lines[i].name),
                      subtitle: Text(
                        lines[i].unitPrice != null
                            ? '${qtyUnit(lines[i].quantity, lines[i].unit)} × ${money(lines[i].unitPrice!)}'
                            : qtyUnit(lines[i].quantity, lines[i].unit),
                      ),
                      trailing: lines[i].total != null
                          ? Text(
                              money(lines[i].total!),
                              style: t.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            )
                          : null,
                    ),
                  ],
                  if (lines.isEmpty)
                    const ListTile(title: Text('Pull down to load the items')),
                  if (o.total != null) ...[
                    const Divider(),
                    ListTile(
                      title: Text(
                        'Order total',
                        style: t.textTheme.titleMedium,
                      ),
                      trailing: Text(
                        money(o.total!),
                        style: t.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SectionLabel('Details'),
            Card(
              child: Column(
                children: [
                  _InfoRow(Icons.storefront_outlined, 'Seller', o.shopName),
                  _InfoRow(Icons.business_outlined, 'Ordered for', o.buyerName),
                  _InfoRow(
                    Icons.event_outlined,
                    'Placed',
                    dateTime(o.placedAt),
                  ),
                  if (address.isNotEmpty)
                    _InfoRow(Icons.location_on_outlined, 'Deliver to', address),
                  _InfoRow(
                    Icons.receipt_outlined,
                    'Invoice',
                    tracked?.invoiced == true ? 'Raised by seller' : 'Not yet',
                  ),
                  if (o.syncedAt != null)
                    _InfoRow(
                      Icons.sync_rounded,
                      'Last checked',
                      relativeDay(o.syncedAt),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Spacing.xl),
            if (o.canReorder)
              FilledButton.icon(
                onPressed: () => reorder(context, ref, o),
                icon: const Icon(Icons.replay_rounded),
                label: const Text('Order these again'),
              ),
            const SizedBox(height: Spacing.sm),
            OutlinedButton.icon(
              onPressed: () => contactSeller(
                context,
                ref,
                o.slug,
                orderNumber: o.orderNumber,
              ),
              icon: const Icon(Icons.support_agent_rounded),
              label: const Text('Contact seller'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader({required this.order, required this.loading});
  final LocalOrder order;
  final bool loading;

  String _message(LocalOrder o) => switch (o.status) {
    OrderStatus.pending =>
      '${o.shopName} has received your order and will confirm it shortly.',
    OrderStatus.confirmed => 'Your order is confirmed and will be packed soon.',
    OrderStatus.processing => 'Your order is being packed.',
    OrderStatus.dispatched => 'Your order is on its way.',
    OrderStatus.delivered => 'Your order was delivered.',
    OrderStatus.cancelled => 'This order was cancelled.',
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = statusColor(order.status);
    const white = Colors.white;
    // Work in progress wears the brand; finished orders their own colour.
    final gradient = switch (order.status) {
      OrderStatus.delivered => LinearGradient(
        colors: [c, const Color(0xFF075C3A)],
      ),
      OrderStatus.cancelled => const LinearGradient(
        colors: [Color(0xFF6F6466), Color(0xFF3F3638)],
      ),
      _ => null,
    };
    final last = order.tracked?.timeline.lastOrNull;
    final note = last?.note.trim() ?? '';
    return BrandBackdrop(
      gradient: gradient,
      radius: BorderRadius.circular(Radii.sheet),
      shadow: gradient == null && t.brightness == Brightness.light,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(statusIcon(order.status), color: white),
            ),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        order.status.label,
                        style: t.textTheme.titleLarge?.copyWith(color: white),
                      ),
                      if (loading) ...[
                        const SizedBox(width: Spacing.sm),
                        const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: white,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _message(order),
                    style: t.textTheme.bodyMedium?.copyWith(color: white),
                  ),
                  if (note.isNotEmpty && note != 'Order placed') ...[
                    const SizedBox(height: Spacing.sm),
                    Text(
                      '“$note”',
                      style: t.textTheme.bodyMedium?.copyWith(
                        color: white,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Vertical steps for the happy path with the time each was reached, or the
/// cancellation event when cancelled.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.order});
  final LocalOrder order;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final events = order.tracked?.timeline ?? const <OrderEvent>[];
    final status = order.status;
    if (status == OrderStatus.cancelled) {
      final ev = events
          .where((e) => e.status == OrderStatus.cancelled)
          .lastOrNull;
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.cancel_rounded, color: StatusColors.danger),
        title: const Text('Cancelled'),
        subtitle: Text(
          [
            dateTime(ev?.at),
            if ((ev?.note ?? '').isNotEmpty) ev!.note,
          ].where((e) => e.isNotEmpty).join('\n'),
        ),
      );
    }
    final current = OrderStatus.flow.indexOf(status);
    return Column(
      children: [
        for (var i = 0; i < OrderStatus.flow.length; i++)
          _step(
            t,
            OrderStatus.flow[i],
            done: i <= current,
            isCurrent: i == current,
            isLast: i == OrderStatus.flow.length - 1,
            event: events
                .where((e) => e.status == OrderStatus.flow[i])
                .lastOrNull,
          ),
      ],
    );
  }

  Widget _step(
    ThemeData t,
    OrderStatus s, {
    required bool done,
    required bool isCurrent,
    required bool isLast,
    OrderEvent? event,
  }) {
    final c = done ? statusColor(order.status) : t.colorScheme.outline;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? c : Colors.transparent,
                    border: Border.all(color: c, width: 2),
                  ),
                  child: done
                      ? const Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: Colors.white,
                        )
                      : null,
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: done ? c : t.colorScheme.outline,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : Spacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.label,
                    style: t.textTheme.bodyMedium?.copyWith(
                      fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                      color: done
                          ? t.colorScheme.onSurface
                          : t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (event?.at != null)
                    Text(dateTime(event!.at), style: t.textTheme.bodySmall),
                  if ((event?.note ?? '').isNotEmpty &&
                      event!.note != 'Order placed')
                    Text(
                      event.note,
                      style: t.textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    minVerticalPadding: 10,
    leading: IconTile(icon),
    title: Text(label, style: Theme.of(context).textTheme.bodySmall),
    subtitle: Text(value, style: Theme.of(context).textTheme.bodyMedium),
  );
}
