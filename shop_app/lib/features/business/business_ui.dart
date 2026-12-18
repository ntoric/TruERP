import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/shop_api.dart';
import '../../core/data/indian_states.dart';
import '../../core/models/models.dart';
import '../../core/state/buyers.dart';
import '../../core/state/shops.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../shared/widgets.dart';

/// Lets a returning buyer find the account the seller already has for them,
/// then confirm it with the registered phone. Returns the saved key.
Future<String?> showFindBusinessSheet(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _FindBusinessSheet(),
    );

class _FindBusinessSheet extends ConsumerStatefulWidget {
  const _FindBusinessSheet();

  @override
  ConsumerState<_FindBusinessSheet> createState() => _FindBusinessSheetState();
}

class _FindBusinessSheetState extends ConsumerState<_FindBusinessSheet> {
  final _q = TextEditingController();
  final _phone = TextEditingController();
  Timer? _debounce;
  int _seq = 0;
  bool _searching = false;
  String? _error;
  List<BuyerMatch>? _matches;
  BuyerMatch? _selected;

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _onQuery(String v) {
    _debounce?.cancel();
    final q = v.trim();
    if (q.length < 3) {
      setState(() {
        _matches = null;
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      final seq = ++_seq;
      try {
        final res = await ref
            .read(shopApiProvider)
            .searchBuyers(ref.read(activeSlugProvider)!, q);
        if (mounted && seq == _seq) setState(() => _matches = res);
      } on ShopApiException catch (e) {
        if (mounted && seq == _seq) setState(() => _error = e.message);
      } finally {
        if (mounted && seq == _seq) setState(() => _searching = false);
      }
    });
  }

  void _confirm() {
    final m = _selected!;
    if (m.hasPhone && phoneKey(_phone.text).isEmpty) {
      setState(
        () => _error =
            'Enter the 10-digit phone number registered with the seller.',
      );
      return;
    }
    final key = ref
        .read(buyersProvider.notifier)
        .saveExisting(
          partyId: m.id,
          name: m.name,
          city: m.city,
          phone: _phone.text.trim(),
        );
    Navigator.pop(context, key);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final shopName = ref.watch(activeShopProvider).value?.name ?? 'the seller';
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Spacing.lg,
        0,
        Spacing.lg,
        Spacing.lg + bottom,
      ),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.75,
          ),
          child: _selected == null
              ? _search(t, shopName)
              : _verify(t, shopName),
        ),
      ),
    );
  }

  Widget _search(ThemeData t, String shopName) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Find your business', style: t.textTheme.titleMedium),
      const SizedBox(height: 4),
      Text(
        'Search the name, phone or GSTIN $shopName has on file for you.',
        style: t.textTheme.bodySmall,
      ),
      const SizedBox(height: Spacing.lg),
      TextField(
        controller: _q,
        autofocus: true,
        onChanged: _onQuery,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'e.g. Sharma Traders or 98765…',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _searching
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : null,
          errorText: _error,
        ),
      ),
      const SizedBox(height: Spacing.sm),
      Flexible(
        child: _matches == null
            ? Padding(
                padding: const EdgeInsets.all(Spacing.lg),
                child: Text(
                  'Type at least 3 characters.',
                  style: t.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              )
            : _matches!.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(Spacing.lg),
                child: Text(
                  'No match. Check the spelling, try your phone number, or add your business as new.',
                  style: t.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final m in _matches!)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: Spacing.sm,
                      ),
                      leading: BusinessAvatar(m.name),
                      title: Text(m.name),
                      subtitle: Text(
                        [
                          m.city,
                          m.phoneHint,
                        ].where((e) => e.isNotEmpty).join(' · '),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => setState(() {
                        _selected = m;
                        _error = null;
                      }),
                    ),
                ],
              ),
      ),
    ],
  );

  Widget _verify(ThemeData t, String shopName) {
    final m = _selected!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => setState(() => _selected = null),
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: 'Back',
            ),
            Expanded(
              child: Text('Confirm it\'s you', style: t.textTheme.titleMedium),
            ),
          ],
        ),
        const SizedBox(height: Spacing.sm),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: BusinessAvatar(m.name),
          title: Text(
            m.name,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: m.city.isEmpty ? null : Text(m.city),
        ),
        const SizedBox(height: Spacing.sm),
        if (m.hasPhone) ...[
          TextField(
            controller: _phone,
            autofocus: true,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
              LengthLimitingTextInputFormatter(16),
            ],
            decoration: InputDecoration(
              labelText: 'Registered phone number',
              hintText: m.phoneHint.isEmpty
                  ? null
                  : 'Number ending ${m.phoneHint.replaceAll(RegExp(r'[^0-9]'), '')}',
              prefixIcon: const Icon(Icons.phone_outlined),
              errorText: _error,
            ),
            onSubmitted: (_) => _confirm(),
          ),
          const SizedBox(height: Spacing.sm),
          Text(
            'Use the number $shopName has for ${m.name}${m.phoneHint.isEmpty ? '' : ' (${m.phoneHint})'}. It\'s checked when you place an order.',
            style: t.textTheme.bodySmall,
          ),
        ] else ...[
          Text(
            '$shopName has no phone number on file for this business. Your order will be confirmed by the seller.',
            style: t.textTheme.bodySmall,
          ),
          const SizedBox(height: Spacing.md),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Your phone (for tracking orders)',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
        ],
        const SizedBox(height: Spacing.xl),
        FilledButton(
          onPressed: _confirm,
          child: const Text('Order as this business'),
        ),
      ],
    );
  }
}

/// Full-screen form to add (or edit) a new business. Pops with its saved key.
class BusinessFormScreen extends ConsumerStatefulWidget {
  const BusinessFormScreen({super.key, this.editKey});
  final String? editKey;

  @override
  ConsumerState<BusinessFormScreen> createState() => _BusinessFormScreenState();
}

class _BusinessFormScreenState extends ConsumerState<BusinessFormScreen> {
  final _form = GlobalKey<FormState>();
  late BuyerProfile _initial;
  late String _type;
  late final TextEditingController _name,
      _phone,
      _email,
      _gstin,
      _address,
      _city,
      _pincode;
  String _state = '';

  @override
  void initState() {
    super.initState();
    final book = ref.read(buyersProvider);
    _initial =
        book.buyers
            .where((b) => b.key == widget.editKey)
            .firstOrNull
            ?.profile ??
        const BuyerProfile();
    _type = _initial.buyerType;
    _name = TextEditingController(text: _initial.name);
    _phone = TextEditingController(text: _initial.phone);
    _email = TextEditingController(text: _initial.email);
    _gstin = TextEditingController(text: _initial.gstin);
    _address = TextEditingController(text: _initial.address);
    _city = TextEditingController(text: _initial.city);
    _pincode = TextEditingController(text: _initial.pincode);
    _state = _initial.state;
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _email,
      _gstin,
      _address,
      _city,
      _pincode,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onGstin(String v) {
    // GSTIN starts with the state code, so pick the state for the buyer.
    final g = v.trim().toUpperCase();
    if (g.length >= 2 && _state.isEmpty) {
      final match = indianStates
          .where((s) => s.code == g.substring(0, 2))
          .firstOrNull;
      if (match != null) setState(() => _state = match.name);
    }
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final profile = BuyerProfile(
      buyerType: _type,
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      email: _email.text.trim(),
      gstin: _type == 'individual' ? '' : _gstin.text.trim().toUpperCase(),
      address: _address.text.trim(),
      city: _city.text.trim(),
      state: _state,
      pincode: _pincode.text.trim(),
    );
    final key = ref
        .read(buyersProvider.notifier)
        .saveDraft(profile, draftKey: widget.editKey);
    context.pop(key);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final shop = ref.watch(activeShopProvider).value;
    final individual = _type == 'individual';
    final addressRequired = shop?.requireDeliveryAddress ?? true;
    const gap = SizedBox(height: Spacing.md);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.editKey == null ? 'Add your business' : 'Edit business',
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          // Keep every field built: the form skips fields that aren't.
          cacheExtent: 3000,
          padding: const EdgeInsets.all(Spacing.lg),
          children: [
            Text(
              '${shop?.name ?? 'The seller'} will add these details to their records when your first order arrives.',
              style: t.textTheme.bodySmall,
            ),
            const SizedBox(height: Spacing.lg),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'business',
                  label: Text('Business'),
                  icon: Icon(Icons.storefront_outlined),
                ),
                ButtonSegment(
                  value: 'individual',
                  label: Text('Individual'),
                  icon: Icon(Icons.person_outline_rounded),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: Spacing.lg),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: individual ? 'Your name *' : 'Business name *',
              ),
              validator: (v) => (v ?? '').trim().length < 2
                  ? (individual
                        ? 'Your name is required'
                        : 'Business name is required')
                  : null,
            ),
            gap,
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
                LengthLimitingTextInputFormatter(16),
              ],
              decoration: const InputDecoration(
                labelText: 'Phone number *',
                helperText: 'Used to confirm and track your orders',
              ),
              validator: (v) => phoneKey(v ?? '').isEmpty
                  ? 'Enter a valid 10-digit phone number'
                  : null,
            ),
            gap,
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ||
                      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim())
                  ? null
                  : 'Enter a valid email',
            ),
            if (!individual) ...[
              gap,
              TextFormField(
                controller: _gstin,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(15),
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9A-Za-z]')),
                ],
                onChanged: _onGstin,
                decoration: const InputDecoration(
                  labelText: 'GSTIN',
                  hintText: '29ABCDE1234F1Z5',
                  helperText: 'Needed for a GST invoice',
                ),
                validator: (v) {
                  final g = (v ?? '').trim().toUpperCase();
                  return g.isEmpty || gstinPattern.hasMatch(g)
                      ? null
                      : 'GSTIN must be 15 characters (e.g. 29ABCDE1234F1Z5)';
                },
              ),
            ],
            const SectionLabel('Address'),
            TextFormField(
              controller: _address,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: addressRequired ? 'Address *' : 'Address',
              ),
              validator: (v) => addressRequired && (v ?? '').trim().isEmpty
                  ? (individual
                        ? 'Address is required'
                        : 'Business address is required')
                  : null,
            ),
            gap,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _city,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'City'),
                  ),
                ),
                const SizedBox(width: Spacing.md),
                SizedBox(
                  width: 130,
                  child: TextFormField(
                    controller: _pincode,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: const InputDecoration(labelText: 'Pincode'),
                    validator: (v) =>
                        (v ?? '').isEmpty || v!.length == 6 ? null : '6 digits',
                  ),
                ),
              ],
            ),
            gap,
            StatePicker(
              value: _state,
              onChanged: (v) => setState(() => _state = v),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomBar(
        child: FilledButton(
          onPressed: _save,
          child: const Text('Save business'),
        ),
      ),
    );
  }
}

class StatePicker extends StatelessWidget {
  const StatePicker({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: indianStates.any((s) => s.name == value) ? value : null,
    isExpanded: true,
    decoration: const InputDecoration(labelText: 'State'),
    menuMaxHeight: 400,
    items: [
      for (final s in indianStates)
        DropdownMenuItem(value: s.name, child: Text(s.name)),
    ],
    onChanged: (v) => onChanged(v ?? ''),
  );
}

/// Businesses saved for the active shop.
class BusinessesScreen extends ConsumerWidget {
  const BusinessesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(buyersProvider);
    final shop = ref.watch(activeShopProvider).value;
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('My businesses')),
      body: ListView(
        padding: const EdgeInsets.all(Spacing.lg),
        children: [
          Text(
            'Businesses you order for from ${shop?.name ?? 'this shop'}. Pick one at checkout.',
            style: t.textTheme.bodySmall,
          ),
          const SizedBox(height: Spacing.md),
          if (book.buyers.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: Spacing.xxl),
              child: EmptyState(
                icon: Icons.business_outlined,
                title: 'No businesses saved',
                message:
                    'Find your account with the seller, or add a new business.',
              ),
            ),
          for (final b in book.buyers)
            Padding(
              padding: const EdgeInsets.only(bottom: Spacing.sm),
              child: Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(
                    Spacing.lg,
                    Spacing.xs,
                    Spacing.xs,
                    Spacing.xs,
                  ),
                  leading: BusinessAvatar(b.name, muted: b.isDraft),
                  title: Text(b.name),
                  subtitle: Text(
                    [
                      if (b.isDraft)
                        'New — added on first order'
                      else
                        'Verified with seller',
                      if (b.city.isNotEmpty) b.city,
                    ].join(' · '),
                  ),
                  onTap: () =>
                      ref.read(buyersProvider.notifier).setActive(b.key),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (b.key == book.activeKey)
                        Icon(
                          Icons.check_circle_rounded,
                          color: t.colorScheme.primary,
                        ),
                      PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'edit') {
                            context.push(
                              '/businesses/edit/${Uri.encodeComponent(b.key)}',
                            );
                          }
                          if (v == 'remove') {
                            ref.read(buyersProvider.notifier).remove(b.key);
                          }
                        },
                        itemBuilder: (_) => [
                          if (b.isDraft)
                            const PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit'),
                            ),
                          const PopupMenuItem(
                            value: 'remove',
                            child: Text('Remove from this phone'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: Spacing.md),
          OutlinedButton.icon(
            onPressed: () => showFindBusinessSheet(context),
            icon: const Icon(Icons.search_rounded),
            label: const Text('I\'ve ordered before — find my account'),
          ),
          if (shop?.allowNewBuyers ?? true) ...[
            const SizedBox(height: Spacing.sm),
            OutlinedButton.icon(
              onPressed: () => context.push('/businesses/new'),
              icon: const Icon(Icons.add_business_outlined),
              label: const Text('Add a new business'),
            ),
          ],
        ],
      ),
    );
  }
}
