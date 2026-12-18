import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/tokens.dart';

/// Brand gradient with the curved stroke of the TruERP mark as a watermark.
class BrandBackdrop extends StatelessWidget {
  const BrandBackdrop({
    super.key,
    this.child,
    this.gradient,
    this.radius = BorderRadius.zero,
    this.shadow = false,
  });
  final Widget? child;
  final Gradient? gradient;
  final BorderRadius radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: radius,
      gradient: gradient ?? Brand.hero(Theme.of(context).brightness),
      boxShadow: shadow ? Shadows.accent : null,
    ),
    child: ClipRRect(
      borderRadius: radius,
      child: CustomPaint(painter: const _MarkPainter(), child: child),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // The mark's ribbon, in the logo's 1024-unit grid.
    final ribbon = Path()
      ..moveTo(410, 9000)
      ..lineTo(410, 655)
      ..cubicTo(410, 420, 600, 233, 835, 233)
      ..lineTo(1400, 233)
      ..lineTo(1400, 438)
      ..lineTo(835, 438)
      ..cubicTo(712, 438, 615, 535, 615, 655)
      ..lineTo(615, 9000)
      ..close();
    final k = math.min(math.max(size.height, 120.0), 420.0) / 700;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width - 1010 * k, -150 * k);
    canvas.scale(k);
    canvas.drawPath(
      ribbon,
      Paint()..color = Colors.white.withValues(alpha: 0.07),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) => false;
}

/// Shrinks its child slightly while a finger is down.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.scale = 0.97});
  final Widget child;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down && !MediaQuery.disableAnimationsOf(context)
          ? widget.scale
          : 1,
      duration: Motion.fast,
      curve: Motion.curve,
      child: widget.child,
    ),
  );
}

/// Fades and lifts its child into place once. [index] staggers list items.
class Entrance extends StatelessWidget {
  const Entrance({
    super.key,
    required this.child,
    this.index = 0,
    this.enabled = true,
  });
  final Widget child;
  final int index;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final delay = 45 * math.min<int>(index, 7);
    final total = Motion.slow.inMilliseconds + delay;
    final animate = enabled && !MediaQuery.disableAnimationsOf(context);
    // The same widget tree either way, so toggling never drops child state.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: animate ? 0 : 1, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Motion.curve),
      child: child,
      builder: (_, v, child) => Opacity(
        opacity: v.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - v)),
          child: child,
        ),
      ),
    );
  }
}

/// Pill filter whose brand fill eases in when selected.
class PillChip extends StatelessWidget {
  const PillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count = 0,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Shown as a small bubble after the label when above zero.
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final fg = selected ? Colors.white : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: Pressable(
        scale: 0.95,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: Motion.medium,
            curve: Motion.curve,
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(
              gradient: selected
                  ? Brand.buttonGradient
                  : LinearGradient(colors: [scheme.surface, scheme.surface]),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? Brand.crimson700.withValues(alpha: 0)
                    : scheme.outline,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: t.textTheme.labelLarge?.copyWith(
                    color: fg,
                    letterSpacing: 0,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.22)
                          : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$count',
                      style: t.textTheme.labelSmall?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Text that rolls vertically to its new value (quantities, totals).
class RollingText extends StatelessWidget {
  const RollingText(this.value, {super.key, this.style});
  final String value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200),
    switchInCurve: Motion.curve,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, a) => FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.4),
          end: Offset.zero,
        ).animate(a),
        child: child,
      ),
    ),
    child: Text(value, key: ValueKey(value), maxLines: 1, style: style),
  );
}

/// Sweeps a soft highlight over skeleton placeholders.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});
  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = scheme.surfaceContainerHigh;
    final glow = scheme.surface;
    return Semantics(
      label: 'Loading',
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (r) => LinearGradient(
            begin: Alignment(-3 + 4 * _c.value, -0.3),
            end: Alignment(-1 + 4 * _c.value, 0.3),
            colors: [base, glow, base],
          ).createShader(r),
          child: child,
        ),
      ),
    );
  }
}

/// A single placeholder block inside a [Shimmer].
class Bone extends StatelessWidget {
  const Bone({super.key, this.width, this.height = 14, this.radius = 8});
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// Brand-filled progress track that eases to each new value.
class GradientProgress extends StatelessWidget {
  const GradientProgress({super.key, required this.value});
  final double value;

  @override
  Widget build(BuildContext context) => Semantics(
    value: '${(value * 100).round()}%',
    child: ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 8,
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
          duration: Motion.slow,
          curve: Motion.curve,
          builder: (_, v, _) => FractionallySizedBox(
            widthFactor: v,
            heightFactor: 1,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: Brand.gradient,
                borderRadius: BorderRadius.all(Radius.circular(999)),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Animates itself when content appears, disappears or changes size.
class Reveal extends StatelessWidget {
  const Reveal({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: MediaQuery.disableAnimationsOf(context)
        ? const Duration(milliseconds: 1)
        : Motion.medium,
    curve: Motion.curve,
    alignment: Alignment.topCenter,
    child: child,
  );
}

/// Tinted rounded tile behind a list row's icon.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color});
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color?.withValues(alpha: 0.12) ?? scheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 20, color: color ?? scheme.onPrimaryContainer),
    );
  }
}

/// Bottom space the floating navigation bar covers on tab screens.
double bottomInset(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom;
