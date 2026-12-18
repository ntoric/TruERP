import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truerp_mobile/core/theme/app_theme.dart';
import 'package:truerp_mobile/core/update/app_update.dart';
import 'package:truerp_mobile/features/update/update_dialog.dart';

/// Fixed state; no lifecycle listener or network.
class _FixedUpdate extends AppUpdateController {
  _FixedUpdate(this.fixed);
  final AppUpdateState fixed;
  @override
  AppUpdateState build() => fixed;
}

AppVersion v(String s) => AppVersion.tryParse(s)!;

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('versions parse and compare part by part', () {
    expect(AppVersion.tryParse('latest'), isNull);
    expect(v('1.2').compareTo(v('1.2.0')), 0);
    expect(v('v1.10.0') > v('1.9.9'), isTrue);
    expect(v('1.2.0+5') > v('1.2.0+4'), isTrue);
    expect(v('1.2.0+5') < v('1.2.1'), isTrue);
    expect(v('1.4.0+12').label, '1.4.0');
  });

  test('offers need a valid version and an https link', () {
    final ok = UpdateOffer.fromResponse({
      'update': {
        'version': '1.4.0',
        'download_url': 'https://cdn.test/a.apk',
        'release_notes': ' Faster ',
        'min_version': '1.2.0',
      },
    })!;
    expect(ok.version.label, '1.4.0');
    expect(ok.notes, 'Faster');
    expect(ok.minVersion!.label, '1.2.0');

    expect(UpdateOffer.fromResponse({'update': null}), isNull);
    expect(UpdateOffer.fromResponse({'enabled': false}), isNull);
    expect(
      UpdateOffer.fromResponse({
        'update': {'version': 'new', 'download_url': 'https://cdn.test/a'},
      }),
      isNull,
    );
    expect(
      UpdateOffer.fromResponse({
        'update': {'version': '1.0.0', 'download_url': 'ftp://cdn.test/a'},
      }),
      isNull,
    );
  });

  test('update is required only below the minimum version', () {
    final offer = UpdateOffer(
      version: v('2.0.0'),
      url: 'https://cdn.test/a.apk',
      minVersion: v('1.5.0'),
    );
    expect(AppUpdateState(current: v('1.4.9'), offer: offer).mandatory, true);
    expect(AppUpdateState(current: v('1.5.0'), offer: offer).mandatory, false);
    expect(
      AppUpdateState(
        current: v('1.0.0'),
        offer: UpdateOffer(version: v('2.0.0'), url: 'https://x.test/a'),
      ).mandatory,
      false,
    );
  });

  Future<void> openDialog(WidgetTester tester, AppUpdateState state) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appUpdateProvider.overrideWith(() => _FixedUpdate(state))],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showUpdateDialog(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('optional update can be put off', (tester) async {
    await openDialog(
      tester,
      AppUpdateState(
        current: v('1.0.0+1'),
        offer: UpdateOffer(
          version: v('1.4.0+9'),
          url: 'https://cdn.test/a.apk',
          notes: 'Faster billing',
        ),
      ),
    );
    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('v1.0.0'), findsOneWidget);
    expect(find.text('v1.4.0'), findsOneWidget);
    expect(find.text('Faster billing'), findsOneWidget);
    expect(find.text('Download update'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('required update cannot be dismissed', (tester) async {
    await openDialog(
      tester,
      AppUpdateState(
        current: v('1.0.0'),
        offer: UpdateOffer(
          version: v('2.0.0'),
          url: 'https://cdn.test/a.apk',
          minVersion: v('1.5.0'),
        ),
      ),
    );
    expect(find.text('Update required'), findsOneWidget);
    expect(find.text('Later'), findsNothing);

    // Back doesn't close it.
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    await nav.maybePop();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Update required'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
