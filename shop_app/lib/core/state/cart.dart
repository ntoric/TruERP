import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/shop_api.dart';

import '../config/app_config.dart';
import '../models/models.dart';
import '../utils/format.dart';
import 'local_json.dart';
import 'shops.dart';

class CartLine {
  const CartLine(this.product, this.quantity);
  final PublicProduct product;
  final double quantity;

  double get lineTotal => quantity * (product.price ?? 0);

  /// Problem with this line the server would reject, if any.
  String? get issue {
    if (!product.inStock) return 'Not available now — remove to continue';
    if (quantity < product.minQty) {
      return 'Minimum ${qtyUnit(product.minQty, product.unit)}';
    }
    final cap = product.cap;
    if (cap != null && quantity > cap) {
      return 'Only ${qtyUnit(cap, product.unit)} available';
    }
    return null;
  }

  JsonMap toJson() => {'product': product.toJson(), 'quantity': quantity};
  factory CartLine.fromJson(JsonMap j) => CartLine(
    PublicProduct.fromJson(JsonMap.from(j['product'] as Map)),
    (j['quantity'] as num).toDouble(),
  );
}

/// Cart for the active shop, kept on the device per shop.
class CartController extends Notifier<List<CartLine>> {
  String? _slug;
  String get _key => 'cart:$_slug';

  @override
  List<CartLine> build() {
    _slug = ref.watch(activeSlugProvider);
    if (_slug == null) return const [];
    return readJson(
      ref.read(sharedPrefsProvider),
      _key,
      (d) => (d as List)
          .whereType<Map>()
          .map((e) => CartLine.fromJson(JsonMap.from(e)))
          .toList(),
      const <CartLine>[],
    );
  }

  void _save(List<CartLine> lines) {
    state = lines;
    if (_slug == null) return;
    writeJson(
      ref.read(sharedPrefsProvider),
      _key,
      lines.isEmpty ? null : lines.map((l) => l.toJson()).toList(),
    );
  }

  double qtyOf(String productId) {
    for (final l in state) {
      if (l.product.id == productId) return l.quantity;
    }
    return 0;
  }

  /// Adds the product at its minimum quantity, or sets its quantity. A
  /// quantity of zero removes it. Refreshes the stored product snapshot.
  void setQty(PublicProduct p, double quantity) {
    if (quantity <= 0) return remove(p.id);
    final exists = state.any((l) => l.product.id == p.id);
    _save(
      exists
          ? [
              for (final l in state)
                l.product.id == p.id ? CartLine(p, quantity) : l,
            ]
          : [...state, CartLine(p, quantity)],
    );
  }

  void add(PublicProduct p) {
    if (state.any((l) => l.product.id == p.id)) return;
    setQty(p, p.minQty);
  }

  void remove(String productId) =>
      _save(state.where((l) => l.product.id != productId).toList());

  void clear() => _save(const []);

  /// Re-checks every cart product against the live catalogue (after the
  /// server says the cart is stale). Products no longer listed are marked
  /// unavailable so the cart shows what to fix. Returns how many changed.
  Future<int> revalidate() async {
    final slug = _slug;
    if (slug == null || state.isEmpty) return 0;
    final api = ref.read(shopApiProvider);
    final fresh = <String, PublicProduct>{};
    final lines = state.take(60).toList();
    for (var i = 0; i < lines.length; i += 6) {
      await Future.wait(
        lines.skip(i).take(6).map((l) async {
          try {
            fresh[l.product.id] = (await api.product(
              slug,
              l.product.id,
            )).product;
          } on ShopApiException catch (e) {
            if (e.status == 404) fresh[l.product.id] = _unavailable(l.product);
          }
        }),
      );
    }
    if (!ref.mounted || _slug != slug) return 0;
    var changed = 0;
    final next = <CartLine>[];
    for (final l in state) {
      final p = fresh[l.product.id];
      if (p == null) {
        next.add(l);
        continue;
      }
      if (p.inStock != l.product.inStock ||
          p.cap != l.product.cap ||
          p.price != l.product.price ||
          p.minQty != l.product.minQty) {
        changed++;
      }
      next.add(CartLine(p, l.quantity));
    }
    _save(next);
    return changed;
  }

  static PublicProduct _unavailable(PublicProduct p) => PublicProduct(
    id: p.id,
    name: p.name,
    category: p.category,
    unit: p.unit,
    price: p.price,
    mrp: p.mrp,
    minOrderQty: p.minOrderQty,
    description: p.description,
    imageUrl: p.imageUrl,
    hsnCode: p.hsnCode,
    inStock: false,
  );

  /// Replaces cart product snapshots with fresher catalogue data.
  void refreshProducts(Iterable<PublicProduct> fresh) {
    final byId = {for (final p in fresh) p.id: p};
    if (!state.any((l) => byId.containsKey(l.product.id))) return;
    _save([
      for (final l in state)
        CartLine(byId[l.product.id] ?? l.product, l.quantity),
    ]);
  }
}

final cartProvider = NotifierProvider<CartController, List<CartLine>>(
  CartController.new,
);

final cartTotalProvider = Provider<double>(
  (ref) => ref.watch(cartProvider).fold(0.0, (s, l) => s + l.lineTotal),
);
