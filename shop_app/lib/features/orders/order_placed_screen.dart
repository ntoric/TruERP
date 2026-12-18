import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/state/orders.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';

class OrderPlacedScreen extends ConsumerWidget {
  const OrderPlacedScreen({super.key, required this.orderKey});
  final String orderKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final o = ref.watch(
      ordersProvider.select(
        (l) => l.where((e) => e.key == orderKey).firstOrNull,
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Spacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(
                      begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0.4,
                      end: 1,
                    ),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.elasticOut,
                    builder: (_, v, child) =>
                        Transform.scale(scale: v, child: child),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: t.colorScheme.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Container(
                          width: 92,
                          height: 92,
                          decoration: BoxDecoration(
                            gradient: Brand.gradient,
                            shape: BoxShape.circle,
                            boxShadow: Shadows.accent,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 52,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: Spacing.lg),
                  Text(
                    'Order placed',
                    textAlign: TextAlign.center,
                    style: t.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                  Text(
                    '${o?.shopName ?? 'The seller'} has received your order and will confirm it shortly. '
                    'You\'ll see each update in My orders.',
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodyMedium?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Spacing.xl),
                  if (o != null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(Spacing.lg),
                        child: Column(
                          children: [
                            Text('Order number', style: t.textTheme.bodySmall),
                            const SizedBox(height: 4),
                            SelectableText(
                              o.orderNumber,
                              style: t.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1,
                              ),
                            ),
                            const SizedBox(height: Spacing.sm),
                            Text(
                              [
                                o.buyerName,
                                '${o.count} product${o.count == 1 ? '' : 's'}',
                                if (o.total != null) money(o.total!),
                              ].join(' · '),
                              textAlign: TextAlign.center,
                              style: t.textTheme.bodySmall,
                            ),
                            if (!o.verified) ...[
                              const SizedBox(height: Spacing.md),
                              Text(
                                'The seller will check your business details before confirming.',
                                textAlign: TextAlign.center,
                                style: t.textTheme.bodySmall?.copyWith(
                                  color: StatusColors.on(
                                    context,
                                    StatusColors.warning,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: Spacing.xl),
                  FilledButton(
                    onPressed: () =>
                        context.go('/orders/${Uri.encodeComponent(orderKey)}'),
                    child: const Text('Track this order'),
                  ),
                  const SizedBox(height: Spacing.md),
                  OutlinedButton(
                    onPressed: () => context.go('/shop'),
                    child: const Text('Continue shopping'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
