import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// In-memory stand-in for `/api/v1/shop/:slug`, following the rules in
/// backend/controllers/b2b_shop_public.go closely enough for app tests.
class FakeShopBackend implements HttpClientAdapter {
  FakeShopBackend();

  /// What `GET /shop-app/config` returns — the super admin's setup.
  Map<String, dynamic> appConfig = {
    'enabled': true,
    'message': '',
    'allow_store_switch': false,
    'default_slug': 'acme',
    'stores': [
      {
        'slug': 'acme',
        'name': 'Acme Wholesale',
        'logo_url': '',
        'location': 'Pune, Maharashtra',
      },
    ],
  };

  /// Other storefronts by slug (same catalogue as [shop]).
  final Map<String, Map<String, dynamic>> otherShops = {};

  /// Lets a second store, "beta", be switched to.
  void enableTwoStores() {
    otherShops['beta'] = {
      ...shop,
      'slug': 'beta',
      'name': 'Beta Traders',
      'announcement': '',
    };
    appConfig = {
      ...appConfig,
      'allow_store_switch': true,
      'stores': [
        ...(appConfig['stores'] as List),
        {
          'slug': 'beta',
          'name': 'Beta Traders',
          'logo_url': '',
          'location': 'Nashik',
        },
      ],
    };
  }

  final Map<String, dynamic> shop = {
    'slug': 'acme',
    'name': 'Acme Wholesale',
    'tagline': 'FMCG distributor',
    'announcement': 'Diwali offers live',
    'logo_url': '',
    'city': 'Pune',
    'state': 'Maharashtra',
    'contact_phone': '9800000000',
    'contact_email': 'sales@acme.test',
    'min_order_value': 500,
    'show_stock': true,
    'show_price': true,
    'allow_backorders': false,
    'allow_new_buyers': true,
    'require_delivery_address': true,
    'terms': 'Payment within 15 days.',
    'categories': ['Snacks', 'Beverages'],
  };

  final List<Map<String, dynamic>> products = [
    {
      'id': 'p1',
      'name': 'Masala Chips 50g',
      'category': 'Snacks',
      'unit': 'box',
      'price': 120.0,
      'mrp': 150.0,
      'min_order_qty': 2.0,
      'is_featured': true,
      'description': '24 packs per box',
      'image_url': '',
      'hsn_code': '2005',
      'in_stock': true,
      'stock_qty': 40.0,
      'max_qty': 40.0,
    },
    {
      'id': 'p2',
      'name': 'Cola 600ml',
      'category': 'Beverages',
      'unit': 'crate',
      'price': 300.0,
      'mrp': 360.0,
      'min_order_qty': 1.0,
      'is_featured': false,
      'description': '',
      'image_url': '',
      'hsn_code': '2202',
      'in_stock': true,
      'stock_qty': 10.0,
      'max_qty': 10.0,
    },
    {
      'id': 'p3',
      'name': 'Salted Peanuts',
      'category': 'Snacks',
      'unit': 'kg',
      'price': 90.0,
      'mrp': 90.0,
      'min_order_qty': 5.0,
      'is_featured': false,
      'description': '',
      'image_url': '',
      'hsn_code': '2008',
      'in_stock': false,
      'stock_qty': 0.0,
      'max_qty': 0.0,
    },
  ];

  /// Parties the seller already has.
  final List<Map<String, dynamic>> parties = [
    {
      'id': 'party-1',
      'name': 'Sharma Traders',
      'city': 'Nashik',
      'phone': '9876543210',
    },
  ];

  final Map<String, Map<String, dynamic>> orders = {};
  final List<RequestOptions> requests = [];
  int _seq = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(o);
    final path = Uri.parse(
      o.uri.toString(),
    ).path.replaceFirst(RegExp(r'^.*/api/v1'), '');
    final seg = path
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList(); // shop, slug, ...
    if (seg.length == 2 && seg[0] == 'shop-app' && seg[1] == 'config') {
      return _json(200, appConfig);
    }
    final known =
        seg.length >= 2 &&
        seg[0] == 'shop' &&
        (seg[1] == shop['slug'] || otherShops.containsKey(seg[1]));
    if (!known) {
      return _json(404, {'error': 'This shop is not available'});
    }
    final rest = seg.skip(2).toList();
    final q = o.uri.queryParameters;

    if (rest.isEmpty) return _json(200, otherShops[seg[1]] ?? shop);
    if (rest.length == 1 && rest[0] == 'products' && o.method == 'GET') {
      var list = products
          .where((p) => q['category'] == null || p['category'] == q['category'])
          .toList();
      final s = (q['search'] ?? '').toLowerCase();
      if (s.isNotEmpty) {
        list = list
            .where((p) => (p['name'] as String).toLowerCase().contains(s))
            .toList();
      }
      final page = int.parse(q['page'] ?? '1'),
          per = int.parse(q['per_page'] ?? '48');
      return _json(200, {
        'products': list.skip((page - 1) * per).take(per).toList(),
        'total': list.length,
        'page': page,
        'per_page': per,
      });
    }
    if (rest.length == 2 && rest[0] == 'products') {
      final p = products.where((p) => p['id'] == rest[1]).firstOrNull;
      if (p == null) {
        return _json(404, {
          'error': 'This product is not available in the shop',
        });
      }
      return _json(200, {
        'product': p,
        'images': [],
        'item_code': 'IC-${p['id']}',
        'related': products.where((e) => e['id'] != p['id']).toList(),
      });
    }
    if (rest.length == 1 && rest[0] == 'buyers') {
      final term = (q['q'] ?? '').toLowerCase();
      return _json(200, [
        for (final p in parties)
          if ((p['name'] as String).toLowerCase().contains(term) ||
              (p['phone'] as String).contains(term))
            {
              'id': p['id'],
              'name': p['name'],
              'city': p['city'],
              'phone_hint': '•••••${(p['phone'] as String).substring(5)}',
              'has_phone': true,
            },
      ]);
    }
    if (rest.length == 1 && rest[0] == 'orders' && o.method == 'POST') {
      return _place(o.data is String ? jsonDecode(o.data) : o.data as Map);
    }
    if (rest.length == 2 && rest[0] == 'orders') {
      final ord = orders[rest[1].toUpperCase()];
      if (ord == null || _key(ord['phone']) != _key(q['phone'] ?? '')) {
        return _json(404, {
          'error': 'No order found for that number and phone',
        });
      }
      return _json(200, ord['public']);
    }
    return _json(404, {'error': 'not found'});
  }

  ResponseBody _place(Map body) {
    final items = (body['items'] as List).cast<Map>();
    if (items.isEmpty) return _json(400, {'error': 'Your cart is empty'});
    var total = 0.0;
    final lines = <Map<String, dynamic>>[];
    for (final it in items) {
      final p = products.where((p) => p['id'] == it['product_id']).firstOrNull;
      if (p == null) {
        return _json(409, {
          'error':
              'Some products in your cart are no longer available. Please refresh and review your cart.',
        });
      }
      final qty = (it['quantity'] as num).toDouble();
      if (qty < (p['min_order_qty'] as num)) {
        return _json(400, {
          'error':
              'Minimum order quantity for ${p['name']} is ${p['min_order_qty']}',
        });
      }
      if (qty > (p['stock_qty'] as num)) {
        return _json(409, {
          'error':
              'Only ${p['stock_qty']} ${p['unit']} of ${p['name']} available',
        });
      }
      final lt = qty * (p['price'] as num);
      total += lt;
      lines.add({
        'name': p['name'],
        'unit': p['unit'],
        'quantity': qty,
        'unit_price': p['price'],
        'total': lt,
      });
    }
    if (total < (shop['min_order_value'] as num)) {
      return _json(400, {
        'error': 'Minimum order value is ${shop['min_order_value']}',
      });
    }

    String partyId, name, phone, match;
    bool verified;
    if (body['party_id'] != null) {
      final party = parties
          .where((p) => p['id'] == body['party_id'])
          .firstOrNull;
      if (party == null) return _json(400, {'error': 'Business not found.'});
      if (_key(party['phone']) != _key('${body['phone']}')) {
        return _json(403, {
          'error':
              'The phone number does not match our records for ${party['name']}',
        });
      }
      (partyId, name, phone, match, verified) = (
        party['id'],
        party['name'],
        party['phone'],
        'selected',
        true,
      );
    } else {
      final b = body['business'] as Map;
      if ('${b['address']}'.trim().isEmpty &&
          (body['shipping_address'] ?? '').toString().isEmpty) {
        return _json(400, {'error': 'Delivery address is required'});
      }
      partyId = 'party-${parties.length + 1}';
      parties.add({
        'id': partyId,
        'name': b['name'],
        'city': b['city'],
        'phone': b['phone'],
      });
      (name, phone, match, verified) = (
        '${b['name']}',
        '${b['phone']}',
        'created',
        false,
      );
    }
    final number = 'B2B-${(++_seq).toString().padLeft(4, '0')}';
    final at = DateTime.utc(2026, 11, 29, 10, 30).toIso8601String();
    orders[number] = {
      'phone': phone,
      'public': {
        'order_number': number,
        'status': 'pending',
        'buyer_name': name,
        'item_count': lines.length,
        'shipping_address': body['shipping_address'] ?? '',
        'city': body['city'] ?? '',
        'created_at': at,
        'updated_at': at,
        'timeline': [
          {'status': 'pending', 'note': 'Order placed', 'at': at},
        ],
        'items': lines,
        'invoiced': false,
        'total_amount': total,
      },
    };
    return _json(201, {
      'order_number': number,
      'party_id': partyId,
      'buyer_match': match,
      'verified': verified,
      'status': 'pending',
      'item_count': lines.length,
      'buyer_name': name,
      'created_at': at,
      'total_amount': total,
    });
  }

  /// Seller moves an order along (what the TruERP web app does).
  void setStatus(String number, String status, {String note = ''}) {
    final pub = orders[number]!['public'] as Map<String, dynamic>;
    pub['status'] = status;
    (pub['timeline'] as List).add({
      'status': status,
      'note': note,
      'at': DateTime.utc(2026, 11, 30, 9).toIso8601String(),
    });
  }

  static String _key(String phone) {
    final d = phone.replaceAll(RegExp(r'\D'), '');
    return d.length >= 10 ? d.substring(d.length - 10) : '';
  }

  ResponseBody _json(int status, Object body) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}
