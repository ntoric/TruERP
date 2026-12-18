import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/models/models.dart';
import '../core/theme/tokens.dart';
import '../core/utils/format.dart';
import 'fluid.dart';

final _dataUriCache = <String, Uint8List?>{};

Uint8List? _decodeDataUri(String uri) => _dataUriCache.putIfAbsent(uri, () {
  try {
    return UriData.parse(uri).contentAsBytes();
  } catch (_) {
    final comma = uri.indexOf(',');
    try {
      return comma < 0 ? null : base64Decode(uri.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }
});

/// Product or logo image from a URL or an inline `data:` URI, with a quiet
/// placeholder while loading or when there's no image.
class NetImage extends StatelessWidget {
  const NetImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.icon = Icons.inventory_2_outlined,
    this.iconSize = 32,
  });
  final String url;
  final BoxFit fit;
  final IconData icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.surfaceContainerLow, scheme.primaryContainer],
        ),
      ),
      child: Center(
        child: Icon(
          icon,
          size: iconSize,
          color: scheme.primary.withValues(alpha: 0.35),
        ),
      ),
    );
    final u = url.trim();
    if (u.isEmpty) return placeholder;
    if (u.startsWith('data:')) {
      final bytes = _decodeDataUri(u);
      if (bytes == null) return placeholder;
      return Image.memory(
        bytes,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    return CachedNetworkImage(
      imageUrl: u,
      fit: fit,
      fadeInDuration: Motion.medium,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
    );
  }
}

/// Square shop logo with a store-icon fallback.
class ShopLogo extends StatelessWidget {
  const ShopLogo(this.url, {super.key, this.size = 40});
  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.3),
      child: SizedBox.square(
        dimension: size,
        child: url.isEmpty
            ? DecoratedBox(
                decoration: const BoxDecoration(gradient: Brand.gradient),
                child: Icon(
                  Icons.storefront_rounded,
                  color: Colors.white,
                  size: size * 0.55,
                ),
              )
            : DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  border: Border.all(color: scheme.outline),
                ),
                child: NetImage(
                  url,
                  fit: BoxFit.contain,
                  icon: Icons.storefront_rounded,
                  iconSize: size * 0.5,
                ),
              ),
      ),
    );
  }
}

/// Initials avatar for a business.
class BusinessAvatar extends StatelessWidget {
  const BusinessAvatar(
    this.name, {
    super.key,
    this.size = 40,
    this.muted = false,
  });
  final String name;
  final double size;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final initials = words.isEmpty
        ? '?'
        : (words.length == 1
                  ? words.first.substring(0, 1)
                  : '${words[0][0]}${words[1][0]}')
              .toUpperCase();
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: muted
          ? scheme.surfaceContainerHigh
          : scheme.primaryContainer,
      foregroundColor: muted
          ? scheme.onSurfaceVariant
          : scheme.onPrimaryContainer,
      child: Text(
        initials,
        style: TextStyle(fontWeight: FontWeight.w600, fontSize: size * 0.36),
      ),
    );
  }
}

Color statusColor(OrderStatus s) => switch (s) {
  OrderStatus.pending => StatusColors.warning,
  OrderStatus.confirmed => StatusColors.confirmed,
  OrderStatus.processing => StatusColors.processing,
  OrderStatus.dispatched => StatusColors.info,
  OrderStatus.delivered => StatusColors.success,
  OrderStatus.cancelled => StatusColors.danger,
};

IconData statusIcon(OrderStatus s) => switch (s) {
  OrderStatus.pending => Icons.schedule_rounded,
  OrderStatus.confirmed => Icons.thumb_up_alt_outlined,
  OrderStatus.processing => Icons.inventory_outlined,
  OrderStatus.dispatched => Icons.local_shipping_outlined,
  OrderStatus.delivered => Icons.check_circle_outline_rounded,
  OrderStatus.cancelled => Icons.cancel_outlined,
};

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final c = StatusColors.on(context, statusColor(status));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: dark ? 0.22 : 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(statusIcon(status), size: 14, color: c),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(
              color: c,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Centered icon + title + message, with an optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Entrance(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: t.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(36),
                ),
                child: BrandBackdrop(
                  radius: BorderRadius.circular(24),
                  shadow: true,
                  child: SizedBox.square(
                    dimension: 76,
                    child: Icon(icon, size: 34, color: Colors.white),
                  ),
                ),
              ),
            ),
            const SizedBox(height: Spacing.xl),
            Text(
              title,
              style: t.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (message != null) ...[
              const SizedBox(height: Spacing.sm),
              Text(
                message!,
                style: t.textTheme.bodyMedium?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: Spacing.xl),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Icons.cloud_off_rounded,
    title: 'Couldn\'t load',
    message: message,
    action: onRetry == null
        ? null
        : OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
  );
}

/// Price with struck-through MRP and discount, or nothing when prices are hidden.
class PriceText extends StatelessWidget {
  const PriceText(this.product, {super.key, this.large = false});
  final PublicProduct product;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final price = product.price;
    if (price == null) {
      return Text(
        'Price on request',
        style: t.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
      );
    }
    final mrp = product.mrp;
    final off = product.discountPct;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 6,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: money(price),
                style:
                    (large
                            ? t.textTheme.headlineSmall
                            : t.textTheme.titleMedium)
                        ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (product.unit.isNotEmpty)
                TextSpan(
                  text: ' /${product.unit}',
                  style: t.textTheme.bodySmall,
                ),
            ],
          ),
        ),
        if (off != null && mrp != null) ...[
          Text(
            money(mrp),
            style: t.textTheme.bodySmall?.copyWith(
              decoration: TextDecoration.lineThrough,
            ),
          ),
          Text(
            '$off% off',
            style: t.textTheme.bodySmall?.copyWith(
              color: StatusColors.on(context, StatusColors.success),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

/// − qty + control. Tapping the number lets the buyer type a bulk quantity.
/// Going below [min] asks to remove instead.
class QtyStepper extends StatelessWidget {
  const QtyStepper({
    super.key,
    required this.value,
    required this.min,
    required this.onChanged,
    this.max,
    this.unit = '',
    this.compact = false,
    this.expand = false,
  });

  final double value;
  final double min;
  final double? max;
  final String unit;
  final bool compact;

  /// Fill the available width (product cards).
  final bool expand;

  /// Called with 0 to remove.
  final ValueChanged<double> onChanged;

  static const _step = 1.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final h = compact ? 40.0 : 54.0;
    final atMax = max != null && value + _step > max! + 1e-9;
    Widget btn(IconData icon, VoidCallback? onTap, String tip) => SizedBox(
      width: h,
      height: h,
      child: IconButton(
        tooltip: tip,
        padding: EdgeInsets.zero,
        iconSize: compact ? 18 : 20,
        onPressed: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap();
              },
        icon: Icon(icon),
        color: scheme.onPrimaryContainer,
      ),
    );
    return Container(
      height: h,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          btn(
            value - _step < min - 1e-9
                ? Icons.delete_outline_rounded
                : Icons.remove_rounded,
            () {
              final next = value - _step;
              onChanged(next < min - 1e-9 ? 0 : next);
            },
            value - _step < min - 1e-9 ? 'Remove' : 'Decrease',
          ),
          Flexible(
            child: InkWell(
              onTap: () async {
                final v = await askQuantity(
                  context,
                  initial: value,
                  min: min,
                  max: max,
                  unit: unit,
                );
                if (v != null) onChanged(v);
              },
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: compact ? 28 : 40),
                child: Center(
                  child: RollingText(
                    qty(value),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimaryContainer,
                      fontSize: compact ? 14 : 16,
                    ),
                  ),
                ),
              ),
            ),
          ),
          btn(
            Icons.add_rounded,
            atMax ? null : () => onChanged(value + _step),
            'Increase',
          ),
        ],
      ),
    );
  }
}

/// Dialog to type a quantity, validated against [min] and [max].
Future<double?> askQuantity(
  BuildContext context, {
  required double initial,
  required double min,
  double? max,
  String unit = '',
}) {
  final ctrl = TextEditingController(text: qty(initial));
  String? error;
  return showDialog<double>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        void submit() {
          final v = double.tryParse(ctrl.text.trim());
          if (v == null || v <= 0) {
            return setState(() => error = 'Enter a quantity');
          }
          if (v < min - 1e-9) {
            return setState(
              () => error = 'Minimum order is ${qtyUnit(min, unit)}',
            );
          }
          if (max != null && v > max + 1e-9) {
            return setState(
              () => error = 'Only ${qtyUnit(max, unit)} available',
            );
          }
          Navigator.pop(ctx, v);
        }

        return AlertDialog(
          title: const Text('Quantity'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            decoration: InputDecoration(
              suffixText: unit.isEmpty ? null : unit,
              errorText: error,
              helperText: max != null
                  ? 'Min ${qty(min)} · Max ${qty(max)}'
                  : 'Min ${qty(min)}',
            ),
            onSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('Set')),
          ],
        );
      },
    ),
  );
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? StatusColors.danger : null,
    ),
  );
}

/// Sticky bar for a screen's main action, lifted off the page by a soft shadow.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Radii.sheet),
        ),
        boxShadow: Shadows.floating(Theme.of(context).brightness),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.md,
            Spacing.lg,
            Spacing.md,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Section heading.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xs,
        Spacing.xl,
        Spacing.xs,
        Spacing.md,
      ),
      child: Row(
        children: [
          Expanded(child: Text(text, style: t.textTheme.titleMedium)),
          ?trailing,
        ],
      ),
    );
  }
}
