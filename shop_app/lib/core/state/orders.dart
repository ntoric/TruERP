import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/shop_api.dart';
import '../config/app_config.dart';
import '../models/models.dart';
import 'cart.dart';
import 'local_json.dart';

/// An order in the buyer's history on this device: placed from the app, or
/// added by its number and phone. Its live state comes from the track API.
class LocalOrder {
  const LocalOrder({
    required this.slug,
    required this.shopName,
    required this.orderNumber,
    required this.phone,
    required this.buyerName,
    required this.placedAt,
    this.itemCount = 0,
    this.totalAmount,
    this.lines = const [],
    this.tracked,
    this.syncedAt,
    this.hasUpdate = false,
    this.verified = true,
  });

  final String slug;
  final String shopName;
  final String orderNumber;

  /// The phone the order was placed with — needed to track it.
  final String phone;
  final String buyerName;
  final DateTime placedAt;
  final int itemCount;
  final double? totalAmount;

  /// Lines as ordered, with product ids when placed from this app.
  final List<OrderLine> lines;
  final TrackedOrder? tracked;
  final DateTime? syncedAt;

  /// Status changed since the buyer last opened the order.
  final bool hasUpdate;

  /// False when the seller still has to confirm who placed it.
  final bool verified;

  String get key => '$slug|$orderNumber';
  OrderStatus get status => tracked?.status ?? OrderStatus.pending;
  double? get total => tracked?.totalAmount ?? totalAmount;
  int get count => tracked?.itemCount ?? itemCount;

  /// Tracked lines, with product ids from the original order where the names match.
  List<OrderLine> get displayLines {
    final live = tracked?.items;
    if (live == null || live.isEmpty) return lines;
    final ids = <String, String?>{for (final l in lines) l.name: l.productId};
    return [for (final l in live) l.withProductId(ids[l.name])];
  }

  bool get canReorder => lines.any((l) => l.productId != null);

  LocalOrder copyWith({
    TrackedOrder? tracked,
    DateTime? syncedAt,
    bool? hasUpdate,
  }) => LocalOrder(
    slug: slug,
    shopName: shopName,
    orderNumber: orderNumber,
    phone: phone,
    buyerName: tracked?.buyerName.isNotEmpty == true
        ? tracked!.buyerName
        : buyerName,
    placedAt: tracked?.createdAt ?? placedAt,
    itemCount: itemCount,
    totalAmount: totalAmount,
    lines: lines,
    tracked: tracked ?? this.tracked,
    syncedAt: syncedAt ?? this.syncedAt,
    hasUpdate: hasUpdate ?? this.hasUpdate,
    verified: verified,
  );

  JsonMap toJson() => {
    'slug': slug,
    'shop_name': shopName,
    'order_number': orderNumber,
    'phone': phone,
    'buyer_name': buyerName,
    'placed_at': placedAt.toIso8601String(),
    'item_count': itemCount,
    'total_amount': totalAmount,
    'lines': lines.map((e) => e.toJson()).toList(),
    'tracked': tracked?.toJson(),
    'synced_at': syncedAt?.toIso8601String(),
    'has_update': hasUpdate,
    'verified': verified,
  };

  factory LocalOrder.fromJson(JsonMap j) => LocalOrder(
    slug: '${j['slug']}',
    shopName: '${j['shop_name'] ?? j['slug']}',
    orderNumber: '${j['order_number']}',
    phone: '${j['phone']}',
    buyerName: '${j['buyer_name'] ?? ''}',
    placedAt: DateTime.tryParse('${j['placed_at']}') ?? DateTime.now(),
    itemCount: (j['item_count'] as num?)?.toInt() ?? 0,
    totalAmount: (j['total_amount'] as num?)?.toDouble(),
    lines: (j['lines'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => OrderLine.fromJson(JsonMap.from(e)))
        .toList(),
    tracked: j['tracked'] is Map
        ? TrackedOrder.fromJson(JsonMap.from(j['tracked'] as Map))
        : null,
    syncedAt: DateTime.tryParse('${j['synced_at']}'),
    hasUpdate: j['has_update'] == true,
    verified: j['verified'] != false,
  );
}

class RefreshSummary {
  const RefreshSummary({
    this.checked = 0,
    this.updated = 0,
    this.failed = 0,
    this.error,
  });
  final int checked;
  final int updated;
  final int failed;
  final String? error;
}

/// Order history across all connected shops, newest first.
class OrdersController extends Notifier<List<LocalOrder>> {
  static const _key = 'orders';

  /// The track endpoint allows 20 lookups a minute per IP, so a refresh
  /// checks at most this many orders and skips recently synced ones.
  static const maxPerRefresh = 10;
  static const freshFor = Duration(minutes: 2);

  @override
  List<LocalOrder> build() => readJson(
    ref.read(sharedPrefsProvider),
    _key,
    (d) => (d as List)
        .whereType<Map>()
        .map((e) => LocalOrder.fromJson(JsonMap.from(e)))
        .toList(),
    const <LocalOrder>[],
  );

  void _save(List<LocalOrder> orders) {
    final sorted = [...orders]
      ..sort((a, b) => b.placedAt.compareTo(a.placedAt));
    state = sorted;
    writeJson(
      ref.read(sharedPrefsProvider),
      _key,
      sorted.map((e) => e.toJson()).toList(),
    );
  }

  void _put(LocalOrder o) {
    final exists = state.any((e) => e.key == o.key);
    _save(
      exists ? [for (final e in state) e.key == o.key ? o : e] : [...state, o],
    );
  }

  LocalOrder? byKey(String key) => state.where((o) => o.key == key).firstOrNull;

  /// Records an order just placed from the cart.
  LocalOrder addPlaced({
    required String slug,
    required String shopName,
    required PlacedOrder res,
    required String phone,
    required List<CartLine> cart,
    required bool showPrice,
  }) {
    final order = LocalOrder(
      slug: slug,
      shopName: shopName,
      orderNumber: res.orderNumber,
      phone: phone,
      buyerName: res.buyerName,
      placedAt: res.createdAt ?? DateTime.now(),
      itemCount: res.itemCount,
      totalAmount: res.totalAmount,
      verified: res.verified,
      lines: [
        for (final l in cart)
          OrderLine(
            name: l.product.name,
            unit: l.product.unit,
            quantity: l.quantity,
            unitPrice: showPrice ? l.product.price : null,
            total: showPrice ? l.lineTotal : null,
            productId: l.product.id,
          ),
      ],
      tracked: TrackedOrder(
        orderNumber: res.orderNumber,
        status: res.status,
        buyerName: res.buyerName,
        itemCount: res.itemCount,
        createdAt: res.createdAt,
        totalAmount: res.totalAmount,
        timeline: [
          OrderEvent(
            res.status,
            'Order placed',
            res.createdAt ?? DateTime.now(),
          ),
        ],
      ),
      syncedAt: DateTime.now(),
    );
    _put(order);
    return order;
  }

  /// Adds an order placed elsewhere (web, phone call) by its number and the
  /// phone it was placed with. Throws [ShopApiException] when not found.
  Future<LocalOrder> addByNumber({
    required String slug,
    required String shopName,
    required String orderNumber,
    required String phone,
  }) async {
    final number = orderNumber.trim().toUpperCase();
    final t = await ref.read(shopApiProvider).track(slug, number, phone.trim());
    final existing = byKey('$slug|${t.orderNumber}');
    final order =
        (existing ??
                LocalOrder(
                  slug: slug,
                  shopName: shopName,
                  orderNumber: t.orderNumber,
                  phone: phone.trim(),
                  buyerName: t.buyerName,
                  placedAt: t.createdAt ?? DateTime.now(),
                  itemCount: t.itemCount,
                  totalAmount: t.totalAmount,
                ))
            .copyWith(tracked: t, syncedAt: DateTime.now(), hasUpdate: false);
    _put(order);
    return order;
  }

  /// Fetches the live state of one order. Returns true when its status changed.
  Future<bool> refresh(String key, {bool markSeen = false}) async {
    final o = byKey(key);
    if (o == null) return false;
    final t = await ref
        .read(shopApiProvider)
        .track(o.slug, o.orderNumber, o.phone);
    final current = byKey(key);
    if (current == null) return false; // removed while loading
    final changed =
        current.tracked != null && current.tracked!.status != t.status;
    _put(
      current.copyWith(
        tracked: t,
        syncedAt: DateTime.now(),
        hasUpdate: markSeen ? false : (current.hasUpdate || changed),
      ),
    );
    return changed;
  }

  /// Refreshes open orders (and any never synced), most recent first.
  Future<RefreshSummary> refreshOpen({bool force = false}) async {
    final now = DateTime.now();
    final due = state
        .where((o) => o.status.isOpen || o.tracked == null)
        .where(
          (o) =>
              force ||
              o.syncedAt == null ||
              now.difference(o.syncedAt!) > freshFor,
        )
        .take(maxPerRefresh)
        .toList();
    var updated = 0, failed = 0;
    String? error;
    for (final o in due) {
      try {
        if (await refresh(o.key)) updated++;
      } on ShopApiException catch (e) {
        failed++;
        error ??= e.message;
        // Rate limited or offline: stop rather than burn the remaining quota.
        if (e.status == 429 || e.isNetwork) break;
      }
    }
    return RefreshSummary(
      checked: due.length,
      updated: updated,
      failed: failed,
      error: error,
    );
  }

  void markSeen(String key) {
    final o = byKey(key);
    if (o != null && o.hasUpdate) _put(o.copyWith(hasUpdate: false));
  }

  void remove(String key) => _save(state.where((o) => o.key != key).toList());
}

final ordersProvider = NotifierProvider<OrdersController, List<LocalOrder>>(
  OrdersController.new,
);

final unseenUpdatesProvider = Provider<int>(
  (ref) => ref.watch(ordersProvider).where((o) => o.hasUpdate).length,
);
