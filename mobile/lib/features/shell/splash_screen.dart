import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_controller.dart';
import '../../core/theme/tokens.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/motion.dart';
import '../auth/ui/auth_layout.dart';

/// Shown while the saved session is restored, or when the server can't be
/// reached at launch (the user stays signed in and can retry).
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: session.hasError
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ErrorView(
                      error: session.error!,
                      onRetry: () => ref.invalidate(sessionProvider),
                    ),
                    Wrap(
                      spacing: Spacing.sm,
                      children: [
                        TextButton(
                          onPressed: () => showServerSheet(context, ref),
                          child: const Text('Server settings'),
                        ),
                        TextButton(
                          onPressed: () =>
                              ref.read(sessionProvider.notifier).logout(),
                          child: const Text('Sign out'),
                        ),
                      ],
                    ),
                  ],
                )
              // Logo exactly centred at 96dp, like the native splash, so the
              // hand-off from the OS splash doesn't jump. Spinner sits below.
              : Stack(
                  alignment: Alignment.center,
                  children: [
                    // Soft brand glow blooms behind the logo.
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: Motion.slow * 2,
                      curve: Motion.entrance,
                      builder: (context, v, _) => Container(
                        width: 220 * (0.6 + 0.4 * v),
                        height: 220 * (0.6 + 0.4 * v),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              Brand.crimson500.withValues(alpha: 0.16 * v),
                              Brand.crimson500.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Image.asset('assets/logo.png', width: 96, height: 96),
                    Padding(
                      padding: const EdgeInsets.only(top: 96 + Spacing.xxl * 2),
                      child: FadeSlideIn(
                        delay: Motion.medium,
                        offset: 8,
                        child: SizedBox(
                          width: 72,
                          child: LinearProgressIndicator(
                            minHeight: 3,
                            borderRadius: BorderRadius.circular(Radii.pill),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
