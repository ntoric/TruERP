import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:truerp_shop/core/api/shop_api.dart';
import 'package:truerp_shop/core/config/app_config.dart';
import 'package:truerp_shop/core/models/models.dart';
import 'package:truerp_shop/core/state/buyers.dart';
import 'package:truerp_shop/core/state/cart.dart';
import 'package:truerp_shop/core/state/orders.dart';
import 'package:truerp_shop/core/state/shops.dart';
import 'package:truerp_shop/features/catalog/product_detail_screen.dart';
import 'package:truerp_shop/features/checkout/checkout_screen.dart';

import 'fake_shop.dart';

/// Adapter that fails every request like a phone with no connection.
class _Offline implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) => Future.error(
    DioException.connectionError(requestOptions: o, reason: 'offline'),
  );

  @override
  void close({bool force = false}) {}
}

Future<(ProviderContainer, FakeShopBackend)> makeContainer() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final backend = FakeShopBackend();
  final c = ProviderContainer(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      shopApiProvider.overrideWith(
        (ref) => ShopApi(
          ref.watch(appConfigProvider),
          dio: Dio()..httpClientAdapter = backend,
        ),
      ),
    ],
  );
  addTearDown(c.dispose);
  return (c, backend);
}

PublicProduct product({
  double min = 1,
  double? cap,
  bool inStock = true,
  double price = 10,
}) => PublicProduct(
  id: 'x',
  name: 'X',
  unit: 'pc',
  price: price,
  minOrderQty: min,
  maxQty: cap,
  inStock: inStock,
);

void main() {
  group('store config from the super admin', () {
    test(
      'opens the default store; switching ignored when not allowed',
      () async {
        final (c, backend) = await makeContainer();
        backend.otherShops['beta'] = {...backend.shop, 'slug': 'beta'};
        backend.appConfig = {
          ...backend.appConfig,
          'default_slug': 'acme',
          'stores': [
            {'slug': 'acme', 'name': 'Acme'},
          ],
        };
        await c.read(shopsProvider.notifier).refresh();
        final s = c.read(shopsProvider);
        expect(s.hasStores, isTrue);
        expect(s.canSwitch, isFalse);
        expect(c.read(activeSlugProvider), 'acme');
        c.read(shopsProvider.notifier).setActive('beta');
        expect(c.read(activeSlugProvider), 'acme');
      },
    );

    test('switching needs permission and more than one live store', () async {
      final (c, backend) = await makeContainer();
      backend.enableTwoStores();
      await c.read(shopsProvider.notifier).refresh();
      expect(c.read(shopsProvider).canSwitch, isTrue);
      c.read(shopsProvider.notifier).setActive('beta');
      expect(c.read(activeSlugProvider), 'beta');

      // Super admin takes beta out: the app falls back to the default store.
      backend.appConfig = {
        ...backend.appConfig,
        'stores': [(backend.appConfig['stores'] as List).first],
      };
      await c.read(shopsProvider.notifier).refresh();
      expect(c.read(shopsProvider).canSwitch, isFalse);
      expect(c.read(activeSlugProvider), 'acme');
    });

    test('a disabled app has no stores and carries the message', () async {
      final (c, backend) = await makeContainer();
      backend.appConfig = {
        'enabled': false,
        'message': 'Back on Monday',
        'stores': [],
      };
      await c.read(shopsProvider.notifier).refresh();
      final s = c.read(shopsProvider);
      expect(s.hasStores, isFalse);
      expect(s.config.message, 'Back on Monday');
    });

    test('the last config is used when the server can\'t be reached', () async {
      SharedPreferences.setMockInitialValues({
        'app_config':
            '{"enabled":true,"allow_store_switch":false,"default_slug":"acme","stores":[{"slug":"acme","name":"Acme"}]}',
      });
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          shopApiProvider.overrideWith(
            (ref) => ShopApi(
              ref.watch(appConfigProvider),
              dio: Dio()..httpClientAdapter = _Offline(),
            ),
          ),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(activeSlugProvider), 'acme');
      await c.read(shopsProvider.notifier).refresh();
      expect(c.read(shopsProvider).status, ShopsStatus.ready);
      expect(c.read(activeSlugProvider), 'acme');
    });
  });

  group('bulk quantity chips', () {
    test('multiples of a whole MOQ above 1', () {
      expect(bulkQtySuggestions(product(min: 6)), [30, 60, 150, 300]);
    });
    test('round numbers for MOQ 1, capped by stock', () {
      expect(bulkQtySuggestions(product(min: 1, cap: 30)), [5, 10, 25]);
    });
  });

  group('cart line issues', () {
    test('flags below-minimum, over-stock and unavailable lines', () {
      expect(CartLine(product(min: 5), 2).issue, contains('Minimum'));
      expect(CartLine(product(cap: 3), 4).issue, contains('Only 3'));
      expect(CartLine(product(inStock: false), 1).issue, isNotNull);
      expect(CartLine(product(min: 2, cap: 10), 4).issue, isNull);
    });
  });

  group('order body', () {
    final lines = [CartLine(product(), 3)];
    test('existing party sends party_id and phone', () {
      final b = buildOrderBody(
        buyer: const SavedBuyer.existing(
          key: 'party:1',
          partyId: '1',
          name: 'A',
          phone: '98765 43210',
        ),
        lines: lines,
      );
      expect(b['party_id'], '1');
      expect(b['phone'], '98765 43210');
      expect(b.containsKey('business'), isFalse);
      expect(b['items'], [
        {'product_id': 'x', 'quantity': 3.0},
      ]);
    });
    test(
      'new buyer sends the profile, uppercases GSTIN and drops it for individuals',
      () {
        final biz = buildOrderBody(
          buyer: SavedBuyer.draft(
            key: 'd',
            profile: const BuyerProfile(
              name: 'B',
              phone: '9',
              gstin: '29abcde1234f1z5',
            ),
          ),
          lines: lines,
        );
        expect((biz['business'] as Map)['gstin'], '29ABCDE1234F1Z5');
        final ind = buildOrderBody(
          buyer: SavedBuyer.draft(
            key: 'd',
            profile: const BuyerProfile(
              buyerType: 'individual',
              name: 'B',
              phone: '9',
              gstin: '29ABCDE1234F1Z5',
            ),
          ),
          lines: lines,
        );
        expect((ind['business'] as Map)['gstin'], '');
      },
    );
    test('separate delivery address only when not using the one on file', () {
      final b = buildOrderBody(
        buyer: const SavedBuyer.existing(key: 'k', partyId: '1', name: 'A'),
        lines: lines,
        useFileAddress: false,
        address: ' 12 MG Road ',
        city: 'Pune',
      );
      expect(b['shipping_address'], '12 MG Road');
      expect(
        buildOrderBody(
          buyer: const SavedBuyer.existing(key: 'k', partyId: '1', name: 'A'),
          lines: lines,
          address: 'x',
        )['shipping_address'],
        '',
      );
    });
  });

  group('state', () {
    test('cart is kept per store', () async {
      final (c, backend) = await makeContainer();
      backend.enableTwoStores();
      await c.read(shopsProvider.notifier).refresh();
      c.read(cartProvider.notifier).add(product(min: 3));
      expect(c.read(cartProvider).single.quantity, 3);
      c.read(shopsProvider.notifier).setActive('beta');
      expect(c.read(cartProvider), isEmpty);
      c.read(shopsProvider.notifier).setActive('acme');
      expect(c.read(cartProvider), hasLength(1));
    });

    test(
      'a draft becomes the seller\'s party after a verified order; an unverified existing entry is dropped',
      () async {
        final (c, _) = await makeContainer();
        await c.read(shopsProvider.notifier).refresh();
        final buyers = c.read(buyersProvider.notifier);
        final draftKey = buyers.saveDraft(
          const BuyerProfile(name: 'New Co', phone: '9000000001'),
        );
        buyers.afterOrder(
          usedKey: draftKey,
          res: const PlacedOrder(
            orderNumber: 'B2B-1',
            partyId: 'p9',
            buyerMatch: 'created',
            verified: false,
            status: OrderStatus.pending,
            itemCount: 1,
            buyerName: 'New Co',
          ),
          name: 'New Co',
          city: '',
          phone: '9000000001',
        );
        final book = c.read(buyersProvider);
        expect(book.buyers.single.partyId, 'p9');
        expect(book.activeKey, 'party:p9');

        buyers.afterOrder(
          usedKey: 'party:p9',
          res: const PlacedOrder(
            orderNumber: 'B2B-2',
            partyId: 'p9',
            buyerMatch: 'selected',
            verified: false,
            status: OrderStatus.pending,
            itemCount: 1,
            buyerName: 'New Co',
          ),
          name: 'New Co',
          city: '',
          phone: '9000000001',
        );
        expect(c.read(buyersProvider).buyers, isEmpty);
      },
    );

    test(
      'order history picks up seller status changes and flags them',
      () async {
        final (c, backend) = await makeContainer();
        await c.read(shopsProvider.notifier).refresh();
        final p = PublicProduct.fromJson(backend.products.first);
        c.read(cartProvider.notifier).setQty(p, 5);
        final res = await c
            .read(shopApiProvider)
            .placeOrder(
              'acme',
              buildOrderBody(
                buyer: const SavedBuyer.existing(
                  key: 'party:party-1',
                  partyId: 'party-1',
                  name: 'Sharma Traders',
                  phone: '9876543210',
                ),
                lines: c.read(cartProvider),
              ),
            );
        final orders = c.read(ordersProvider.notifier);
        final o = orders.addPlaced(
          slug: 'acme',
          shopName: 'Acme',
          res: res,
          phone: '9876543210',
          cart: c.read(cartProvider),
          showPrice: true,
        );
        expect(o.status, OrderStatus.pending);
        expect(o.canReorder, isTrue);

        backend.setStatus(res.orderNumber, 'dispatched', note: 'Sent via VRL');
        final summary = await orders.refreshOpen(force: true);
        expect(summary.updated, 1);
        final after = orders.byKey(o.key)!;
        expect(after.status, OrderStatus.dispatched);
        expect(after.hasUpdate, isTrue);
        expect(after.displayLines.single.productId, 'p1');
        expect(c.read(unseenUpdatesProvider), 1);
        orders.markSeen(o.key);
        expect(c.read(unseenUpdatesProvider), 0);
      },
    );

    test(
      'adding an order by number needs the phone it was placed with',
      () async {
        final (c, backend) = await makeContainer();
        await c.read(shopsProvider.notifier).refresh();
        final res = await c.read(shopApiProvider).placeOrder('acme', {
          'party_id': 'party-1',
          'phone': '9876543210',
          'items': [
            {'product_id': 'p2', 'quantity': 2},
          ],
        });
        final orders = c.read(ordersProvider.notifier);
        await expectLater(
          orders.addByNumber(
            slug: 'acme',
            shopName: 'Acme',
            orderNumber: res.orderNumber,
            phone: '9999999999',
          ),
          throwsA(
            isA<ShopApiException>().having((e) => e.status, 'status', 404),
          ),
        );
        final o = await orders.addByNumber(
          slug: 'acme',
          shopName: 'Acme',
          orderNumber: res.orderNumber.toLowerCase(),
          phone: '+91 98765 43210',
        );
        expect(o.total, 600);
        expect(o.canReorder, isFalse); // track API has no product ids
        expect(backend.orders, hasLength(1));
      },
    );

    test(
      'revalidate marks products that left the catalogue as unavailable',
      () async {
        final (c, backend) = await makeContainer();
        await c.read(shopsProvider.notifier).refresh();
        final cart = c.read(cartProvider.notifier);
        cart.setQty(PublicProduct.fromJson(backend.products[0]), 2);
        cart.setQty(PublicProduct.fromJson(backend.products[1]), 1);
        backend.products.removeAt(1);
        backend.products[0]['price'] = 130.0;
        expect(await cart.revalidate(), 2);
        final lines = c.read(cartProvider);
        expect(lines[0].product.price, 130);
        expect(lines[1].issue, isNotNull);
      },
    );
  });
}
