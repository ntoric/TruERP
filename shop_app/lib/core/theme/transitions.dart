import 'package:flutter/material.dart';

import 'tokens.dart';

/// Pages glide in from the right while fading; the page underneath eases
/// back slightly for depth. Plain fade when the phone has animations off.
class FluidPageTransitions extends PageTransitionsBuilder {
  const FluidPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final fade = CurvedAnimation(
      parent: animation,
      curve: const Interval(0, 0.7, curve: Curves.easeOut),
      reverseCurve: Curves.easeIn,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(opacity: fade, child: child);
    }
    final enter = CurvedAnimation(
      parent: animation,
      curve: Motion.curve,
      reverseCurve: Curves.easeInCubic,
    );
    final under = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Motion.curve,
      reverseCurve: Curves.easeInCubic,
    );
    return SlideTransition(
      position: Tween(
        begin: Offset.zero,
        end: const Offset(-0.06, 0),
      ).animate(under),
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0.1, 0),
          end: Offset.zero,
        ).animate(enter),
        child: FadeTransition(opacity: fade, child: child),
      ),
    );
  }
}
