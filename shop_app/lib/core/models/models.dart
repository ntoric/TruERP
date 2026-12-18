// Buyer-facing shapes of the public storefront API (`/api/v1/shop/:slug`).
// Mirrors `frontend/lib/b2bShop.ts` and `backend/controllers/b2b_shop_public.go`.

typedef JsonMap = Map<String, dynamic>;

String _s(dynamic v) => v == null ? '' : v.toString();
double _d(dynamic v) => v is num ? v.toDouble() : double.tryParse(_s(v)) ?? 0;
double? _dn(dynamic v) => v == null ? null : _d(v);
bool _b(dynamic v) => v == true;
DateTime? _dt(dynamic v) => v == null ? null : DateTime.tryParse(_s(v));
List<JsonMap> _maps(dynamic v) =>
    v is List ? v.whereType<Map>().map(JsonMap.from).toList() : const [];

class PublicShop {
  const PublicShop({
    required this.slug,
    required this.name,
    this.tagline = '',
    this.announcement = '',
    this.logoUrl = '',
    this.city = '',
    this.state = '',
    this.contactPhone = '',
    this.contactEmail = '',
    this.minOrderValue = 0,
    this.showStock = false,
    this.showPrice = true,
    this.allowBackorders = false,
    this.allowNewBuyers = true,
    this.requireDeliveryAddress = true,
    this.terms = '',
    this.categories = const [],
  });

  final String slug;
  final String name;
  final String tagline;
  final String announcement;
  final String logoUrl;
  final String city;
  final String state;
  final String contactPhone;
  final String contactEmail;
  final double minOrderValue;
  final bool showStock;
  final bool showPrice;
  final bool allowBackorders;
  final bool allowNewBuyers;
  final bool requireDeliveryAddress;
  final String terms;
  final List<String> categories;

  String get location => [city, state].where((e) => e.isNotEmpty).join(', ');

  factory PublicShop.fromJson(JsonMap j) => PublicShop(
    slug: _s(j['slug']),
    name: _s(j['name']),
    tagline: _s(j['tagline']),
    announcement: _s(j['announcement']),
    logoUrl: _s(j['logo_url']),
    city: _s(j['city']),
    state: _s(j['state']),
    contactPhone: _s(j['contact_phone']),
    contactEmail: _s(j['contact_email']),
    minOrderValue: _d(j['min_order_value']),
    showStock: _b(j['show_stock']),
    showPrice: _b(j['show_price']),
    allowBackorders: _b(j['allow_backorders']),
    allowNewBuyers: _b(j['allow_new_buyers']),
    // Older servers don't send the flag; treat it as required.
    requireDeliveryAddress: j['require_delivery_address'] != false,
    terms: _s(j['terms']),
    categories: (j['categories'] as List?)?.map(_s).toList() ?? const [],
  );
}

class PublicProduct {
  const PublicProduct({
    required this.id,
    required this.name,
    this.category = '',
    this.unit = '',
    this.price,
    this.mrp,
    this.minOrderQty = 1,
    this.isFeatured = false,
    this.description = '',
    this.imageUrl = '',
    this.hsnCode = '',
    this.inStock = true,
    this.stockQty,
    this.maxQty,
  });

  final String id;
  final String name;
  final String category;
  final String unit;

  /// Omitted when the shop hides prices.
  final double? price;
  final double? mrp;
  final double minOrderQty;
  final bool isFeatured;
  final String description;
  final String imageUrl;
  final String hsnCode;
  final bool inStock;

  /// Only sent when the shop shows stock.
  final double? stockQty;

  /// Per-order cap when backorders are off and stock is public.
  final double? maxQty;

  /// Minimum orderable quantity (never below 1 unit's worth of "something").
  double get minQty => minOrderQty > 0 ? minOrderQty : 1;

  /// Largest quantity the buyer may order, if the shop reveals one.
  double? get cap => maxQty ?? stockQty;

  /// Discount against MRP, as a whole percentage, when worth showing.
  int? get discountPct {
    final p = price, m = mrp;
    if (p == null || m == null || m <= 0 || p >= m) return null;
    final pct = ((m - p) / m * 100).round();
    return pct >= 1 ? pct : null;
  }

  factory PublicProduct.fromJson(JsonMap j) => PublicProduct(
    id: _s(j['id']),
    name: _s(j['name']),
    category: _s(j['category']),
    unit: _s(j['unit']),
    price: _dn(j['price']),
    mrp: _dn(j['mrp']),
    minOrderQty: _d(j['min_order_qty']),
    isFeatured: _b(j['is_featured']),
    description: _s(j['description']),
    imageUrl: _s(j['image_url']),
    hsnCode: _s(j['hsn_code']),
    inStock: j['in_stock'] != false,
    stockQty: _dn(j['stock_qty']),
    maxQty: _dn(j['max_qty']),
  );

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'unit': unit,
    'price': price,
    'mrp': mrp,
    'min_order_qty': minOrderQty,
    'is_featured': isFeatured,
    'description': description,
    'image_url': imageUrl,
    'hsn_code': hsnCode,
    'in_stock': inStock,
    'stock_qty': stockQty,
    'max_qty': maxQty,
  };
}

class ProductPage {
  const ProductPage(this.products, this.total, this.page, this.perPage);
  final List<PublicProduct> products;
  final int total;
  final int page;
  final int perPage;

  factory ProductPage.fromJson(JsonMap j) => ProductPage(
    _maps(j['products']).map(PublicProduct.fromJson).toList(),
    _d(j['total']).toInt(),
    _d(j['page']).toInt(),
    _d(j['per_page']).toInt(),
  );
}

class ProductDetail {
  const ProductDetail({
    required this.product,
    this.images = const [],
    this.itemCode = '',
    this.related = const [],
  });
  final PublicProduct product;
  final List<String> images;
  final String itemCode;
  final List<PublicProduct> related;

  factory ProductDetail.fromJson(JsonMap j) => ProductDetail(
    product: PublicProduct.fromJson(JsonMap.from(j['product'] as Map)),
    images:
        (j['images'] as List?)?.map(_s).where((e) => e.isNotEmpty).toList() ??
        const [],
    itemCode: _s(j['item_code']),
    related: _maps(j['related']).map(PublicProduct.fromJson).toList(),
  );
}

/// A business found by the buyer lookup. Deliberately thin: the phone is
/// masked and ordering as it still needs the registered phone.
class BuyerMatch {
  const BuyerMatch({
    required this.id,
    required this.name,
    this.city = '',
    this.phoneHint = '',
    this.hasPhone = true,
  });
  final String id;
  final String name;
  final String city;
  final String phoneHint;
  final bool hasPhone;

  factory BuyerMatch.fromJson(JsonMap j) => BuyerMatch(
    id: _s(j['id']),
    name: _s(j['name']),
    city: _s(j['city']),
    phoneHint: _s(j['phone_hint']),
    hasPhone: j['has_phone'] != false,
  );
}

class PlacedOrder {
  const PlacedOrder({
    required this.orderNumber,
    required this.partyId,
    required this.buyerMatch,
    required this.verified,
    required this.status,
    required this.itemCount,
    required this.buyerName,
    this.totalAmount,
    this.createdAt,
  });
  final String orderNumber;
  final String partyId;

  /// selected | phone | gstin | name | created
  final String buyerMatch;
  final bool verified;
  final OrderStatus status;
  final int itemCount;
  final String buyerName;
  final double? totalAmount;
  final DateTime? createdAt;

  factory PlacedOrder.fromJson(JsonMap j) => PlacedOrder(
    orderNumber: _s(j['order_number']),
    partyId: _s(j['party_id']),
    buyerMatch: _s(j['buyer_match']),
    verified: _b(j['verified']),
    status: OrderStatus.parse(j['status']),
    itemCount: _d(j['item_count']).toInt(),
    buyerName: _s(j['buyer_name']),
    totalAmount: _dn(j['total_amount']),
    createdAt: _dt(j['created_at']),
  );
}

enum OrderStatus {
  pending('Pending'),
  confirmed('Confirmed'),
  processing('Processing'),
  dispatched('Dispatched'),
  delivered('Delivered'),
  cancelled('Cancelled');

  const OrderStatus(this.label);
  final String label;

  /// The happy path, in order (cancelled sits outside it).
  static const flow = [pending, confirmed, processing, dispatched, delivered];

  bool get isOpen => this != delivered && this != cancelled;

  static OrderStatus parse(dynamic v) => OrderStatus.values.firstWhere(
    (s) => s.name == _s(v).toLowerCase(),
    orElse: () => pending,
  );
}

class OrderEvent {
  const OrderEvent(this.status, this.note, this.at);
  final OrderStatus status;
  final String note;
  final DateTime? at;

  factory OrderEvent.fromJson(JsonMap j) =>
      OrderEvent(OrderStatus.parse(j['status']), _s(j['note']), _dt(j['at']));
  JsonMap toJson() => {
    'status': status.name,
    'note': note,
    'at': at?.toIso8601String(),
  };
}

class OrderLine {
  const OrderLine({
    required this.name,
    required this.unit,
    required this.quantity,
    this.unitPrice,
    this.total,
    this.productId,
  });
  final String name;
  final String unit;
  final double quantity;
  final double? unitPrice;
  final double? total;

  /// Known only for orders placed from this app (the track API omits it);
  /// lets the buyer reorder.
  final String? productId;

  factory OrderLine.fromJson(JsonMap j) => OrderLine(
    name: _s(j['name']),
    unit: _s(j['unit']),
    quantity: _d(j['quantity']),
    unitPrice: _dn(j['unit_price']),
    total: _dn(j['total']),
    productId: j['product_id'] == null ? null : _s(j['product_id']),
  );
  JsonMap toJson() => {
    'name': name,
    'unit': unit,
    'quantity': quantity,
    'unit_price': unitPrice,
    'total': total,
    'product_id': productId,
  };

  OrderLine withProductId(String? id) => OrderLine(
    name: name,
    unit: unit,
    quantity: quantity,
    unitPrice: unitPrice,
    total: total,
    productId: id,
  );
}

/// Live view of an order from `GET /orders/:number?phone=`.
class TrackedOrder {
  const TrackedOrder({
    required this.orderNumber,
    required this.status,
    this.buyerName = '',
    this.itemCount = 0,
    this.shippingAddress = '',
    this.city = '',
    this.createdAt,
    this.updatedAt,
    this.timeline = const [],
    this.items = const [],
    this.invoiced = false,
    this.totalAmount,
  });

  final String orderNumber;
  final OrderStatus status;
  final String buyerName;
  final int itemCount;
  final String shippingAddress;
  final String city;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<OrderEvent> timeline;
  final List<OrderLine> items;
  final bool invoiced;
  final double? totalAmount;

  factory TrackedOrder.fromJson(JsonMap j) => TrackedOrder(
    orderNumber: _s(j['order_number']),
    status: OrderStatus.parse(j['status']),
    buyerName: _s(j['buyer_name']),
    itemCount: _d(j['item_count']).toInt(),
    shippingAddress: _s(j['shipping_address']),
    city: _s(j['city']),
    createdAt: _dt(j['created_at']),
    updatedAt: _dt(j['updated_at']),
    timeline: _maps(j['timeline']).map(OrderEvent.fromJson).toList(),
    items: _maps(j['items']).map(OrderLine.fromJson).toList(),
    invoiced: _b(j['invoiced']),
    totalAmount: _dn(j['total_amount']),
  );

  JsonMap toJson() => {
    'order_number': orderNumber,
    'status': status.name,
    'buyer_name': buyerName,
    'item_count': itemCount,
    'shipping_address': shippingAddress,
    'city': city,
    'created_at': createdAt?.toIso8601String(),
    'updated_at': updatedAt?.toIso8601String(),
    'timeline': timeline.map((e) => e.toJson()).toList(),
    'items': items.map((e) => e.toJson()).toList(),
    'invoiced': invoiced,
    'total_amount': totalAmount,
  };
}

/// A store offered in the app (from `GET /shop-app/config`).
class AppStore {
  const AppStore({
    required this.slug,
    required this.name,
    this.logoUrl = '',
    this.location = '',
  });
  final String slug;
  final String name;
  final String logoUrl;
  final String location;

  factory AppStore.fromJson(JsonMap j) => AppStore(
    slug: _s(j['slug']),
    name: _s(j['name']),
    logoUrl: _s(j['logo_url']),
    location: _s(j['location']),
  );
  JsonMap toJson() => {
    'slug': slug,
    'name': name,
    'logo_url': logoUrl,
    'location': location,
  };
}

/// The app's store list, set by the super admin in the TruERP backoffice.
class AppStoreConfig {
  const AppStoreConfig({
    this.enabled = false,
    this.message = '',
    this.allowStoreSwitch = false,
    this.stores = const [],
    this.defaultSlug,
  });
  final bool enabled;

  /// Shown while the app is switched off.
  final String message;
  final bool allowStoreSwitch;
  final List<AppStore> stores;
  final String? defaultSlug;

  factory AppStoreConfig.fromJson(JsonMap j) => AppStoreConfig(
    enabled: _b(j['enabled']),
    message: _s(j['message']),
    allowStoreSwitch: _b(j['allow_store_switch']),
    stores: _maps(
      j['stores'],
    ).map(AppStore.fromJson).where((s) => s.slug.isNotEmpty).toList(),
    defaultSlug: j['default_slug'] == null ? null : _s(j['default_slug']),
  );
  JsonMap toJson() => {
    'enabled': enabled,
    'message': message,
    'allow_store_switch': allowStoreSwitch,
    'stores': stores.map((e) => e.toJson()).toList(),
    'default_slug': defaultSlug,
  };
}
