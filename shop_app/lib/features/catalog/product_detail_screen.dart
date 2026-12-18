import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/models.dart';
import '../../core/state/cart.dart';
import '../../core/state/shops.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../shared/fluid.dart';
import '../../shared/widgets.dart';
import 'catalog_controller.dart';

const _bulkSteps = [5, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000];

/// One-tap bulk quantities: multiples of a whole MOQ above 1 (MOQ 6 → 30,
/// 60, 150), otherwise round numbers at least twice the MOQ. Never above the
/// per-order cap. Mirrors the web storefront.
List<double> bulkQtySuggestions(PublicProduct p, {int count = 4}) {
  final min = p.minQty;
  final cap = p.cap ?? double.infinity;
  final moqMultiples = min == min.roundToDouble() && min > 1;
  final out = <double>[];
  for (final step in _bulkSteps) {
    final q = moqMultiples ? min * step : step.toDouble();
    if (q < min * 2) continue;
    if (q > cap) break;
    out.add(q);
    if (out.length == count) break;
  }
  return out;
}

class ProductDetailScreen extends ConsumerWidget {
  const ProductDetailScreen({super.key, required this.productId});
  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(productDetailProvider(productId));
    final shop = ref.watch(activeShopProvider).value;
    return async.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Shimmer(
          child: Padding(
            padding: EdgeInsets.all(Spacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Bone(width: double.infinity, height: 320, radius: Radii.sheet),
                SizedBox(height: Spacing.xl),
                Bone(width: 220, height: 22),
                SizedBox(height: Spacing.md),
                Bone(width: 130, height: 26),
              ],
            ),
          ),
        ),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorView(
          message: e.toString(),
          onRetry: () => ref.invalidate(productDetailProvider(productId)),
        ),
      ),
      data: (d) => _Body(detail: d, showStock: shop?.showStock ?? false),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.detail, required this.showStock});
  final ProductDetail detail;
  final bool showStock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final p = detail.product;
    final cart = ref.watch(cartProvider);
    final inCart =
        cart.where((l) => l.product.id == p.id).firstOrNull?.quantity ?? 0;
    final images = detail.images.isNotEmpty ? detail.images : [p.imageUrl];
    final chips = bulkQtySuggestions(p);
    final facts = <(String, String)>[
      if (p.minOrderQty > 0) ('Minimum order', qtyUnit(p.minQty, p.unit)),
      if (showStock && p.stockQty != null)
        ('In stock', qtyUnit(p.stockQty!, p.unit)),
      if (p.category.isNotEmpty) ('Category', p.category),
      if (detail.itemCode.isNotEmpty) ('Item code', detail.itemCode),
      if (p.hsnCode.isNotEmpty) ('HSN', p.hsnCode),
      if (p.mrp != null && p.mrp! > 0) ('MRP', money(p.mrp!)),
    ];

    return Scaffold(
      appBar: AppBar(actions: [_CartAction(count: cart.length)]),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Spacing.xxl),
        children: [
          _Gallery(productId: p.id, images: images),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.lg,
              Spacing.lg,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (p.isFeatured)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Spacing.sm),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        gradient: Brand.buttonGradient,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Featured',
                        style: t.textTheme.labelSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                Text(p.name, style: t.textTheme.titleLarge),
                const SizedBox(height: Spacing.sm),
                PriceText(p, large: true),
                const SizedBox(height: Spacing.sm),
                _StockLine(product: p, showStock: showStock),
                if (p.inStock && chips.isNotEmpty) ...[
                  const SizedBox(height: Spacing.lg),
                  Text('Quick quantity', style: t.textTheme.titleSmall),
                  const SizedBox(height: Spacing.sm),
                  Wrap(
                    spacing: Spacing.sm,
                    runSpacing: Spacing.sm,
                    children: [
                      for (final q in chips)
                        PillChip(
                          label: qtyUnit(q, p.unit),
                          selected: inCart == q,
                          onTap: () =>
                              ref.read(cartProvider.notifier).setQty(p, q),
                        ),
                    ],
                  ),
                ],
                if (p.description.trim().isNotEmpty) ...[
                  const SectionLabel('About this product'),
                  Text(
                    p.description.trim(),
                    style: t.textTheme.bodyMedium?.copyWith(height: 1.5),
                  ),
                ],
                if (facts.isNotEmpty) ...[
                  const SectionLabel('Details'),
                  Card(
                    child: Column(
                      children: [
                        for (var i = 0; i < facts.length; i++) ...[
                          if (i > 0) const Divider(),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.lg,
                              vertical: Spacing.md,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    facts[i].$1,
                                    style: t.textTheme.bodyMedium?.copyWith(
                                      color: t.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    facts[i].$2,
                                    textAlign: TextAlign.end,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (detail.related.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: SectionLabel('You may also need'),
            ),
            SizedBox(
              // Room around the cards so their shadows aren't clipped.
              height:
                  152 + 78 * MediaQuery.textScalerOf(context).scale(14) / 14,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(
                  Spacing.lg,
                  0,
                  Spacing.lg,
                  Spacing.lg,
                ),
                itemCount: detail.related.length,
                separatorBuilder: (_, _) => const SizedBox(width: Spacing.md),
                itemBuilder: (_, i) => _RelatedCard(product: detail.related[i]),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: _BuyBar(product: p, inCart: inCart),
    );
  }
}

class _Gallery extends StatefulWidget {
  const _Gallery({required this.productId, required this.images});
  final String productId;
  final List<String> images;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final b = Theme.of(context).brightness;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Spacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(Radii.sheet),
        boxShadow: Shadows.soft(b),
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: 1.1,
        child: Stack(
          children: [
            PageView.builder(
              itemCount: widget.images.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) {
                final img = ColoredBox(
                  color: scheme.surface,
                  child: NetImage(
                    widget.images[i],
                    fit: BoxFit.contain,
                    iconSize: 56,
                  ),
                );
                return i == 0
                    ? Hero(tag: 'product-${widget.productId}', child: img)
                    : img;
              },
            ),
            if (widget.images.length > 1)
              Positioned(
                bottom: Spacing.md,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < widget.images.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _page ? 18 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: i == _page
                              ? scheme.primary
                              : scheme.onSurfaceVariant.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StockLine extends StatelessWidget {
  const _StockLine({required this.product, required this.showStock});
  final PublicProduct product;
  final bool showStock;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final (icon, color, text) = !p.inStock
        ? (
            Icons.remove_shopping_cart_outlined,
            StatusColors.danger,
            'Out of stock',
          )
        : showStock && p.stockQty != null
        ? (
            Icons.check_circle_outline_rounded,
            StatusColors.success,
            '${qtyUnit(p.stockQty!, p.unit)} available',
          )
        : (
            Icons.check_circle_outline_rounded,
            StatusColors.success,
            'Available to order',
          );
    final fg = StatusColors.on(context, color);
    return Row(
      children: [
        Icon(icon, size: 16, color: fg),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: TextStyle(color: fg, fontWeight: FontWeight.w500),
          ),
        ),
        if (p.minQty > 1 || (p.minOrderQty > 0 && p.minOrderQty != 1)) ...[
          const SizedBox(width: Spacing.md),
          Flexible(
            child: Text(
              'Min order ${qtyUnit(p.minQty, p.unit)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ],
    );
  }
}

class _BuyBar extends ConsumerWidget {
  const _BuyBar({required this.product, required this.inCart});
  final PublicProduct product;
  final double inCart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product;
    return BottomBar(
      child: !p.inStock
          ? const FilledButton(onPressed: null, child: Text('Out of stock'))
          : inCart > 0
          ? Row(
              children: [
                QtyStepper(
                  value: inCart,
                  min: p.minQty,
                  max: p.cap,
                  unit: p.unit,
                  onChanged: (v) =>
                      ref.read(cartProvider.notifier).setQty(p, v),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: FilledButton(
                    onPressed: () => context.go('/cart'),
                    child: Text(
                      p.price != null
                          ? 'Cart · ${money(inCart * p.price!)}'
                          : 'Go to cart',
                    ),
                  ),
                ),
              ],
            )
          : FilledButton.icon(
              onPressed: () {
                ref.read(cartProvider.notifier).add(p);
                showSnack(
                  context,
                  'Added ${qtyUnit(p.minQty, p.unit)} to cart',
                );
              },
              icon: const Icon(Icons.add_shopping_cart_rounded),
              label: Text(
                p.minQty > 1
                    ? 'Add ${qtyUnit(p.minQty, p.unit)} to cart'
                    : 'Add to cart',
              ),
            ),
    );
  }
}

class _RelatedCard extends StatelessWidget {
  const _RelatedCard({required this.product});
  final PublicProduct product;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return SizedBox(
      width: 150,
      child: Card(
        child: InkWell(
          onTap: () => context.push('/product/${product.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 120,
                width: double.infinity,
                child: NetImage(product.imageUrl),
              ),
              Padding(
                padding: const EdgeInsets.all(Spacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: t.colorScheme.onSurface,
                      ),
                    ),
                    if (product.price != null)
                      Text(
                        money(product.price!),
                        style: t.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartAction extends StatelessWidget {
  const _CartAction({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Cart',
    onPressed: () => context.go('/cart'),
    icon: Badge(
      isLabelVisible: count > 0,
      label: Text('$count'),
      child: const Icon(Icons.shopping_cart_outlined),
    ),
  );
}
