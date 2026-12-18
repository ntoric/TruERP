import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/state/cart.dart';
import '../../core/state/shops.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../shared/fluid.dart';
import '../../shared/widgets.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final lines = ref.watch(cartProvider);
    final total = ref.watch(cartTotalProvider);
    final shop = ref.watch(activeShopProvider).value;
    final showPrice = shop?.showPrice ?? true;
    final minOrder = shop?.minOrderValue ?? 0;
    final short = showPrice && minOrder > 0 && total < minOrder
        ? minOrder - total
        : 0.0;
    final hasIssues = lines.any((l) => l.issue != null);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cart'),
        actions: [
          if (lines.isNotEmpty)
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Clear cart?'),
                    content: Text(
                      'Remove all ${lines.length} products from your cart.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Keep'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                );
                if (ok == true) ref.read(cartProvider.notifier).clear();
              },
              child: const Text('Clear'),
            ),
        ],
      ),
      body: lines.isEmpty
          ? EmptyState(
              icon: Icons.shopping_cart_outlined,
              title: 'Your cart is empty',
              message: shop == null
                  ? null
                  : 'Add products from ${shop.name} to place an order.',
              action: FilledButton.icon(
                onPressed: () => context.go('/shop'),
                icon: const Icon(Icons.storefront_outlined),
                label: const Text('Browse products'),
              ),
            )
          : ListView(
              // The checkout bar below already clears the navigation bar.
              padding: const EdgeInsets.fromLTRB(
                Spacing.lg,
                Spacing.sm,
                Spacing.lg,
                Spacing.xl,
              ),
              children: [
                Reveal(
                  child: short > 0
                      ? _MinOrderBar(total: total, min: minOrder)
                      : const SizedBox(width: double.infinity),
                ),
                for (final l in lines) ...[
                  _CartLineTile(line: l, showPrice: showPrice),
                  const SizedBox(height: Spacing.md),
                ],
                const SizedBox(height: Spacing.sm),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(Spacing.lg),
                    child: Column(
                      children: [
                        _row(context, 'Products', '${lines.length}'),
                        const SizedBox(height: Spacing.sm),
                        _row(
                          context,
                          'Total quantity',
                          qty(lines.fold(0.0, (s, l) => s + l.quantity)),
                        ),
                        if (showPrice) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: Spacing.md),
                            child: Divider(),
                          ),
                          _row(
                            context,
                            'Order value',
                            money(total),
                            bold: true,
                          ),
                          const SizedBox(height: Spacing.xs),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Taxes and delivery, if any, are added by the seller on the invoice.',
                              style: t.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
      bottomNavigationBar: lines.isEmpty
          ? null
          : BottomBar(
              child: FilledButton(
                onPressed: short > 0 || hasIssues || shop == null
                    ? null
                    : () => context.push('/checkout'),
                child: Text(
                  hasIssues
                      ? 'Fix highlighted items to continue'
                      : short > 0
                      ? 'Add ${money(short)} more to order'
                      : showPrice
                      ? 'Checkout · ${money(total)}'
                      : 'Checkout',
                ),
              ),
            ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool bold = false,
  }) {
    final t = Theme.of(context);
    final style = bold ? t.textTheme.titleMedium : t.textTheme.bodyMedium;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: bold
                ? style
                : style?.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
        ),
        RollingText(
          value,
          style: style?.copyWith(
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _MinOrderBar extends StatelessWidget {
  const _MinOrderBar({required this.total, required this.min});
  final double total;
  final double min;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: Spacing.md),
      child: Padding(
        padding: const EdgeInsets.all(Spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Minimum order is ${money(min)}',
              style: t.textTheme.titleSmall,
            ),
            const SizedBox(height: 2),
            Text(
              'Add ${money(min - total)} more to place this order.',
              style: t.textTheme.bodySmall,
            ),
            const SizedBox(height: Spacing.md),
            GradientProgress(value: total / min),
          ],
        ),
      ),
    );
  }
}

class _CartLineTile extends ConsumerWidget {
  const _CartLineTile({required this.line, required this.showPrice});
  final CartLine line;
  final bool showPrice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final p = line.product;
    final issue = line.issue;
    return Dismissible(
      key: ValueKey(p.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: Spacing.xl),
        decoration: BoxDecoration(
          color: StatusColors.danger,
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      onDismissed: (_) {
        final cart = ref.read(cartProvider.notifier);
        cart.remove(p.id);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Removed ${p.name}'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () => cart.setQty(p, line.quantity),
              ),
            ),
          );
      },
      child: Card(
        shape: issue == null
            ? null
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Radii.card),
                side: const BorderSide(color: StatusColors.danger),
              ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: () => context.push('/product/${p.id}'),
          child: Padding(
            padding: const EdgeInsets.all(Spacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.control),
                  child: SizedBox.square(
                    dimension: 80,
                    child: NetImage(p.imageUrl, iconSize: 24),
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (showPrice && p.price != null)
                        Text(
                          '${money(p.price!)} / ${p.unit.isEmpty ? 'unit' : p.unit}',
                          style: t.textTheme.bodySmall,
                        ),
                      if (issue != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            issue,
                            style: t.textTheme.bodySmall?.copyWith(
                              color: StatusColors.on(
                                context,
                                StatusColors.danger,
                              ),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      const SizedBox(height: Spacing.sm),
                      Row(
                        children: [
                          QtyStepper(
                            compact: true,
                            value: line.quantity,
                            min: p.minQty,
                            max: p.cap,
                            unit: p.unit,
                            onChanged: (v) =>
                                ref.read(cartProvider.notifier).setQty(p, v),
                          ),
                          const Spacer(),
                          if (showPrice && p.price != null)
                            RollingText(
                              money(line.lineTotal),
                              style: t.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
