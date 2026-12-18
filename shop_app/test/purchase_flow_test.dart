import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:truerp_shop/app.dart';
import 'package:truerp_shop/core/api/shop_api.dart';
import 'package:truerp_shop/core/config/app_config.dart';
import 'package:truerp_shop/core/theme/app_theme.dart';

import 'fake_shop.dart';

/// Pumps frames for [d] without waiting for spinners to settle.
Future<void> wait(
  WidgetTester t, [
  Duration d = const Duration(milliseconds: 600),
]) async {
  for (var i = 0; i < d.inMilliseconds ~/ 50; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(() async {
    AppTheme.useGoogleFonts = false;
    await initializeDateFormatting('en_IN');
  });

  testWidgets(
    'buyer opens the store, orders as an existing business and tracks it',
    (t) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final backend = FakeShopBackend();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            shopApiProvider.overrideWith(
              (ref) => ShopApi(
                ref.watch(appConfigProvider),
                dio: Dio()..httpClientAdapter = backend,
              ),
            ),
          ],
          child: const ShopApp(),
        ),
      );
      await wait(t);

      // 1. The app opens straight into the store the super admin set up;
      // with one store there is no switcher.
      expect(find.byTooltip('Switch store'), findsNothing);

      // 2. Catalogue.
      expect(find.text('Acme Wholesale'), findsOneWidget);
      expect(find.text('Diwali offers live'), findsOneWidget);
      expect(find.text('Masala Chips 50g'), findsOneWidget);
      expect(find.text('Unavailable'), findsOneWidget); // out-of-stock peanuts
      await t.tap(find.text('Add').first);
      await wait(t);

      // 3. Cart: below the ₹500 minimum until the quantity goes up.
      await t.tap(find.text('Cart').last);
      await wait(t);
      expect(find.text('Minimum order is ₹500'), findsOneWidget);
      expect(find.textContaining('Add ₹260 more'), findsWidgets);
      for (var i = 0; i < 3; i++) {
        await t.tap(find.byTooltip('Increase').first);
        await t.pump();
      }
      await wait(t);
      expect(find.text('Checkout · ₹600'), findsOneWidget);
      await t.tap(find.text('Checkout · ₹600'));
      await wait(t);

      // 4. Checkout: find the existing account and confirm with its phone.
      await t.tap(find.text('I\'ve ordered before'));
      await wait(t);
      await t.enterText(find.byType(TextField).last, 'sharma');
      await wait(t, const Duration(milliseconds: 900));
      await t.tap(find.text('Sharma Traders'));
      await wait(t);
      await t.enterText(
        find.widgetWithText(TextField, 'Registered phone number'),
        '98765 43210',
      );
      await t.tap(find.text('Order as this business'));
      await wait(t);
      expect(find.text('Account with seller'), findsOneWidget);
      expect(find.text('98765 43210'), findsOneWidget);

      await t.tap(find.text('Place order · ₹600'));
      await wait(t, const Duration(seconds: 1));

      // 5. Confirmation.
      expect(find.text('Order placed'), findsOneWidget);
      expect(find.text('B2B-0001'), findsOneWidget);
      final body =
          backend.requests.lastWhere((r) => r.method == 'POST').data as Map;
      expect(body['party_id'], 'party-1');
      expect(body['items'], [
        {'product_id': 'p1', 'quantity': 5.0},
      ]);

      // 6. The seller dispatches it; tracking shows the new status.
      backend.setStatus(
        'B2B-0001',
        'dispatched',
        note: 'Sent via VRL Logistics',
      );
      await t.tap(find.text('Track this order'));
      await wait(t, const Duration(seconds: 1));
      expect(find.text('Dispatched'), findsWidgets);
      expect(find.text('“Sent via VRL Logistics”'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Order these again'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Order these again'), findsOneWidget);

      // 7. Order history lists it; the cart is empty.
      await t.pageBack();
      await wait(t);
      expect(find.text('My orders'), findsOneWidget);
      expect(find.text('B2B-0001'), findsOneWidget);
      await t.tap(find.text('Cart').last);
      await wait(t);
      expect(find.text('Your cart is empty'), findsOneWidget);
    },
  );

  testWidgets('a new buyer can register their business at checkout', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({
      'shops':
          '{"shops":[{"slug":"acme","name":"Acme Wholesale"}],"active":"acme"}',
      'cart:acme':
          '[{"product":{"id":"p2","name":"Cola 600ml","unit":"crate","price":300.0,"min_order_qty":1.0,"in_stock":true,"stock_qty":10.0,"max_qty":10.0},"quantity":2.0}]',
    });
    final prefs = await SharedPreferences.getInstance();
    final backend = FakeShopBackend();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          shopApiProvider.overrideWith(
            (ref) => ShopApi(
              ref.watch(appConfigProvider),
              dio: Dio()..httpClientAdapter = backend,
            ),
          ),
        ],
        child: const ShopApp(),
      ),
    );
    await wait(t);
    await t.tap(find.text('Cart').last);
    await wait(t);
    await t.tap(find.text('Checkout · ₹600'));
    await wait(t);
    await t.tap(find.text('I\'m a new buyer'));
    await wait(t);

    await t.ensureVisible(find.text('Save business'));
    await t.pump();
    await t.tap(find.text('Save business'));
    await t.pump();
    await t.dragUntilVisible(
      find.text('Business name is required'),
      find.byType(ListView),
      const Offset(0, 300),
    );
    expect(find.text('Business name is required'), findsOneWidget);

    await t.enterText(
      find.widgetWithText(TextFormField, 'Business name *'),
      'Gupta Kirana',
    );
    await t.enterText(
      find.widgetWithText(TextFormField, 'Phone number *'),
      '9123456789',
    );
    await t.enterText(
      find.widgetWithText(TextFormField, 'GSTIN'),
      '27abcde1234f1z5',
    );
    await t.enterText(
      find.widgetWithText(TextFormField, 'Address *'),
      'Shop 4, Market Yard',
    );
    await t.ensureVisible(find.text('Save business'));
    await t.pump();
    await t.tap(find.text('Save business'));
    await wait(t);

    expect(find.text('Gupta Kirana'), findsOneWidget);
    await t.tap(find.text('Place order · ₹600'));
    await wait(t, const Duration(seconds: 1));
    expect(find.text('Order placed'), findsOneWidget);
    final body =
        backend.requests.lastWhere((r) => r.method == 'POST').data as Map;
    expect((body['business'] as Map)['gstin'], '27ABCDE1234F1Z5');
    // The new business is now saved as the seller's party for next time.
    expect(prefs.getString('buyers:acme'), contains('"party_id":"party-2"'));
  });

  Future<FakeShopBackend> pumpApp(
    WidgetTester t,
    void Function(FakeShopBackend) setup,
  ) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final backend = FakeShopBackend();
    setup(backend);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          shopApiProvider.overrideWith(
            (ref) => ShopApi(
              ref.watch(appConfigProvider),
              dio: Dio()..httpClientAdapter = backend,
            ),
          ),
        ],
        child: const ShopApp(),
      ),
    );
    await wait(t, const Duration(seconds: 1));
    return backend;
  }

  testWidgets(
    'store switcher appears only when the super admin allows several stores',
    (t) async {
      await pumpApp(t, (b) => b.enableTwoStores());
      expect(find.text('Acme Wholesale'), findsOneWidget);
      await t.tap(find.byTooltip('Switch store'));
      await wait(t);
      await t.tap(find.text('Beta Traders').last);
      await wait(t, const Duration(seconds: 1));
      expect(find.text('Beta Traders'), findsOneWidget);
      expect(
        find.text('Diwali offers live'),
        findsNothing,
      ); // beta's own storefront

      await t.tap(find.text('Account'));
      await wait(t);
      expect(find.text('Switch'), findsOneWidget);
    },
  );

  testWidgets('a switched-off app shows the super admin\'s message', (t) async {
    await pumpApp(
      t,
      (b) => b.appConfig = {
        'enabled': false,
        'message': 'Orders reopen on Monday.',
        'stores': [],
      },
    );
    expect(find.text('Ordering unavailable'), findsOneWidget);
    expect(find.text('Orders reopen on Monday.'), findsOneWidget);
    expect(find.text('Shop'), findsNothing); // no bottom navigation
  });
}
