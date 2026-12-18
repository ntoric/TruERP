import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../api/api_client.dart';
import '../config/app_config.dart';

/// Whether this build checks the server for newer versions.
///
/// On by default for builds distributed directly (APK / enterprise). Store
/// builds must turn it off — Play Store and App Store forbid self-updating:
///
///     flutter build appbundle --dart-define=IN_APP_UPDATES=false
///     flutter build ipa       --dart-define=IN_APP_UPDATES=false
///
/// It's a compile-time constant, so with it off the checker, popup and
/// "Check for updates" entry are tree-shaken out of the build.
const kInAppUpdates = bool.fromEnvironment(
  'IN_APP_UPDATES',
  defaultValue: true,
);

/// A version like `1.2.0` or `1.2.0+5`, comparable part by part.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.parts);
  final List<int> parts;

  static final _pattern = RegExp(
    r'^v?(\d{1,6})\.(\d{1,6})(?:\.(\d{1,6}))?(?:\+(\d{1,9}))?$',
  );

  static AppVersion? tryParse(String? v) {
    final m = _pattern.firstMatch((v ?? '').trim().toLowerCase());
    return m == null
        ? null
        : AppVersion([for (var i = 1; i <= 4; i++) int.parse(m[i] ?? '0')]);
  }

  @override
  int compareTo(AppVersion o) {
    for (var i = 0; i < 4; i++) {
      if (parts[i] != o.parts[i]) return parts[i].compareTo(o.parts[i]);
    }
    return 0;
  }

  bool operator >(AppVersion o) => compareTo(o) > 0;
  bool operator <(AppVersion o) => compareTo(o) < 0;

  /// `1.4.0` (build number dropped) for display.
  String get label => '${parts[0]}.${parts[1]}.${parts[2]}';
}

/// The version the server offers.
class UpdateOffer {
  const UpdateOffer({
    required this.version,
    required this.url,
    this.notes = '',
    this.minVersion,
  });
  final AppVersion version;
  final String url;
  final String notes;
  final AppVersion? minVersion;

  /// Null when the response offers nothing usable.
  static UpdateOffer? fromResponse(dynamic data) {
    final u = data is Map ? data['update'] : null;
    if (u is! Map) return null;
    final version = AppVersion.tryParse('${u['version'] ?? ''}');
    final url = Uri.tryParse('${u['download_url'] ?? ''}'.trim());
    // Debug builds may download from a local server over plain HTTP.
    final secure =
        url?.scheme == 'https' || (kDebugMode && url?.scheme == 'http');
    if (version == null || url == null || !secure || url.host.isEmpty) {
      return null;
    }
    return UpdateOffer(
      version: version,
      url: url.toString(),
      notes: '${u['release_notes'] ?? ''}'.trim(),
      minVersion: AppVersion.tryParse('${u['min_version'] ?? ''}'),
    );
  }
}

/// The installed version, e.g. `1.0.0+1`. Null where it can't be read.
final installedVersionProvider = FutureProvider<AppVersion?>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    final build = info.buildNumber.isEmpty ? '' : '+${info.buildNumber}';
    return AppVersion.tryParse('${info.version}$build');
  } catch (_) {
    return null;
  }
});

class AppUpdateState {
  const AppUpdateState({this.current, this.offer, this.shouldPrompt = false});
  final AppVersion? current;

  /// Set only when it's newer than [current].
  final UpdateOffer? offer;

  /// The popup should open by itself.
  final bool shouldPrompt;

  /// The installed version is below the minimum: the popup can't be dismissed.
  bool get mandatory {
    final min = offer?.minVersion;
    return current != null && min != null && current! < min;
  }
}

enum UpdateCheckResult { available, upToDate, failed, unsupported }

/// Checks the server at launch, when the app comes back after a while, and
/// on demand. Background failures are silent.
class AppUpdateController extends Notifier<AppUpdateState> {
  static const checkEvery = Duration(hours: 6);
  static const snoozeFor = Duration(hours: 24);
  static const _kSnooze = 'update_snooze';

  DateTime? _lastCheck;
  bool _checking = false;
  bool _prompted = false;

  @override
  AppUpdateState build() {
    if (!kInAppUpdates) return const AppUpdateState();
    final life = AppLifecycleListener(onResume: _onResume);
    ref.onDispose(life.dispose);
    Future.microtask(check);
    return const AppUpdateState();
  }

  /// Only Android and iOS builds are offered updates.
  static bool get supported =>
      kInAppUpdates && !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  void _onResume() {
    final last = _lastCheck;
    if (last == null || DateTime.now().difference(last) > checkEvery) check();
  }

  Future<UpdateCheckResult> check({bool manual = false}) async {
    if (!supported) return UpdateCheckResult.unsupported;
    if (_checking) return UpdateCheckResult.failed;
    _checking = true;
    _lastCheck = DateTime.now();
    try {
      final current = await ref.read(installedVersionProvider.future);
      if (!ref.mounted) return UpdateCheckResult.failed;
      if (current == null) return UpdateCheckResult.unsupported;
      final res = await ref
          .read(apiClientProvider)
          .get(
            '/app-update',
            query: {'platform': Platform.isIOS ? 'ios' : 'android'},
          );
      if (!ref.mounted) return UpdateCheckResult.failed;
      final offer = UpdateOffer.fromResponse(res);
      if (offer == null || !(offer.version > current)) {
        state = AppUpdateState(current: current);
        return UpdateCheckResult.upToDate;
      }
      final next = AppUpdateState(current: current, offer: offer);
      state = AppUpdateState(
        current: current,
        offer: offer,
        // A manual check shows the popup itself; required updates always ask.
        shouldPrompt:
            !manual &&
            (next.mandatory || (!_prompted && !_snoozed(offer.version))),
      );
      return UpdateCheckResult.available;
    } catch (_) {
      return UpdateCheckResult.failed;
    } finally {
      _checking = false;
    }
  }

  bool _snoozed(AppVersion v) {
    final s = ref.read(sharedPrefsProvider).getStringList(_kSnooze);
    if (s == null || s.length != 2 || s[0] != v.parts.join('.')) return false;
    final until = DateTime.tryParse(s[1]);
    return until != null && DateTime.now().isBefore(until);
  }

  /// The popup is on screen; don't open it by itself again this launch.
  void markPrompted() {
    _prompted = true;
    state = AppUpdateState(current: state.current, offer: state.offer);
  }

  /// "Later": don't ask about this version again for a day.
  void snooze() {
    final v = state.offer?.version;
    if (v == null) return;
    ref.read(sharedPrefsProvider).setStringList(_kSnooze, [
      v.parts.join('.'),
      DateTime.now().add(snoozeFor).toIso8601String(),
    ]);
  }
}

final appUpdateProvider = NotifierProvider<AppUpdateController, AppUpdateState>(
  AppUpdateController.new,
);
