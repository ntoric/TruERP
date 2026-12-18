import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';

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
}

/// The release the super admin currently offers.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.url,
    this.notes = '',
    this.updatedAt = '',
  });
  final String version;
  final String url;
  final String notes;
  final String updatedAt;

  /// Identifies this release as configured; editing it makes a new one.
  String get id => '$version|$url|$updatedAt';

  /// Null when there's nothing usable to offer.
  static UpdateInfo? fromResponse(dynamic data) {
    final u = data is Map ? data['update'] : null;
    if (u is! Map) return null;
    final url = Uri.tryParse('${u['download_url'] ?? ''}'.trim());
    final version = '${u['version'] ?? ''}';
    // Debug builds may download from a local server over plain HTTP.
    final secure =
        url?.scheme == 'https' || (kDebugMode && url?.scheme == 'http');
    if (url == null || !secure || url.host.isEmpty) return null;
    if (AppVersion.tryParse(version) == null) return null;
    return UpdateInfo(
      version: version,
      url: url.toString(),
      notes: '${u['release_notes'] ?? ''}'.trim(),
      updatedAt: '${u['updated_at'] ?? ''}',
    );
  }
}

/// [unreadable] may be a passing problem (an error page, a cut-off download);
/// [wrong] is a real APK that can't update this app.
enum ApkCheck { ok, wrong, unreadable }

/// The Android side: version, APK checks and the system installer. Every call
/// is safe to make where it isn't available.
class UpdatePlatform {
  const UpdatePlatform();
  static const _channel = MethodChannel('truerp_shop/update');

  Future<({String version, String dir})?> info() async {
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('info');
      final version = m?['version'], dir = m?['dir'];
      return version is String && dir is String
          ? (version: version, dir: dir)
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<ApkCheck> verify(String path) async {
    try {
      final r = await _channel.invokeMethod<String>('verify', {'path': path});
      return ApkCheck.values.asNameMap()[r] ?? ApkCheck.unreadable;
    } catch (_) {
      return ApkCheck.unreadable;
    }
  }

  Future<bool> install(String path) async {
    try {
      return await _channel.invokeMethod<bool>('install', {'path': path}) ??
          false;
    } catch (_) {
      return false;
    }
  }
}

final updatePlatformProvider = Provider<UpdatePlatform>(
  (_) => const UpdatePlatform(),
);

/// Separate from the shop's client: update traffic has its own timeouts and
/// never shows an error.
final updateDioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );
  ref.onDispose(() => dio.close(force: true));
  return dio;
});

class AppUpdateState {
  const AppUpdateState({
    this.available,
    this.downloading = false,
    this.progress,
    this.shouldPrompt = false,
  });

  /// Set only once its file is known to be reachable (or downloaded).
  final UpdateInfo? available;
  final bool downloading;

  /// 0–1, or null when the size isn't known.
  final double? progress;

  /// The update sheet should open by itself.
  final bool shouldPrompt;
}

/// Looks for updates in the background while the app is open. Anything that
/// goes wrong — no link, no network, bad file — just means no update is
/// offered until a later check succeeds.
class AppUpdateController extends Notifier<AppUpdateState> {
  static const checkEvery = Duration(hours: 6);
  static const retryEvery = Duration(minutes: 10);
  static const snoozeFor = Duration(hours: 24);

  static const _kSnooze = 'update_snooze';
  static const _kRejected = 'update_rejected';

  Timer? _timer;
  CancelToken? _cancel;
  bool _checking = false;
  DateTime? _lastCheck;
  bool _prompted = false;

  @override
  AppUpdateState build() {
    final life = AppLifecycleListener(onResume: _onResume);
    ref.onDispose(() {
      life.dispose();
      _timer?.cancel();
      _cancel?.cancel();
    });
    Future.microtask(check);
    return const AppUpdateState();
  }

  void _onResume() {
    final last = _lastCheck;
    if (last == null ||
        state.available == null ||
        DateTime.now().difference(last) > checkEvery) {
      // Not more than once a minute, however often the app is reopened.
      if (last == null ||
          DateTime.now().difference(last) > const Duration(minutes: 1)) {
        check();
      }
    }
  }

  void _next(Duration d) {
    if (!ref.mounted) return;
    _timer?.cancel();
    _timer = Timer(d, check);
  }

  Future<void> check() async {
    if (!ref.mounted || _checking || state.downloading) return;
    _checking = true;
    _lastCheck = DateTime.now();
    var reached = false;
    try {
      reached = await _check();
    } catch (_) {
      if (ref.mounted && !state.downloading) state = const AppUpdateState();
    } finally {
      _checking = false;
      _next(reached ? checkEvery : retryEvery);
    }
  }

  /// Returns whether the check completed (false: try again soon).
  Future<bool> _check() async {
    final dio = ref.read(updateDioProvider);
    final platform = ref.read(updatePlatformProvider);
    final base = ref.read(appConfigProvider).serverUrl;
    final info = await platform.info();
    if (!ref.mounted) return false;
    final current = AppVersion.tryParse(info?.version);
    if (info == null || current == null) return true; // not on Android

    final res = await dio.get<dynamic>('$base/shop-app/version');
    if (!ref.mounted || state.downloading) return false;
    final next = UpdateInfo.fromResponse(res.data);
    final newer =
        next != null &&
        AppVersion.tryParse(next.version)!.compareTo(current) > 0;
    if (!newer || _until(_kRejected, next.id)) {
      state = const AppUpdateState();
      await _clean(info.dir, keep: null);
      return true;
    }

    final file = _file(info.dir, next);
    await _clean(info.dir, keep: file);
    if (!await file.exists() && !await _reachable(dio, next.url)) {
      if (ref.mounted && !state.downloading) state = const AppUpdateState();
      return false;
    }
    if (!ref.mounted || state.downloading) return false;
    state = AppUpdateState(
      available: next,
      shouldPrompt: !_prompted && !_snoozed(next),
    );
    return true;
  }

  /// Asks for the first byte only, then hangs up. Web pages (expired links,
  /// sign-in pages) don't count.
  Future<bool> _reachable(Dio dio, String url) async {
    final cancel = CancelToken();
    try {
      final res = await dio.get<ResponseBody>(
        url,
        cancelToken: cancel,
        options: Options(
          responseType: ResponseType.stream,
          headers: {'range': 'bytes=0-0'},
        ),
      );
      final type = res.headers.value('content-type') ?? '';
      // Listen before hanging up, so the cancellation has somewhere to go.
      unawaited(
        res.data?.stream.listen((_) {}, onError: (_) {}).cancel() ??
            Future<void>.value(),
      );
      return !type.contains('text/html');
    } catch (_) {
      return false;
    } finally {
      cancel.cancel();
    }
  }

  static File _file(String dir, UpdateInfo u) {
    // Stable across launches, unlike hashCode, and safe as a file name.
    final id = u.id.codeUnits.fold(
      0x811c9dc5,
      (h, c) => ((h ^ c) * 0x01000193) & 0xffffffff,
    );
    return File('$dir/shop-${id.toRadixString(16)}.apk');
  }

  /// Removes files left by other versions or interrupted downloads.
  Future<void> _clean(String dir, {File? keep}) async {
    try {
      await for (final f in Directory(dir).list()) {
        if (f is File && f.path != keep?.path) await f.delete();
      }
    } catch (_) {}
  }

  bool _snoozed(UpdateInfo u) => _until(_kSnooze, u.version);

  /// Whether [key] holds [id] with a time that hasn't passed yet.
  bool _until(String key, String id) {
    final v = ref.read(sharedPrefsProvider).getStringList(key);
    if (v == null || v.length != 2 || v[0] != id) return false;
    final until = DateTime.tryParse(v[1]);
    return until != null && DateTime.now().isBefore(until);
  }

  /// The sheet is being shown; don't open it by itself again this launch.
  void markPrompted() {
    _prompted = true;
    state = AppUpdateState(
      available: state.available,
      downloading: state.downloading,
      progress: state.progress,
    );
  }

  /// "Later": stays in Account, but doesn't ask again for a day.
  void snooze() {
    final u = state.available;
    if (u == null) return;
    ref.read(sharedPrefsProvider).setStringList(_kSnooze, [
      u.version,
      DateTime.now().add(snoozeFor).toIso8601String(),
    ]);
  }

  /// Downloads the offered version and opens Android's installer. If that
  /// can't be done the offer quietly goes away until it can.
  Future<void> update() async {
    final u = state.available;
    if (u == null || state.downloading) return;
    final cancel = _cancel = CancelToken();
    state = AppUpdateState(available: u, downloading: true, progress: 0);
    var done = false;
    File? part;
    try {
      final platform = ref.read(updatePlatformProvider);
      final dio = ref.read(updateDioProvider);
      final info = await platform.info();
      if (info != null) {
        final file = _file(info.dir, u);
        if (!await file.exists()) {
          part = File('${file.path}.part');
          var shown = DateTime.fromMillisecondsSinceEpoch(0);
          await dio.download(
            u.url,
            part.path,
            cancelToken: cancel,
            onReceiveProgress: (got, total) {
              final now = DateTime.now();
              if (!ref.mounted ||
                  cancel.isCancelled ||
                  now.difference(shown).inMilliseconds < 80) {
                return;
              }
              shown = now;
              state = AppUpdateState(
                available: u,
                downloading: true,
                progress: total > 0 ? (got / total).clamp(0.0, 1.0) : null,
              );
            },
          );
          await part.rename(file.path);
        }
        if (!cancel.isCancelled && ref.mounted) {
          final check = await platform.verify(file.path);
          if (check == ApkCheck.ok) {
            done =
                !cancel.isCancelled &&
                ref.mounted &&
                await platform.install(file.path);
          } else {
            await file.delete();
            // Wrong app, not newer or differently signed: leave it alone for
            // a day, or until the super admin changes it.
            if (check == ApkCheck.wrong && ref.mounted) {
              await ref.read(sharedPrefsProvider).setStringList(_kRejected, [
                u.id,
                DateTime.now().add(snoozeFor).toIso8601String(),
              ]);
            }
          }
        }
      }
    } catch (_) {
      // Stay silent; a later check offers it again.
    }
    try {
      if (part != null && await part.exists()) await part.delete();
    } catch (_) {}
    if (!ref.mounted || _cancel != cancel) return;
    // Keep offering it if the buyer backs out of the installer or cancels.
    final keep = done || cancel.isCancelled;
    state = AppUpdateState(available: keep ? u : null);
    _next(keep ? checkEvery : retryEvery);
  }

  void cancel() => _cancel?.cancel();
}

final appUpdateProvider = NotifierProvider<AppUpdateController, AppUpdateState>(
  AppUpdateController.new,
);
