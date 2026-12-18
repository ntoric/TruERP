import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/shop_api.dart';
import '../../core/models/models.dart';
import '../../core/state/cart.dart';
import '../../core/state/orders.dart';
import '../../core/state/shops.dart';
import '../../core/utils/format.dart';
import '../../shared/fluid.dart';
import '../../shared/widgets.dart';

/// Puts an earlier order's products back in the cart at today's prices,
/// clamped to each product's current minimum and available stock.
Future<void> reorder(
  BuildContext context,
  WidgetRef ref,
  LocalOrder order,
) async {
  final lines = order.lines.where((l) => l.productId != null).toList();
  if (lines.isEmpty) return;
  final shops = ref.read(shopsProvider);
  if (shops.active?.slug != order.slug) {
    if (!shops.canSwitch || shops.bySlug(order.slug) == null) {
      showSnack(
        context,
        '${order.shopName} isn\'t available in the app right now.',
        error: true,
      );
      return;
    }
    ref.read(shopsProvider.notifier).setActive(order.slug);
  }
  ref.read(cartProvider); // rebuild the cart for that shop before adding to it
  final api = ref.read(shopApiProvider);
  final cart = ref.read(cartProvider.notifier);
  var added = 0, missing = 0, adjusted = 0;
  showSnack(context, 'Adding ${lines.length} products to cart…');
  for (final l in lines) {
    try {
      final p = (await api.product(order.slug, l.productId!)).product;
      if (!p.inStock) {
        missing++;
        continue;
      }
      var q = l.quantity < p.minQty ? p.minQty : l.quantity;
      final cap = p.cap;
      if (cap != null && q > cap) q = cap;
      if (q != l.quantity) adjusted++;
      if (q <= 0) {
        missing++;
        continue;
      }
      cart.setQty(p, q);
      added++;
    } on ShopApiException catch (e) {
      if (e.status == 404) {
        missing++;
      } else {
        if (context.mounted) showSnack(context, e.message, error: true);
        return;
      }
    }
  }
  if (!context.mounted) return;
  final notes = [
    if (missing > 0) '$missing no longer available',
    if (adjusted > 0) '$adjusted quantity adjusted',
  ];
  showSnack(
    context,
    'Added $added to cart${notes.isEmpty ? '' : ' (${notes.join(', ')})'}',
  );
  if (added > 0) context.go('/cart');
}

/// Seller contact options for the order's shop.
Future<void> contactSeller(
  BuildContext context,
  WidgetRef ref,
  String slug, {
  String? orderNumber,
}) async {
  PublicShop shop;
  try {
    final active = ref.read(activeShopProvider).value;
    shop = active?.slug == slug
        ? active!
        : await ref.read(shopApiProvider).shop(slug);
  } on ShopApiException catch (e) {
    if (context.mounted) showSnack(context, e.message, error: true);
    return;
  }
  if (!context.mounted) return;
  final phone = shop.contactPhone.replaceAll(RegExp(r'[^0-9+]'), '');
  final waDigits = phone.replaceAll('+', '');
  final wa = waDigits.length == 10 ? '91$waDigits' : waDigits;
  final msg = orderNumber == null
      ? 'Hello ${shop.name},'
      : 'Hello ${shop.name}, regarding my order $orderNumber:';
  await showModalBottomSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(
              'Contact ${shop.name}',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
          ),
          if (phone.isNotEmpty) ...[
            ListTile(
              leading: const IconTile(Icons.call_outlined),
              title: const Text('Call'),
              subtitle: Text(shop.contactPhone),
              onTap: () => launchUrl(Uri(scheme: 'tel', path: phone)),
            ),
            ListTile(
              leading: const IconTile(Icons.chat_outlined),
              title: const Text('WhatsApp'),
              subtitle: Text(shop.contactPhone),
              onTap: () => launchUrl(
                Uri.parse('https://wa.me/$wa?text=${Uri.encodeComponent(msg)}'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ],
          if (shop.contactEmail.isNotEmpty)
            ListTile(
              leading: const IconTile(Icons.mail_outline_rounded),
              title: const Text('Email'),
              subtitle: Text(shop.contactEmail),
              onTap: () => launchUrl(
                Uri(
                  scheme: 'mailto',
                  path: shop.contactEmail,
                  query: orderNumber == null
                      ? null
                      : 'subject=${Uri.encodeComponent('Order $orderNumber')}',
                ),
              ),
            ),
          if (phone.isEmpty && shop.contactEmail.isEmpty)
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text(
                'The seller hasn\'t shared contact details in their shop.',
              ),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

Future<void> shareOrder(LocalOrder o) {
  final lines = o.displayLines
      .map((l) => '• ${l.name} — ${qtyUnit(l.quantity, l.unit)}')
      .join('\n');
  final text = [
    'Order ${o.orderNumber} · ${o.shopName}',
    'Status: ${o.status.label}',
    'Placed: ${dateTime(o.placedAt)}',
    if (o.total != null) 'Total: ${money(o.total!)}',
    '',
    lines,
  ].join('\n');
  return SharePlus.instance.share(
    ShareParams(text: text, subject: 'Order ${o.orderNumber}'),
  );
}

/// Sheet to add an order placed on the web or by phone, using its number and
/// the phone it was placed with. Returns the saved order's key.
Future<String?> showTrackOrderSheet(
  BuildContext context, {
  String? number,
  String? phone,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _TrackOrderSheet(number: number, phone: phone),
);

class _TrackOrderSheet extends ConsumerStatefulWidget {
  const _TrackOrderSheet({this.number, this.phone});
  final String? number;
  final String? phone;

  @override
  ConsumerState<_TrackOrderSheet> createState() => _TrackOrderSheetState();
}

class _TrackOrderSheetState extends ConsumerState<_TrackOrderSheet> {
  late final _number = TextEditingController(text: widget.number);
  late final _phone = TextEditingController(text: widget.phone);
  late String? _slug = ref.read(activeSlugProvider);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _number.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final shop = ref.read(shopsProvider).bySlug(_slug ?? '');
    if (shop == null) return;
    if (_number.text.trim().isEmpty || phoneKey(_phone.text).isEmpty) {
      return setState(
        () => _error =
            'Enter the order number and the 10-digit phone it was placed with.',
      );
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final o = await ref
          .read(ordersProvider.notifier)
          .addByNumber(
            slug: shop.slug,
            shopName: shop.name,
            orderNumber: _number.text,
            phone: _phone.text,
          );
      if (mounted) Navigator.pop(context, o.key);
    } on ShopApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final state = ref.watch(shopsProvider);
    final shops = state.shops;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Track an order', style: t.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Placed on the website or over the phone? Add it here to follow its status.',
              style: t.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            if (state.canSwitch) ...[
              DropdownButtonFormField<String>(
                initialValue: _slug,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Store'),
                items: [
                  for (final s in shops)
                    DropdownMenuItem(value: s.slug, child: Text(s.name)),
                ],
                onChanged: (v) => setState(() => _slug = v),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _number,
              autofocus: widget.number == null,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Order number',
                hintText: 'B2B-0001',
                prefixIcon: Icon(Icons.tag_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Phone used for the order',
                prefixIcon: const Icon(Icons.phone_outlined),
                errorText: _error,
                errorMaxLines: 3,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Find order'),
            ),
          ],
        ),
      ),
    );
  }
}
