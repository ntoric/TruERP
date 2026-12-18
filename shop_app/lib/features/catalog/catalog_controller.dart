import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/shop_api.dart';
import '../../core/models/models.dart';
import '../../core/state/cart.dart';
import '../../core/state/shops.dart';

enum CatalogSort {
  featured('Featured first', null),
  name('Name A–Z', 'name'),
  newest('Newest', 'newest');

  const CatalogSort(this.label, this.param);
  final String label;
  final String? param;
}

class CatalogState {
  const CatalogState({
    this.search = '',
    this.category,
    this.sort = CatalogSort.featured,
    this.products = const [],
    this.total = 0,
    this.page = 0,
    this.loading = false,
    this.error,
  });

  final String search;
  final String? category;
  final CatalogSort sort;
  final List<PublicProduct> products;
  final int total;
  final int page;
  final bool loading;
  final String? error;

  bool get hasMore => products.length < total;
  bool get isFirstLoad => loading && products.isEmpty;

  CatalogState copyWith({
    String? search,
    String? Function()? category,
    CatalogSort? sort,
    List<PublicProduct>? products,
    int? total,
    int? page,
    bool? loading,
    String? Function()? error,
  }) => CatalogState(
    search: search ?? this.search,
    category: category != null ? category() : this.category,
    sort: sort ?? this.sort,
    products: products ?? this.products,
    total: total ?? this.total,
    page: page ?? this.page,
    loading: loading ?? this.loading,
    error: error != null ? error() : this.error,
  );
}

/// Paged catalogue for the active shop.
class CatalogController extends Notifier<CatalogState> {
  static const perPage = 40;
  int _seq = 0;
  String? _slug;

  @override
  CatalogState build() {
    _slug = ref.watch(activeSlugProvider);
    Future.microtask(() => _load(reset: true));
    return const CatalogState(loading: true);
  }

  Future<void> _load({required bool reset}) async {
    final slug = _slug;
    if (slug == null) return;
    final seq = ++_seq;
    final page = reset ? 1 : state.page + 1;
    state = state.copyWith(loading: true, error: () => null);
    try {
      final res = await ref
          .read(shopApiProvider)
          .products(
            slug,
            page: page,
            perPage: perPage,
            search: state.search,
            category: state.category,
            sort: state.sort.param,
          );
      if (seq != _seq || !ref.mounted) return;
      state = state.copyWith(
        products: reset ? res.products : [...state.products, ...res.products],
        total: res.total,
        page: page,
        loading: false,
      );
      // Keep cart prices, stock and limits in line with the catalogue.
      ref.read(cartProvider.notifier).refreshProducts(res.products);
    } on ShopApiException catch (e) {
      if (seq != _seq || !ref.mounted) return;
      state = state.copyWith(loading: false, error: () => e.message);
    }
  }

  Future<void> refresh() => _load(reset: true);

  void loadMore() {
    if (state.loading || !state.hasMore || state.error != null) return;
    _load(reset: false);
  }

  void setSearch(String q) {
    if (q.trim() == state.search) return;
    state = state.copyWith(search: q.trim());
    _load(reset: true);
  }

  void setCategory(String? c) {
    if (c == state.category) return;
    state = state.copyWith(category: () => c);
    _load(reset: true);
  }

  void setSort(CatalogSort s) {
    if (s == state.sort) return;
    state = state.copyWith(sort: s);
    _load(reset: true);
  }
}

final catalogProvider = NotifierProvider<CatalogController, CatalogState>(
  CatalogController.new,
);

final productDetailProvider = FutureProvider.autoDispose
    .family<ProductDetail, String>((ref, id) async {
      final slug = ref.watch(activeSlugProvider);
      if (slug == null) throw const ShopApiException('No shop connected');
      final d = await ref.read(shopApiProvider).product(slug, id);
      ref.read(cartProvider.notifier).refreshProducts([
        d.product,
        ...d.related,
      ]);
      return d;
    });
