import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/common.dart';
import '../data/my_work_repository.dart';

final _time = DateFormat('hh:mm a');
final _day = DateFormat('EEEE, d MMMM');
final _dayShort = DateFormat('d MMM');

String _hours(double h) {
  final m = (h * 60).round();
  return m < 60 ? '${m}m' : '${m ~/ 60}h ${m % 60}m';
}

String _dateLabel(String ymd, DateFormat f) {
  final d = DateTime.tryParse(ymd);
  return d == null ? ymd : f.format(d);
}

/// Home-screen card where staff mark their own attendance for today: check
/// in, half day, absent and check out. Mirrors the web app's My Work page.
class MyAttendanceCard extends ConsumerStatefulWidget {
  const MyAttendanceCard({super.key});

  /// Whether the card has anything to show for [user]. Staff whose login
  /// isn't linked to a staff record get a hint; super admins (usually
  /// owners, not staff) only see the card once they are linked.
  static bool shows(AppUser? user, MyWork? w) {
    if (user == null || w == null) return false;
    if (w.linked) return w.canMark || w.canView;
    return w.canMark && !user.isSuperAdmin;
  }

  @override
  ConsumerState<MyAttendanceCard> createState() => _State();
}

class _State extends ConsumerState<MyAttendanceCard> {
  /// The action being saved: a status, or `out`.
  String _saving = '';

  // The day may have changed while the app sat in the background.
  late final _life = AppLifecycleListener(
    onResume: () => ref.invalidate(myWorkProvider),
  );

  @override
  void initState() {
    super.initState();
    _life;
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> _send(
    String action,
    Future<void> Function() call,
    String ok,
  ) async {
    setState(() => _saving = action);
    try {
      await call();
      if (mounted) showSnack(context, ok);
    } catch (e) {
      if (mounted) {
        showSnack(
          context,
          e is ApiException ? e.message : 'Unable to save attendance',
          error: true,
        );
      }
    } finally {
      // Reload after failures too: the request may have gone through, or a
      // manager may have marked the day meanwhile.
      ref.invalidate(myWorkProvider);
      if (mounted) setState(() => _saving = '');
    }
  }

  void _mark(String status, String ok) =>
      _send(status, () => ref.read(myWorkRepositoryProvider).mark(status), ok);

  Future<void> _markAbsent() async {
    final yes = await confirmSheet(
      context,
      title: 'Mark yourself absent today?',
      message: 'Only your manager can change this afterwards.',
      confirmLabel: 'Mark absent',
      destructive: true,
    );
    if (yes) _mark('absent', 'Marked absent for today');
  }

  Future<void> _checkOut(MyAttendance open) async {
    final yes = await confirmSheet(
      context,
      title: 'Check out now?',
      message:
          'You checked in at ${open.checkIn == null ? '—' : _time.format(open.checkIn!)}. '
          'You can\'t check in again for the same day.',
      confirmLabel: 'Check out',
    );
    if (yes) {
      _send(
        'out',
        () => ref.read(myWorkRepositoryProvider).checkOut(),
        'Checked out',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final async = ref.watch(myWorkProvider);
    final w = async.asData?.value;

    if (async.hasError && w == null) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.event_busy_rounded),
          title: const Text('Couldn\'t load your attendance'),
          trailing: TextButton(
            onPressed: () => ref.invalidate(myWorkProvider),
            child: const Text('Retry'),
          ),
        ),
      );
    }
    if (!MyAttendanceCard.shows(user, w)) return const SizedBox.shrink();
    final work = w!;

    if (!work.linked) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.link_off_rounded),
          title: Text('Attendance'),
          subtitle: Text(
            'Your login isn\'t linked to a staff record. '
            'Ask your administrator to link it.',
          ),
        ),
      );
    }

    final record = work.attendance;
    final open = work.openShift;
    final busy = _saving.isNotEmpty;

    var summary = 'You haven\'t been marked for today yet.';
    if (record?.checkIn != null) {
      summary = 'Checked in ${_time.format(record!.checkIn!)}';
      if (record.checkOut != null) {
        summary +=
            ' · Checked out ${_time.format(record.checkOut!)}'
            ' · ${_hours(record.workHours)}';
      }
    } else if (record != null) {
      summary = 'Marked for today.';
    }

    Widget spinnerOr(String action, Widget icon) => _saving == action
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : icon;

    final buttons = <Widget>[
      if (work.canCheckIn)
        FilledButton.icon(
          onPressed: busy
              ? null
              : () => _mark(record?.status ?? 'present', 'Checked in'),
          icon: spinnerOr(
            record?.status ?? 'present',
            const Icon(Icons.login_rounded),
          ),
          label: const Text('Check in'),
        ),
      if (work.canCheckIn && record == null) ...[
        OutlinedButton.icon(
          onPressed: busy
              ? null
              : () => _mark('half_day', 'Checked in for a half day'),
          icon: spinnerOr('half_day', const Icon(Icons.timelapse_rounded)),
          label: const Text('Half day'),
        ),
        OutlinedButton.icon(
          onPressed: busy ? null : _markAbsent,
          icon: spinnerOr('absent', const Icon(Icons.event_busy_rounded)),
          label: const Text('Absent'),
        ),
      ],
      if (work.canCheckOut)
        (work.canCheckIn ? OutlinedButton.icon : FilledButton.icon)(
          onPressed: busy ? null : () => _checkOut(open!),
          icon: spinnerOr('out', const Icon(Icons.logout_rounded)),
          label: const Text('Check out'),
        ),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const IconBadge(
                  Icons.event_available_rounded,
                  color: Color(0xFFDB2777),
                  size: 36,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'My attendance',
                        style: context.text.titleSmall?.copyWith(fontSize: 15),
                      ),
                      Text(
                        _dateLabel(work.today, _day),
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (record != null)
                  StatusChip(
                    record.status,
                    label: titleCaseStatus(record.status),
                  ),
              ],
            ),
            const SizedBox(height: Spacing.md),
            Text(summary, style: context.text.bodyMedium),
            if (open != null && open.date != work.today) ...[
              const SizedBox(height: Spacing.xs),
              Text(
                'Your shift from ${_dateLabel(open.date, _dayShort)} is still '
                'open (in at ${open.checkIn == null ? '—' : _time.format(open.checkIn!)}).',
                style: context.text.bodySmall?.copyWith(
                  color: StatusColors.warning,
                ),
              ),
            ],
            if (!work.staffActive) ...[
              const SizedBox(height: Spacing.xs),
              Text(
                'Your staff record is inactive, so attendance can\'t be marked.',
                style: context.text.bodySmall?.copyWith(
                  color: StatusColors.warning,
                ),
              ),
            ],
            if (buttons.isNotEmpty) ...[
              const SizedBox(height: Spacing.md),
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: buttons,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// `half_day` → `Half day`.
String titleCaseStatus(String s) {
  final t = s.replaceAll('_', ' ');
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}
