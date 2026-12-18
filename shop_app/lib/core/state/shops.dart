import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/shop_api.dart';
import '../config/app_config.dart';
import '../models/models.dart';
import 'local_json.dart';

enum ShopsStatus { loading, ready, error }

/// The stores this app offers, as configured by the super admin, and which
/// one the buyer is browsing. The last config is cached so the app still
/// opens offline.
class ShopsState {
  const ShopsState({
    this.config = const AppStoreConfig(),
    this.activeSlug,
    this.status = ShopsStatus.loading,
    this.error,
  });

  final AppStoreConfig config;
  final String? activeSlug;
  final ShopsStatus status;

  /// Last load error, when there's no usable config.
  final String? error;

  List<AppStore> get shops => config.enabled ? config.stores : const [];

  /// True when there is a store to show.
  bool get hasStores => shops.isNotEmpty;

  /// Store switching is offered only when the super admin allows it and
  /// more than one store is live.
  bool get canSwitch => config.allowStoreSwitch && shops.length > 1;

  AppStore? get active {
    for (final s in shops) {
      if (s.slug == activeSlug) return s;
    }
    return shops.isEmpty ? null : shops.first;
  }

  AppStore? bySlug(String slug) {
    for (final s in shops) {
      if (s.slug == slug) return s;
    }
    return null;
  }

  ShopsState copyWith({
    AppStoreConfig? config,
    String? activeSlug,
    ShopsStatus? status,
    String? Function()? error,
  }) => ShopsState(
    config: config ?? this.config,
    activeSlug: activeSlug ?? this.activeSlug,
    status: status ?? this.status,
    error: error != null ? error() : this.error,
  );
}

class ShopsController extends Notifier<ShopsState> {
  static const _kConfig = 'app_config';
  static const _kActive = 'active_shop';

  @override
  ShopsState build() {
    final prefs = ref.read(sharedPrefsProvider);
    final cached = readJson<AppStoreConfig?>(
      prefs,
      _kConfig,
      (d) => AppStoreConfig.fromJson(JsonMap.from(d as Map)),
      null,
    );
    Future.microtask(refresh);
    if (cached == null) return const ShopsState();
    return ShopsState(
      config: cached,
      activeSlug: _resolveActive(cached, prefs.getString(_kActive)),
      status: ShopsStatus.ready,
    );
  }

  /// Keeps the buyer's store if it's still offered; otherwise the default.
  static String? _resolveActive(AppStoreConfig c, String? current) {
    final stores = c.enabled ? c.stores : const <AppStore>[];
    if (stores.isEmpty) return null;
    if (c.allowStoreSwitch && stores.any((s) => s.slug == current)) {
      return current;
    }
    if (stores.any((s) => s.slug == c.defaultSlug)) return c.defaultSlug;
    return stores.first.slug;
  }

  /// Reloads the store list from the server. On failure the cached list
  /// stays in use; with nothing cached the error is shown.
  Future<void> refresh() async {
    if (state.status != ShopsStatus.ready) {
      state = state.copyWith(status: ShopsStatus.loading, error: () => null);
    }
    try {
      final config = await ref.read(shopApiProvider).appConfig();
      if (!ref.mounted) return;
      final prefs = ref.read(sharedPrefsProvider);
      writeJson(prefs, _kConfig, config.toJson());
      final active = _resolveActive(
        config,
        state.activeSlug ?? prefs.getString(_kActive),
      );
      state = ShopsState(
        config: config,
        activeSlug: active,
        status: ShopsStatus.ready,
      );
    } on ShopApiException catch (e) {
      if (!ref.mounted) return;
      state = state.status == ShopsStatus.ready
          ? state
          : state.copyWith(status: ShopsStatus.error, error: () => e.message);
    }
  }

  void setActive(String slug) {
    if (!state.canSwitch ||
        state.bySlug(slug) == null ||
        slug == state.activeSlug) {
      return;
    }
    state = state.copyWith(activeSlug: slug);
    ref.read(sharedPrefsProvider).setString(_kActive, slug);
  }
}

final shopsProvider = NotifierProvider<ShopsController, ShopsState>(
  ShopsController.new,
);

/// Slug of the store being browsed, or null when none is available.
final activeSlugProvider = Provider<String?>(
  (ref) => ref.watch(shopsProvider).active?.slug,
);

/// Live storefront settings for the active store.
final activeShopProvider = FutureProvider<PublicShop>((ref) async {
  final slug = ref.watch(activeSlugProvider);
  if (slug == null) throw const ShopApiException('No store available');
  return ref.read(shopApiProvider).shop(slug);
});
