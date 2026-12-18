import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/models.dart';
import '../../core/state/cart.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../shared/fluid.dart';
import '../../shared/widgets.dart';

class ProductCard extends ConsumerWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.showStock,
  });
  final PublicProduct product;
  final bool showStock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final p = product;
    final inCart = ref.watch(
      cartProvider.select((c) {
        for (final l in c) {
          if (l.product.id == p.id) return l.quantity;
        }
        return 0.0;
      }),
    );
    final off = p.discountPct;

    return Pressable(
      child: Card(
        child: InkWell(
          onTap: () => context.push('/product/${p.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Hero(
                          tag: 'product-${p.id}',
                          child: NetImage(p.imageUrl),
                        ),
                        if (!p.inStock)
                          ColoredBox(
                            color: t.colorScheme.surface.withValues(alpha: 0.6),
                            child: Center(
                              child: _Badge(
                                'Out of stock',
                                t.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        Positioned(
                          left: 8,
                          top: 8,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (p.isFeatured)
                                const _Badge('Featured', Brand.crimson600),
                              if (off != null) ...[
                                const SizedBox(height: 4),
                                _Badge('$off% off', StatusColors.success),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _meta(p),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.textTheme.bodySmall,
                      ),
                      const Spacer(),
                      if (p.price != null)
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: money(p.price!),
                                style: t.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (p.unit.isNotEmpty)
                                TextSpan(
                                  text: ' /${p.unit}',
                                  style: t.textTheme.bodySmall,
                                ),
                            ],
                          ),
                          maxLines: 1,
                        ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 40,
                        width: double.infinity,
                        child: AnimatedSwitcher(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : Motion.medium,
                          switchInCurve: Motion.curve,
                          switchOutCurve: Curves.easeIn,
                          child: !p.inStock
                              ? OutlinedButton(
                                  onPressed: null,
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(
                                      double.infinity,
                                      40,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                  ),
                                  child: const FittedBox(
                                    child: Text('Unavailable'),
                                  ),
                                )
                              : inCart > 0
                              ? QtyStepper(
                                  compact: true,
                                  expand: true,
                                  value: inCart,
                                  min: p.minQty,
                                  max: p.cap,
                                  unit: p.unit,
                                  onChanged: (v) => ref
                                      .read(cartProvider.notifier)
                                      .setQty(p, v),
                                )
                              : _AddButton(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    ref.read(cartProvider.notifier).add(p);
                                  },
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _meta(PublicProduct p) {
    final parts = <String>[];
    if (p.minQty > 1 || p.minOrderQty > 0 && p.minOrderQty != 1) {
      parts.add('Min ${qtyUnit(p.minQty, p.unit)}');
    }
    if (showStock && p.stockQty != null && p.inStock) {
      parts.add('${qty(p.stockQty!)} in stock');
    }
    if (parts.isEmpty && p.category.isNotEmpty) parts.add(p.category);
    return parts.join(' · ');
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(Radii.control),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Row(
            children: [
              // Balances the plus tile so the label stays centred.
              const SizedBox(width: 30),
              Expanded(
                child: Text(
                  'Add',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: t.textTheme.labelLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  gradient: Brand.buttonGradient,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
