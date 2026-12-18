import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../models/models.dart';
import '../utils/format.dart';
import 'local_json.dart';
import 'shops.dart';

/// Details of a business the seller doesn't know yet. The seller creates it
/// as a party when its first order arrives.
class BuyerProfile {
  const BuyerProfile({
    this.buyerType = 'business',
    this.name = '',
    this.phone = '',
    this.email = '',
    this.gstin = '',
    this.address = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
  });

  /// "business" or "individual".
  final String buyerType;
  final String name;
  final String phone;
  final String email;
  final String gstin;
  final String address;
  final String city;
  final String state;
  final String pincode;

  bool get isIndividual => buyerType == 'individual';

  JsonMap toJson() => {
    'buyer_type': buyerType,
    'name': name.trim(),
    'phone': phone.trim(),
    'email': email.trim(),
    'gstin': isIndividual ? '' : gstin.trim().toUpperCase(),
    'address': address.trim(),
    'city': city.trim(),
    'state': state,
    'pincode': pincode.trim(),
  };

  factory BuyerProfile.fromJson(JsonMap j) => BuyerProfile(
    buyerType: '${j['buyer_type'] ?? 'business'}',
    name: '${j['name'] ?? ''}',
    phone: '${j['phone'] ?? ''}',
    email: '${j['email'] ?? ''}',
    gstin: '${j['gstin'] ?? ''}',
    address: '${j['address'] ?? ''}',
    city: '${j['city'] ?? ''}',
    state: '${j['state'] ?? ''}',
    pincode: '${j['pincode'] ?? ''}',
  );
}

/// A business the buyer orders for, saved on this device for one shop.
///
/// * existing — a party the seller already has ([partyId] set); ordering
///   needs the phone registered with the seller.
/// * draft — a new business ([profile] set), created on its first order.
class SavedBuyer {
  const SavedBuyer.existing({
    required this.key,
    required String this.partyId,
    required this.name,
    this.city = '',
    this.phone = '',
  }) : profile = null;

  SavedBuyer.draft({required this.key, required BuyerProfile this.profile})
    : partyId = null,
      name = profile.name,
      city = profile.city,
      phone = profile.phone;

  final String key;
  final String? partyId;
  final BuyerProfile? profile;
  final String name;
  final String city;
  final String phone;

  bool get isDraft => profile != null;

  JsonMap toJson() => isDraft
      ? {'kind': 'draft', 'key': key, 'profile': profile!.toJson()}
      : {
          'kind': 'existing',
          'key': key,
          'party_id': partyId,
          'name': name,
          'city': city,
          'phone': phone,
        };

  static SavedBuyer fromJson(JsonMap j) => j['kind'] == 'draft'
      ? SavedBuyer.draft(
          key: '${j['key']}',
          profile: BuyerProfile.fromJson(JsonMap.from(j['profile'] as Map)),
        )
      : SavedBuyer.existing(
          key: '${j['key']}',
          partyId: '${j['party_id']}',
          name: '${j['name']}',
          city: '${j['city'] ?? ''}',
          phone: '${j['phone'] ?? ''}',
        );
}

class BuyerBook {
  const BuyerBook({this.buyers = const [], this.activeKey});
  final List<SavedBuyer> buyers;
  final String? activeKey;

  SavedBuyer? get active {
    for (final b in buyers) {
      if (b.key == activeKey) return b;
    }
    return null;
  }
}

/// The businesses saved for the active shop. Mirrors the web storefront's
/// "Ordering for" book so the same rules apply on both.
class BuyersController extends Notifier<BuyerBook> {
  String? _slug;
  String get _key => 'buyers:$_slug';

  @override
  BuyerBook build() {
    _slug = ref.watch(activeSlugProvider);
    if (_slug == null) return const BuyerBook();
    return readJson(ref.read(sharedPrefsProvider), _key, (d) {
      final m = d as Map;
      return BuyerBook(
        buyers: (m['buyers'] as List)
            .whereType<Map>()
            .map((e) => SavedBuyer.fromJson(JsonMap.from(e)))
            .toList(),
        activeKey: m['active'] as String?,
      );
    }, const BuyerBook());
  }

  void _save(BuyerBook b) {
    state = b;
    if (_slug == null) return;
    writeJson(
      ref.read(sharedPrefsProvider),
      _key,
      b.buyers.isEmpty
          ? null
          : {
              'buyers': b.buyers.map((e) => e.toJson()).toList(),
              'active': b.activeKey,
            },
    );
  }

  void setActive(String? key) => _save(
    BuyerBook(
      buyers: state.buyers,
      activeKey: key != null && state.buyers.any((b) => b.key == key)
          ? key
          : null,
    ),
  );

  /// Saves an existing party and makes it active.
  String saveExisting({
    required String partyId,
    required String name,
    String city = '',
    required String phone,
  }) {
    final entry = SavedBuyer.existing(
      key: 'party:$partyId',
      partyId: partyId,
      name: name,
      city: city,
      phone: phone,
    );
    _upsert(entry);
    return entry.key;
  }

  /// Saves a new business and makes it active. Pass [draftKey] when editing
  /// so a changed phone doesn't create a second entry.
  String saveDraft(BuyerProfile profile, {String? draftKey}) {
    String? key = draftKey;
    if (key == null) {
      final pk = phoneKey(profile.phone);
      for (final b in state.buyers) {
        if (b.isDraft && pk.isNotEmpty && phoneKey(b.phone) == pk) key = b.key;
      }
    }
    final entry = SavedBuyer.draft(
      key:
          key ??
          'draft:${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
      profile: profile,
    );
    _upsert(entry);
    return entry.key;
  }

  void _upsert(SavedBuyer entry) {
    final exists = state.buyers.any((b) => b.key == entry.key);
    _save(
      BuyerBook(
        buyers: exists
            ? [for (final b in state.buyers) b.key == entry.key ? entry : b]
            : [...state.buyers, entry],
        activeKey: entry.key,
      ),
    );
  }

  void remove(String key) => _save(
    BuyerBook(
      buyers: state.buyers.where((b) => b.key != key).toList(),
      activeKey: state.activeKey == key ? null : state.activeKey,
    ),
  );

  /// After an order: a verified (or newly created) buyer is saved as the
  /// seller's party, replacing the draft it came from. An unverified match
  /// drops an existing entry (its phone no longer matches) but keeps drafts,
  /// since what the buyer typed is still right.
  void afterOrder({
    required String usedKey,
    required PlacedOrder res,
    required String name,
    required String city,
    required String phone,
  }) {
    final used = state.buyers.where((b) => b.key == usedKey).firstOrNull;
    if (!(res.verified || res.buyerMatch == 'created')) {
      if (used != null && !used.isDraft) remove(usedKey);
      return;
    }
    final key = 'party:${res.partyId}';
    final entry = SavedBuyer.existing(
      key: key,
      partyId: res.partyId,
      name: name,
      city: city,
      phone: phone,
    );
    final others = state.buyers
        .where((b) => b.key != key && b.key != usedKey)
        .toList();
    final idx = state.buyers.indexWhere((b) => b.key == usedKey);
    final buyers = [...others];
    buyers.insert(idx < 0 ? buyers.length : idx.clamp(0, buyers.length), entry);
    _save(BuyerBook(buyers: buyers, activeKey: key));
  }
}

final buyersProvider = NotifierProvider<BuyersController, BuyerBook>(
  BuyersController.new,
);
