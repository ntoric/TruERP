import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:truerp_shop/core/config/app_config.dart';
import 'package:truerp_shop/core/update/app_update.dart';
import 'package:truerp_shop/features/update/update_ui.dart';

class FakePlatform extends UpdatePlatform {
  FakePlatform(this.dir);
  final String dir;
  String version = '1.1.0+2';
  ApkCheck check = ApkCheck.ok;
  final installed = <String>[];

  @override
  Future<({String version, String dir})?> info() async =>
      (version: version, dir: dir);
  @override
  Future<ApkCheck> verify(String path) async => check;
  @override
  Future<bool> install(String path) async {
    installed.add(path);
    return true;
  }
}

class FakeCdn implements HttpClientAdapter {
  Object? update = {
    'version': '1.2.0',
    'download_url': 'https://cdn.test/shop.apk',
    'release_notes': 'Faster checkout',
    'updated_at': 'a',
  };
  bool apiUp = true;
  int apkStatus = 200;
  bool apkUp = true;
  bool cutOff = false;
  String apkType = 'application/vnd.android.package-archive';
  String? rawBody;
  int downloads = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    if (o.uri.path.endsWith('/shop-app/version')) {
      if (!apiUp) throw const SocketException('offline');
      return ResponseBody.fromString(
        rawBody ?? _json({'update': update}),
        200,
        headers: {
          'content-type': ['application/json'],
        },
      );
    }
    if (!apkUp) throw const SocketException('offline');
    final probe = o.headers.containsKey('range');
    if (!probe) downloads++;
    Stream<Uint8List> body() async* {
      yield Uint8List(10);
      if (cutOff && !probe) throw const SocketException('reset');
    }

    return ResponseBody(
      body(),
      probe && apkStatus == 200 ? 206 : apkStatus,
      headers: {
        'content-type': [apkType],
      },
    );
  }

  static String _json(Object? v) => switch (v) {
    Map() =>
      '{${v.entries.map((e) => '"${e.key}":${_json(e.value)}').join(',')}}',
    null => 'null',
    _ => '"$v"',
  };

  @override
  void close({bool force = false}) {}
}

class StubUpdate extends AppUpdateController {
  @override
  AppUpdateState build() => const AppUpdateState(
    available: UpdateInfo(
      version: '1.2.0+3',
      url: 'https://cdn.test/a.apk',
      notes: 'Faster checkout',
    ),
    shouldPrompt: true,
  );

  bool snoozed = false;
  @override
  void snooze() => snoozed = true;

  @override
  Future<void> update() async {
    state = AppUpdateState(
      available: state.available,
      downloading: true,
      progress: 0.4,
    );
  }

  void fail() => state = const AppUpdateState();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('versions compare by number, then build', () {
    AppVersion v(String s) => AppVersion.tryParse(s)!;
    expect(v('1.10.0').compareTo(v('1.9.9')), greaterThan(0));
    expect(v('v1.2').compareTo(v('1.2.0')), 0);
    expect(v('1.1.0+3').compareTo(v('1.1.0+2')), greaterThan(0));
    expect(v('1.1.0').compareTo(v('1.1.0+2')), lessThan(0));
    for (final bad in [null, '', '1', 'abc', '1.2.3.4', '1.2.0-beta']) {
      expect(AppVersion.tryParse(bad), isNull);
    }
  });

  group('background check', () {
    late Directory dir;
    late FakePlatform platform;
    late FakeCdn cdn;
    late ProviderContainer c;

    Future<void> start() async {
      final prefs = await SharedPreferences.getInstance();
      c = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          updatePlatformProvider.overrideWithValue(platform),
          updateDioProvider.overrideWithValue(Dio()..httpClientAdapter = cdn),
        ],
      );
      c.listen(appUpdateProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }

    AppUpdateState state() => c.read(appUpdateProvider);
    AppUpdateController ctrl() => c.read(appUpdateProvider.notifier);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      dir = await Directory.systemTemp.createTemp('upd');
      platform = FakePlatform(dir.path);
      cdn = FakeCdn();
    });
    tearDown(() async {
      c.dispose();
      await dir.delete(recursive: true);
    });

    test('offers a newer version, downloads and installs it', () async {
      await start();
      expect(state().available?.version, '1.2.0');
      expect(state().shouldPrompt, isTrue);
      expect(cdn.downloads, 0); // only probed until the buyer agrees
      await ctrl().update();
      expect(platform.installed, hasLength(1));
      expect(File(platform.installed.single).lengthSync(), 10);
      // Backed out of the installer: still offered, not downloaded again.
      expect(state().available, isNotNull);
      await ctrl().update();
      expect(cdn.downloads, 1);
      expect(platform.installed, hasLength(2));
    });

    test('the file is removed once the new version is running', () async {
      await start();
      await ctrl().update();
      platform.version = '1.2.0+3';
      await ctrl().check();
      expect(state().available, isNull);
      expect(dir.listSync(), isEmpty);
    });

    test('silent for the same, older, unset or unusable versions', () async {
      await start();
      for (final u in <Object?>[
        null,
        'nonsense',
        {'version': '1.1.0', 'download_url': 'https://cdn.test/a.apk'},
        {'version': '1.1.0+2', 'download_url': 'https://cdn.test/a.apk'},
        {'version': '1.0.9', 'download_url': 'https://cdn.test/a.apk'},
        {'version': '1.2.0', 'download_url': ''},
        {'version': '1.2.0', 'download_url': 'not a link'},
        {'version': '1.2.0', 'download_url': 'ftp://cdn.test/a.apk'},
        {'version': 'next', 'download_url': 'https://cdn.test/a.apk'},
      ]) {
        cdn.update = u;
        await ctrl().check();
        expect(state().available, isNull, reason: '$u');
      }
      for (final raw in ['', '[]', 'null', '<html>', '{bad']) {
        cdn.rawBody = raw;
        await ctrl().check();
        expect(state().available, isNull, reason: raw);
      }
    });

    test('silent while unreachable, offered once reachable', () async {
      cdn.apiUp = false;
      await start();
      expect(state().available, isNull);
      cdn
        ..apiUp = true
        ..apkUp = false;
      await ctrl().check();
      expect(state().available, isNull);
      cdn
        ..apkUp = true
        ..apkStatus = 404;
      await ctrl().check();
      expect(state().available, isNull);
      cdn
        ..apkStatus = 200
        ..apkType = 'text/html; charset=utf-8';
      await ctrl().check();
      expect(state().available, isNull);
      cdn.apkType = 'application/octet-stream';
      await ctrl().check();
      expect(state().available, isNotNull);
    });

    test('a failed download goes quiet, then can be tried again', () async {
      await start();
      cdn.cutOff = true;
      await ctrl().update();
      expect(state().available, isNull);
      expect(state().downloading, isFalse);
      expect(dir.listSync(), isEmpty);
      expect(platform.installed, isEmpty);
      cdn.cutOff = false;
      await ctrl().check();
      expect(state().available, isNotNull);
    });

    test('an unreadable file is retried; a wrong APK is set aside', () async {
      await start();
      platform.check = ApkCheck.unreadable;
      await ctrl().update();
      expect(state().available, isNull);
      await ctrl().check();
      expect(state().available, isNotNull);

      platform.check = ApkCheck.wrong;
      await ctrl().update();
      await ctrl().check();
      expect(state().available, isNull);
      expect(platform.installed, isEmpty);
      // Until the super admin changes it.
      cdn.update = {...cdn.update! as Map, 'updated_at': 'b'};
      await ctrl().check();
      expect(state().available, isNotNull);
    });

    test('Later stops the prompt but keeps the offer', () async {
      await start();
      ctrl().snooze();
      await ctrl().check();
      expect(state().available, isNotNull);
      expect(state().shouldPrompt, isFalse);
      cdn.update = {...cdn.update! as Map, 'version': '1.3.0'};
      await ctrl().check();
      expect(state().shouldPrompt, isTrue);
    });
  });

  testWidgets('sheet: update shows progress and closes quietly on failure', (
    t,
  ) async {
    final stub = StubUpdate();
    await t.pumpWidget(
      ProviderScope(
        overrides: [appUpdateProvider.overrideWith(() => stub)],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => Column(
                children: [
                  const UpdateTile(),
                  TextButton(
                    onPressed: () => promptForUpdate(context, ref),
                    child: const Text('prompt'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('prompt'));
    await t.pumpAndSettle();
    expect(find.textContaining('Version 1.2.0 of TruERP Shop'), findsOneWidget);
    expect(find.text('Faster checkout'), findsOneWidget);
    await t.tap(find.text('Later'));
    await t.pumpAndSettle();
    expect(stub.snoozed, isTrue);
    expect(find.text('Update now'), findsNothing);

    // Prompts once; after that it's opened from Account.
    await t.tap(find.text('prompt'));
    await t.pumpAndSettle();
    expect(find.text('Update now'), findsNothing);
    await t.tap(find.text('Update available'));
    await t.pumpAndSettle();
    await t.tap(find.text('Update now'));
    await t.pumpAndSettle();
    expect(find.text('Downloading… 40%'), findsOneWidget);
    stub.fail();
    await t.pumpAndSettle();
    expect(find.textContaining('Downloading'), findsNothing);
    expect(find.text('Update available'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });
}
