import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/shop_api.dart';
import '../../core/models/models.dart';
import '../../core/state/buyers.dart';
import '../../core/state/cart.dart';
import '../../core/state/orders.dart';
import '../../core/state/shops.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../shared/fluid.dart';
import '../../shared/widgets.dart';
import '../business/business_ui.dart';
import '../catalog/catalog_controller.dart';

/// Builds the `POST /orders` body. Kept pure for testing.
JsonMap buildOrderBody({
  required SavedBuyer buyer,
  required List<CartLine> lines,
  String contactPerson = '',
  String notes = '',
  bool useFileAddress = true,
  String address = '',
  String city = '',
  String state = '',
  String pincode = '',
}) => {
  if (buyer.isDraft)
    'business': buyer.profile!.toJson()
  else ...{
    'party_id': buyer.partyId,
    'phone': buyer.phone.trim(),
  },
  'contact_person': contactPerson.trim(),
  'shipping_address': useFileAddress ? '' : address.trim(),
  'city': useFileAddress ? '' : city.trim(),
  'state': useFileAddress ? '' : state,
  'pincode': useFileAddress ? '' : pincode.trim(),
  'notes': notes.trim(),
  'items': [
    for (final l in lines) {'product_id': l.product.id, 'quantity': l.quantity},
  ],
};

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _contact = TextEditingController();
  final _notes = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _pincode = TextEditingController();
  String _state = '';
  bool _useFileAddress = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_contact, _notes, _address, _city, _pincode]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _validate(PublicShop shop, SavedBuyer? buyer) {
    if (buyer == null) return 'Choose the business you\'re ordering for.';
    if (buyer.isDraft && !shop.allowNewBuyers) {
      return '${shop.name} only accepts orders from businesses it already knows. Find your account instead.';
    }
    if (!buyer.isDraft && phoneKey(buyer.phone).isEmpty) {
      return 'Add the phone number registered with ${shop.name} for ${buyer.name}.';
    }
    if (shop.requireDeliveryAddress &&
        !_useFileAddress &&
        _address.text.trim().isEmpty) {
      return 'Enter the delivery address.';
    }
    return null;
  }

  Future<void> _place(
    PublicShop shop,
    SavedBuyer? buyer,
    List<CartLine> lines,
  ) async {
    final problem = _validate(shop, buyer);
    if (problem != null) return setState(() => _error = problem);
    setState(() {
      _error = null;
      _submitting = true;
    });
    final b = buyer!;
    try {
      final res = await ref
          .read(shopApiProvider)
          .placeOrder(
            shop.slug,
            buildOrderBody(
              buyer: b,
              lines: lines,
              contactPerson: _contact.text,
              notes: _notes.text,
              useFileAddress: _useFileAddress,
              address: _address.text,
              city: _city.text,
              state: _state,
              pincode: _pincode.text,
            ),
          );
      final phone = b.phone.trim();
      // Remember the buyer only when the phone matched the seller's
      // records; otherwise the next checkout would fail verification.
      ref
          .read(buyersProvider.notifier)
          .afterOrder(
            usedKey: b.key,
            res: res,
            name: b.name,
            city: b.city,
            phone: phone,
          );
      final order = ref
          .read(ordersProvider.notifier)
          .addPlaced(
            slug: shop.slug,
            shopName: shop.name,
            res: res,
            phone: phone,
            cart: lines,
            showPrice: shop.showPrice,
          );
      ref.read(cartProvider.notifier).clear();
      if (mounted) {
        context.pushReplacement('/placed/${Uri.encodeComponent(order.key)}');
      }
    } on ShopApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isCartStale) {
        // Stock or listing changed: re-check the cart and send the buyer
        // back to it, where the affected lines are highlighted.
        await ref.read(cartProvider.notifier).revalidate();
        ref.read(catalogProvider.notifier).refresh();
        if (mounted) {
          showSnack(context, e.message, error: true);
          context.pop();
        }
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final shop = ref.watch(activeShopProvider).value;
    final lines = ref.watch(cartProvider);
    final total = ref.watch(cartTotalProvider);
    final book = ref.watch(buyersProvider);
    final buyer = book.active;
    if (shop == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (lines.isEmpty && !_submitting) {
      return Scaffold(
        appBar: AppBar(title: const Text('Checkout')),
        body: EmptyState(
          icon: Icons.shopping_cart_outlined,
          title: 'Your cart is empty',
          action: FilledButton(
            onPressed: () => context.go('/shop'),
            child: const Text('Browse products'),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          0,
          Spacing.lg,
          Spacing.xxl,
        ),
        children: [
          const SectionLabel('Ordering for'),
          Reveal(
            child: _BuyerCard(shop: shop, book: book),
          ),
          const SectionLabel('Delivery'),
          Card(
            child: Reveal(
              child: Column(
                children: [
                  SwitchListTile(
                    value: _useFileAddress,
                    onChanged: (v) => setState(() => _useFileAddress = v),
                    title: const Text('Deliver to the address on file'),
                    subtitle: Text(
                      _fileAddress(buyer).isEmpty
                          ? 'The address ${shop.name} has for this business'
                          : _fileAddress(buyer),
                    ),
                  ),
                  if (!_useFileAddress)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Spacing.lg,
                        0,
                        Spacing.lg,
                        Spacing.lg,
                      ),
                      child: Column(
                        children: [
                          TextField(
                            controller: _address,
                            minLines: 2,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: InputDecoration(
                              labelText: shop.requireDeliveryAddress
                                  ? 'Delivery address *'
                                  : 'Delivery address',
                            ),
                          ),
                          const SizedBox(height: Spacing.md),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _city,
                                  textCapitalization: TextCapitalization.words,
                                  decoration: const InputDecoration(
                                    labelText: 'City',
                                  ),
                                ),
                              ),
                              const SizedBox(width: Spacing.md),
                              SizedBox(
                                width: 120,
                                child: TextField(
                                  controller: _pincode,
                                  keyboardType: TextInputType.number,
                                  maxLength: 6,
                                  decoration: const InputDecoration(
                                    labelText: 'Pincode',
                                    counterText: '',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: Spacing.md),
                          StatePicker(
                            value: _state,
                            onChanged: (v) => setState(() => _state = v),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Spacing.lg),
          TextField(
            controller: _contact,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Contact person (optional)',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
          ),
          const SizedBox(height: Spacing.md),
          TextField(
            controller: _notes,
            minLines: 2,
            maxLines: 5,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Notes for the seller (optional)',
              hintText: 'Delivery timing, packing, brand preferences…',
              alignLabelWithHint: true,
            ),
          ),
          const SectionLabel('Order summary'),
          Card(
            child: Column(
              children: [
                for (final l in lines)
                  ListTile(
                    dense: true,
                    title: Text(
                      l.product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      shop.showPrice && l.product.price != null
                          ? '${qtyUnit(l.quantity, l.product.unit)} × ${money(l.product.price!)}'
                          : qtyUnit(l.quantity, l.product.unit),
                    ),
                    trailing: shop.showPrice
                        ? Text(
                            money(l.lineTotal),
                            style: t.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        : null,
                  ),
                if (shop.showPrice) ...[
                  const Divider(),
                  ListTile(
                    title: Text('Total', style: t.textTheme.titleMedium),
                    subtitle: const Text(
                      'Taxes and delivery as per seller invoice',
                    ),
                    trailing: Text(
                      money(total),
                      style: t.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (shop.terms.trim().isNotEmpty) ...[
            const SizedBox(height: Spacing.md),
            InkWell(
              onTap: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (ctx) => SafeArea(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(
                        Spacing.xl,
                        0,
                        Spacing.xl,
                        Spacing.xl,
                      ),
                      children: [
                        Text(
                          'Terms of ${shop.name}',
                          style: Theme.of(ctx).textTheme.titleMedium,
                        ),
                        const SizedBox(height: Spacing.md),
                        Text(
                          shop.terms.trim(),
                          style: const TextStyle(height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
                child: Text.rich(
                  TextSpan(
                    text: 'By placing this order you agree to the seller\'s ',
                    children: [
                      TextSpan(
                        text: 'terms',
                        style: TextStyle(
                          color: t.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ],
                  ),
                  style: t.textTheme.bodySmall,
                ),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: Spacing.md),
            _ErrorBanner(_error!),
          ],
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: FilledButton(
          onPressed: _submitting ? null : () => _place(shop, buyer, lines),
          child: _submitting
              ? const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: Colors.white,
                  ),
                )
              : Text(
                  shop.showPrice
                      ? 'Place order · ${money(total)}'
                      : 'Place order',
                ),
        ),
      ),
    );
  }

  String _fileAddress(SavedBuyer? b) {
    final p = b?.profile;
    if (p == null) return '';
    return [
      p.address,
      p.city,
      p.state,
      p.pincode,
    ].where((e) => e.trim().isNotEmpty).join(', ');
  }
}

class _BuyerCard extends ConsumerWidget {
  const _BuyerCard({required this.shop, required this.book});
  final PublicShop shop;
  final BuyerBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final b = book.active;
    if (b == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Who is this order for?', style: t.textTheme.titleSmall),
              const SizedBox(height: Spacing.xs),
              Text(
                'Pick your account with ${shop.name}, or add your business. It\'s saved on this phone for next time.',
                style: t.textTheme.bodySmall,
              ),
              const SizedBox(height: Spacing.md),
              if (book.buyers.isNotEmpty) ...[
                for (final s in book.buyers)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: BusinessAvatar(s.name, muted: s.isDraft),
                    title: Text(s.name),
                    subtitle: Text(
                      s.city.isEmpty
                          ? (s.isDraft ? 'New business' : 'Saved')
                          : s.city,
                    ),
                    onTap: () =>
                        ref.read(buyersProvider.notifier).setActive(s.key),
                  ),
                const Divider(height: Spacing.lg),
              ],
              FilledButton.icon(
                onPressed: () => showFindBusinessSheet(context),
                icon: const Icon(Icons.search_rounded),
                label: const Text('I\'ve ordered before'),
              ),
              if (shop.allowNewBuyers) ...[
                const SizedBox(height: Spacing.md),
                OutlinedButton.icon(
                  onPressed: () => context.push('/businesses/new'),
                  icon: const Icon(Icons.add_business_outlined),
                  label: const Text('I\'m a new buyer'),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          Spacing.sm,
          Spacing.sm,
          Spacing.sm,
        ),
        leading: BusinessAvatar(b.name, muted: b.isDraft),
        title: Text(
          b.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  b.isDraft
                      ? Icons.fiber_new_outlined
                      : Icons.verified_user_outlined,
                  size: 14,
                  color: b.isDraft
                      ? t.colorScheme.onSurfaceVariant
                      : StatusColors.on(context, StatusColors.success),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    b.isDraft ? 'New buyer' : 'Account with seller',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (b.phone.isNotEmpty) Text(b.phone),
          ],
        ),
        trailing: TextButton(
          onPressed: () => ref.read(buyersProvider.notifier).setActive(null),
          child: const Text('Change'),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(Spacing.md),
    decoration: BoxDecoration(
      color: StatusColors.danger.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(Radii.control),
      border: Border.all(color: StatusColors.danger.withValues(alpha: 0.4)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.error_outline_rounded,
          color: StatusColors.on(context, StatusColors.danger),
          size: 20,
        ),
        const SizedBox(width: Spacing.sm),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              color: StatusColors.on(context, StatusColors.danger),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}
