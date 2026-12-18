import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/shops.dart';
import '../../core/theme/tokens.dart';
import '../../shared/fluid.dart';
import '../update/update_ui.dart';

/// Shown until a store is available: while the store list loads, when it
/// can't be loaded, or when the super admin has switched the app off.
class StartScreen extends ConsumerWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final s = ref.watch(shopsProvider);
    // Once stores arrive this screen is on its way out; keep the spinner.
    final loading = s.status == ShopsStatus.loading || s.hasStores;
    final String title;
    final String message;
    if (s.status == ShopsStatus.error) {
      title = 'Can\'t connect';
      message = s.error ?? 'Check your internet connection and try again.';
    } else {
      title = 'Ordering unavailable';
      message = s.config.message.isNotEmpty
          ? s.config.message
          : 'Ordering in the app is not available right now. Please check back later.';
    }

    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: BrandBackdrop(
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(Spacing.xl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Entrance(
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(32),
                            boxShadow: Shadows.floating(Brightness.light),
                          ),
                          child: Image.asset(
                            'assets/branding/app_icon.png',
                            width: 84,
                            height: 84,
                          ),
                        ),
                      ),
                      const SizedBox(height: Spacing.xl),
                      if (loading)
                        const CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 3,
                        )
                      else ...[
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: t.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: Spacing.sm),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: t.textTheme.bodyMedium?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: Spacing.xl),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Brand.crimson700,
                            side: BorderSide.none,
                          ),
                          onPressed: () =>
                              ref.read(shopsProvider.notifier).refresh(),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Try again'),
                        ),
                        const SizedBox(height: Spacing.lg),
                        const UpdateTile(),
                      ],
                    ],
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
