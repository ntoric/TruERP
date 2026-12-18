import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/tokens.dart';

/// Scales its child down slightly while pressed, then springs back —
/// the tactile feel behind every tappable card and tile.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.haptic = true,
    this.borderRadius,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;

  /// When set, an ink ripple is drawn clipped to this radius.
  final BorderRadius? borderRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    Widget child = widget.child;
    if (widget.borderRadius != null && enabled) {
      child = Material(
        type: MaterialType.transparency,
        borderRadius: widget.borderRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            if (widget.haptic) HapticFeedback.selectionClick();
            widget.onTap?.call();
          },
          onLongPress: widget.onLongPress,
          onHighlightChanged: _set,
          child: child,
        ),
      );
    } else if (enabled) {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapCancel: () => _set(false),
        onTapUp: (_) => _set(false),
        onTap: () {
          if (widget.haptic) HapticFeedback.selectionClick();
          widget.onTap?.call();
        },
        onLongPress: widget.onLongPress,
        child: child,
      );
    }
    return AnimatedScale(
      scale: _down ? widget.scale : 1,
      duration: _down ? Motion.fast : Motion.medium,
      curve: _down ? Curves.easeOut : Motion.spring,
      child: child,
    );
  }
}

/// Fades and lifts its child into place once, after an optional delay.
/// Pass [index] to stagger siblings in a list or grid.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.delay = Duration.zero,
    this.offset = 18,
    this.duration = Motion.slow,
  });

  final Widget child;
  final int index;
  final Duration delay;
  final double offset;
  final Duration duration;

  /// Per-item stagger; capped so long lists don't keep animating.
  static const step = Duration(milliseconds: 45);
  static const maxStaggered = 10;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final Duration _wait =
      widget.delay +
      FadeSlideIn.step * widget.index.clamp(0, FadeSlideIn.maxStaggered);
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _wait + widget.duration,
  );
  // The delay is folded into the curve (not a Timer), so nothing is left
  // pending if the widget goes away early.
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Interval(
      _wait.inMicroseconds / (_wait + widget.duration).inMicroseconds,
      1,
      curve: Motion.entrance,
    ),
  );

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _t.value,
        child: Transform.translate(
          offset: Offset(0, widget.offset * (1 - _t.value)),
          child: child,
        ),
      ),
    );
  }
}

/// Animates a number from its previous value to [value] and renders it
/// with [format] — used for KPI figures so totals "count up" on load.
class AnimatedNumber extends StatelessWidget {
  const AnimatedNumber({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.duration = Motion.countUp,
  });

  final double value;
  final String Function(double) format;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: duration,
      curve: Curves.easeOutExpo,
      builder: (context, v, _) => Text(
        format(v),
        style: style?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        maxLines: 1,
      ),
    );
  }
}

/// Sweeping highlight over skeleton placeholders.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});
  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF262223) : const Color(0xFFEDEAEB);
    final hi = dark ? const Color(0xFF353031) : const Color(0xFFFAF8F8);
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) {
          final dx = rect.width * (2.5 * _c.value - 1.25);
          return LinearGradient(
            colors: [base, hi, base],
            stops: const [0.35, 0.5, 0.65],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            transform: _SlideGradient(dx),
          ).createShader(rect);
        },
        child: child,
      ),
    );
  }
}

class _SlideGradient extends GradientTransform {
  const _SlideGradient(this.dx);
  final double dx;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(dx, 0, 0);
}

/// Primary call-to-action painted with the brand button gradient and a
/// crimson glow. Falls back to a muted fill when disabled.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.icon,
    this.busy = false,
    this.height = 54,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final Widget? icon;
  final bool busy;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(Radii.control + 2);
    return Pressable(
      onTap: enabled ? onPressed : null,
      child: AnimatedContainer(
        duration: Motion.medium,
        curve: Motion.ease,
        height: height,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: enabled || busy ? Brand.buttonGradient : null,
          color: enabled || busy
              ? null
              : (dark ? const Color(0xFF2A2627) : const Color(0xFFE9E5E6)),
          boxShadow: enabled ? Shadows.accent(strength: 0.9) : const [],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: DefaultTextStyle.merge(
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: enabled || busy
                  ? Colors.white
                  : Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              fontSize: 15.5,
              letterSpacing: 0.2,
            ),
            child: IconTheme.merge(
              data: const IconThemeData(color: Colors.white, size: 20),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
                child: Center(
                  child: AnimatedSwitcher(
                    duration: Motion.medium,
                    child: busy
                        ? const SizedBox.square(
                            key: ValueKey('busy'),
                            dimension: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          )
                        : Row(
                            key: const ValueKey('label'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (icon != null) ...[
                                icon!,
                                const SizedBox(width: Spacing.sm),
                              ],
                              Flexible(child: child),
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
}

/// Soft decorative blobs used behind brand gradient surfaces for depth.
class GlowOrbs extends StatelessWidget {
  const GlowOrbs({super.key});

  @override
  Widget build(BuildContext context) {
    Widget orb(double size, double alpha) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            Colors.white.withValues(alpha: alpha),
            Colors.white.withValues(alpha: 0),
          ],
        ),
      ),
    );
    return IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(top: -70, right: -50, child: orb(220, 0.20)),
          Positioned(bottom: -90, left: -60, child: orb(200, 0.12)),
        ],
      ),
    );
  }
}
