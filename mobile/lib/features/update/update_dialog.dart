import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/update/app_update.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/motion.dart';

/// Opens the update popup by itself, once per launch (always, if required).
void promptForUpdate(BuildContext context, WidgetRef ref) {
  if (!kInAppUpdates) return;
  final s = ref.read(appUpdateProvider);
  if (!s.shouldPrompt || s.offer == null) return;
  ref.read(appUpdateProvider.notifier).markPrompted();
  showUpdateDialog(context);
}

Future<void> showUpdateDialog(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierLabel: 'Update',
    barrierColor: Brand.crimson950.withValues(alpha: 0.45),
    // Whether it can be dismissed is decided inside, from the live state.
    barrierDismissible: false,
    transitionDuration: Motion.medium,
    pageBuilder: (_, _, _) => const _UpdateDialog(),
    transitionBuilder: (_, anim, _, child) {
      final t = CurvedAnimation(parent: anim, curve: Motion.spring);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween(begin: 0.92, end: 1.0).animate(t),
          child: child,
        ),
      );
    },
  );
}

class _UpdateDialog extends ConsumerWidget {
  const _UpdateDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appUpdateProvider);
    final offer = s.offer;
    if (offer == null) return const SizedBox.shrink();
    final mandatory = s.mandatory;
    final dark = Theme.of(context).brightness == Brightness.dark;

    void later() {
      ref.read(appUpdateProvider.notifier).snooze();
      Navigator.of(context).pop();
    }

    Future<void> download() async {
      final ok = await launchUrl(
        Uri.parse(offer.url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && context.mounted) {
        showSnack(context, 'Couldn\'t open the download link', error: true);
      }
      // Required updates keep the popup up until the new version is installed.
      if (ok && !mandatory && context.mounted) Navigator.of(context).pop();
    }

    return PopScope(
      canPop: !mandatory,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(Spacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Material(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(Radii.sheet),
                clipBehavior: Clip.antiAlias,
                elevation: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(boxShadow: Shadows.md(dark)),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(mandatory: mandatory),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(
                            Spacing.xl,
                            Spacing.lg,
                            Spacing.xl,
                            0,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Versions(
                                from: s.current?.label,
                                to: offer.version.label,
                              ),
                              const SizedBox(height: Spacing.md),
                              Text(
                                mandatory
                                    ? 'This version of TruERP is no longer supported. Download the update to keep using the app.'
                                    : 'A new version of TruERP is ready. Download it to get the latest features and fixes.',
                                textAlign: TextAlign.center,
                                style: context.text.bodyMedium?.copyWith(
                                  color: context.colors.onSurfaceVariant,
                                ),
                              ),
                              if (offer.notes.isNotEmpty) ...[
                                const SizedBox(height: Spacing.lg),
                                Container(
                                  padding: const EdgeInsets.all(Spacing.lg),
                                  decoration: BoxDecoration(
                                    color: context.colors.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(
                                      Radii.card,
                                    ),
                                    border: Border.all(
                                      color: context.colors.outlineVariant,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'What\'s new',
                                        style: context.text.titleSmall,
                                      ),
                                      const SizedBox(height: Spacing.xs),
                                      Text(
                                        offer.notes,
                                        style: context.text.bodyMedium,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Spacing.xl,
                          Spacing.xl,
                          Spacing.xl,
                          Spacing.lg,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            GradientButton(
                              onPressed: download,
                              icon: const Icon(Icons.download_rounded),
                              child: const Text('Download update'),
                            ),
                            if (!mandatory) ...[
                              const SizedBox(height: Spacing.xs),
                              TextButton(
                                onPressed: later,
                                child: const Text('Later'),
                              ),
                            ],
                          ],
                        ),
                      ),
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

class _Header extends StatelessWidget {
  const _Header({required this.mandatory});
  final bool mandatory;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 150,
      decoration: const BoxDecoration(gradient: Brand.heroGradient),
      child: Stack(
        children: [
          const Positioned.fill(child: GlowOrbs()),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Icon(
                    Icons.system_update_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
                const SizedBox(height: Spacing.md),
                Text(
                  mandatory ? 'Update required' : 'Update available',
                  style: context.text.titleLarge?.copyWith(color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Versions extends StatelessWidget {
  const _Versions({required this.from, required this.to});
  final String? from;
  final String to;

  @override
  Widget build(BuildContext context) {
    Widget chip(String text, {bool accent = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: accent
            ? context.colors.primaryContainer
            : context.colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Text(
        text,
        style: context.text.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: accent ? context.colors.onPrimaryContainer : null,
        ),
      ),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (from != null) ...[
          chip('v$from'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 18,
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
        chip('v$to', accent: true),
      ],
    );
  }
}
