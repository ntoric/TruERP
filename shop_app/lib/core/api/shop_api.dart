import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../models/models.dart';

/// Error with a message fit to show the buyer. [status] is the HTTP code, or
/// null for network failures.
class ShopApiException implements Exception {
  const ShopApiException(this.message, {this.status});
  final String message;
  final int? status;

  bool get isNetwork => status == null;

  /// The cart no longer matches the catalogue (stock or listing changed).
  bool get isCartStale => status == 409;

  factory ShopApiException.fromDio(DioException e) {
    final data = e.response?.data;
    final serverMsg = data is Map ? data['error']?.toString() : null;
    final status = e.response?.statusCode;
    if (serverMsg != null && serverMsg.isNotEmpty) {
      return ShopApiException(serverMsg, status: status);
    }
    if (status == 429) {
      return ShopApiException(
        'Too many requests. Please wait a minute and try again.',
        status: status,
      );
    }
    if (status != null) {
      return ShopApiException(
        'Something went wrong (error $status). Please try again.',
        status: status,
      );
    }
    return const ShopApiException(
      'Could not reach the shop. Check your internet connection.',
    );
  }

  @override
  String toString() => message;
}

/// Client for the public storefront. No auth — every call is scoped by slug.
class ShopApi {
  ShopApi(this._config, {Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              contentType: 'application/json',
              responseType: ResponseType.json,
            ),
          );

  final AppConfig _config;
  final Dio _dio;

  String _url(String slug, [String path = '']) =>
      '${_config.serverUrl}/shop/${Uri.encodeComponent(slug)}$path';

  Future<T> _run<T>(
    Future<Response<dynamic>> Function() call,
    T Function(dynamic) map,
  ) async {
    try {
      final res = await call();
      return map(res.data);
    } on DioException catch (e) {
      throw ShopApiException.fromDio(e);
    }
  }

  static JsonMap _map(dynamic d) => d is Map
      ? JsonMap.from(d)
      : throw const ShopApiException('Unexpected response from the shop.');

  /// Which stores the app offers, as configured by the super admin.
  Future<AppStoreConfig> appConfig() => _run(
    () => _dio.get('${_config.serverUrl}/shop-app/config'),
    (d) => AppStoreConfig.fromJson(_map(d)),
  );

  Future<PublicShop> shop(String slug) =>
      _run(() => _dio.get(_url(slug)), (d) => PublicShop.fromJson(_map(d)));

  Future<ProductPage> products(
    String slug, {
    int page = 1,
    int perPage = 40,
    String? search,
    String? category,
    String? sort,
    bool featured = false,
  }) => _run(
    () => _dio.get(
      _url(slug, '/products'),
      queryParameters: {
        'page': page,
        'per_page': perPage,
        if (search != null && search.isNotEmpty) 'search': search,
        if (category != null && category.isNotEmpty) 'category': category,
        if (sort != null && sort.isNotEmpty) 'sort': sort,
        if (featured) 'featured': 'true',
      },
    ),
    (d) => ProductPage.fromJson(_map(d)),
  );

  Future<ProductDetail> product(String slug, String id) => _run(
    () => _dio.get(_url(slug, '/products/${Uri.encodeComponent(id)}')),
    (d) => ProductDetail.fromJson(_map(d)),
  );

  Future<List<BuyerMatch>> searchBuyers(String slug, String q) => _run(
    () => _dio.get(_url(slug, '/buyers'), queryParameters: {'q': q}),
    (d) => d is List
        ? d
              .whereType<Map>()
              .map((m) => BuyerMatch.fromJson(JsonMap.from(m)))
              .toList()
        : const <BuyerMatch>[],
  );

  Future<PlacedOrder> placeOrder(String slug, JsonMap body) => _run(
    () => _dio.post(_url(slug, '/orders'), data: body),
    (d) => PlacedOrder.fromJson(_map(d)),
  );

  Future<TrackedOrder> track(String slug, String orderNumber, String phone) =>
      _run(
        () => _dio.get(
          _url(slug, '/orders/${Uri.encodeComponent(orderNumber)}'),
          queryParameters: {'phone': phone},
        ),
        (d) => TrackedOrder.fromJson(_map(d)),
      );
}

final shopApiProvider = Provider<ShopApi>(
  (ref) => ShopApi(ref.watch(appConfigProvider)),
);
