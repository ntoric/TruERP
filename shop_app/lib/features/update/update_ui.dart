import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/update/app_update.dart';
import '../../shared/fluid.dart';

/// Opens the update sheet by itself, once per launch.
void promptForUpdate(BuildContext context, WidgetRef ref) {
  if (!ref.read(appUpdateProvider).shouldPrompt) return;
  ref.read(appUpdateProvider.notifier).markPrompted();
  showUpdateSheet(context);
}

Future<void> showUpdateSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  builder: (_) => const _UpdateSheet(),
);

class _UpdateSheet extends ConsumerStatefulWidget {
  const _UpdateSheet();

  @override
  ConsumerState<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends ConsumerState<_UpdateSheet> {
  /// The sheet slides away over several frames; keep its content meanwhile.
  UpdateInfo? _info;

  void _close() {
    final route = ModalRoute.of(context);
    if (route != null && route.isCurrent) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appUpdateProvider, (prev, next) {
      // Done, or no longer possible: either way there's nothing left to show.
      final finished = (prev?.downloading ?? false) && !next.downloading;
      if (finished || next.available == null) _close();
    });
    final t = Theme.of(context);
    final s = ref.watch(appUpdateProvider);
    final info = _info = s.available ?? _info;
    if (info == null) return const SizedBox.shrink();
    final ctrl = ref.read(appUpdateProvider.notifier);
    final pct = s.progress;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Spacing.xl,
            0,
            Spacing.xl,
            Spacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: BrandBackdrop(
                  radius: BorderRadius.circular(24),
                  shadow: t.brightness == Brightness.light,
                  child: const SizedBox.square(
                    dimension: 72,
                    child: Icon(
                      Icons.system_update_rounded,
                      size: 34,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Spacing.lg),
              Text(
                'Update available',
                textAlign: TextAlign.center,
                style: t.textTheme.titleLarge,
              ),
              const SizedBox(height: Spacing.xs),
              Text(
                'Version ${info.version.split('+').first} of TruERP Shop is ready to install.',
                textAlign: TextAlign.center,
                style: t.textTheme.bodyMedium?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                ),
              ),
              if (info.notes.isNotEmpty) ...[
                const SizedBox(height: Spacing.lg),
                Container(
                  padding: const EdgeInsets.all(Spacing.lg),
                  decoration: BoxDecoration(
                    color: t.colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(Radii.card),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('What\'s new', style: t.textTheme.titleSmall),
                      const SizedBox(height: Spacing.xs),
                      Text(info.notes, style: t.textTheme.bodyMedium),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: Spacing.xl),
              if (s.downloading) ...[
                if (pct == null)
                  const LinearProgressIndicator(
                    minHeight: 8,
                    borderRadius: BorderRadius.all(Radius.circular(999)),
                  )
                else
                  GradientProgress(value: pct),
                const SizedBox(height: Spacing.sm),
                Text(
                  pct == null
                      ? 'Downloading…'
                      : 'Downloading… ${(pct * 100).round()}%',
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodySmall,
                ),
                const SizedBox(height: Spacing.md),
                OutlinedButton(
                  onPressed: ctrl.cancel,
                  child: const Text('Cancel'),
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: ctrl.update,
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Update now'),
                ),
                const SizedBox(height: Spacing.sm),
                TextButton(
                  onPressed: () {
                    ctrl.snooze();
                    _close();
                  },
                  child: const Text('Later'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Row that appears only while an update is available.
class UpdateTile extends ConsumerWidget {
  const UpdateTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appUpdateProvider);
    final info = s.available;
    if (info == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.md),
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.xs,
          ),
          leading: const IconTile(Icons.system_update_rounded),
          title: const Text('Update available'),
          subtitle: Text(
            s.downloading
                ? 'Downloading…'
                : 'Version ${info.version.split('+').first}',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => showUpdateSheet(context),
        ),
      ),
    );
  }
}
