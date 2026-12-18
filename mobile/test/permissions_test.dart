import 'package:flutter_test/flutter_test.dart';
import 'package:truerp_mobile/core/auth/permissions.dart';
import 'package:truerp_mobile/core/auth/session.dart';
import 'package:truerp_mobile/core/router/modules.dart';

AppUser _user(Set<String>? perms, {String role = 'staff'}) => AppUser(
  id: 'u',
  name: 'Test User',
  email: 't@example.com',
  role: role,
  permissions: perms,
);

void main() {
  group('canOpen', () {
    final staff = _user({
      'dashboard.read',
      'invoices.read',
      'invoices.create',
      'parties.read',
      'parties.create',
      'products.read',
      'payments.create',
    });

    test('opens screens the role holds', () {
      expect(staff.canOpen('/invoices'), isTrue);
      expect(staff.canOpen('/invoices/new'), isTrue);
      expect(staff.canOpen('/invoices/abc-123'), isTrue);
      expect(staff.canOpen('/parties?type=customer'), isTrue);
      expect(staff.canOpen('/payments-in/new?party=1'), isTrue);
    });

    test('blocks screens the role lacks', () {
      expect(staff.canOpen('/purchases'), isFalse);
      expect(staff.canOpen('/tab/purchases'), isFalse);
      expect(staff.canOpen('/payments-in'), isFalse);
      expect(staff.canOpen('/products/new'), isFalse);
      expect(staff.canOpen('/products/p1/edit'), isFalse);
      expect(staff.canOpen('/parties/p1/edit'), isFalse);
      expect(staff.canOpen('/cash-bank'), isFalse);
    });

    test('literal segments beat wildcards', () {
      final u = _user({'products.create'});
      // `/products/new` (literal) wins over `/products/*` (products.read).
      expect(u.canOpen('/products/new'), isTrue);
      expect(u.canOpen('/products/p1'), isFalse);
    });

    test('unlisted routes are open', () {
      final none = _user(const {});
      expect(none.canOpen('/home'), isTrue);
      expect(none.canOpen('/more'), isTrue);
      expect(none.canOpen('/m/support'), isTrue);
    });

    test('party balance report needs reports and balances', () {
      expect(
        _user({'reports.read'}).canOpen('/reports/party-balance'),
        isFalse,
      );
      expect(
        _user({
          'reports.read',
          'parties.balances',
        }).canOpen('/reports/party-balance'),
        isTrue,
      );
    });

    test('reports hub opens for GST-only roles but reports stay gated', () {
      final gst = _user({'gst.read'});
      expect(gst.canOpen('/reports'), isTrue);
      expect(gst.canOpen('/gst'), isTrue);
      expect(gst.canOpen('/reports/daily'), isFalse);
      expect(gst.canOpen('/reports/profit-loss'), isFalse);
      expect(_user({'reports.profit'}).canOpen('/reports/profit-loss'), isTrue);
    });

    test('super admins open everything', () {
      final owner = _user(const {}, role: 'owner');
      expect(owner.canOpen('/purchases/new'), isTrue);
      expect(owner.can('cash_bank.delete'), isTrue);
    });

    test('a missing permission list shows everything (API enforces)', () {
      final legacy = _user(null);
      expect(legacy.canOpen('/purchases/new'), isTrue);
      expect(legacy.can('invoices.delete'), isTrue);
    });
  });

  test('profile JSON without permissions parses as null', () {
    final u = AppUser.fromJson({'id': '1', 'role': 'staff'});
    expect(u.permissions, isNull);
    final v = AppUser.fromJson({
      'id': '1',
      'role': 'staff',
      'permissions': ['invoices.read'],
    });
    expect(v.permissions, {'invoices.read'});
  });

  test('module hub hides modules the role cannot open', () {
    final u = _user({'invoices.read', 'products.read'});
    final visible = {
      for (final g in moduleGroups)
        for (final m in g.modules)
          if (m.visibleTo(u)) m.id,
    };
    expect(visible, containsAll(['invoices', 'products']));
    expect(visible, isNot(contains('purchase-bills')));
    expect(visible, isNot(contains('cash-bank')));
    expect(visible, isNot(contains('users')));
    expect(visible, isNot(contains('reports')));
  });

  test('admin modules follow permissions, not role names', () {
    Set<String> visible(AppUser u) => {
      for (final g in moduleGroups)
        for (final m in g.modules)
          if (m.visibleTo(u)) m.id,
    };
    // A custom role with user and audit permissions sees both, like the web.
    final auditor = _user({'users.read', 'audit.read'});
    expect(visible(auditor), containsAll(['users', 'audit']));
    expect(visible(_user({'roles.manage'})), contains('users'));
    // An admin without them sees neither.
    final admin = _user({'invoices.read'}, role: 'admin');
    expect(visible(admin), isNot(contains('users')));
    expect(visible(admin), isNot(contains('audit')));
    // Stores stays for super admins only.
    expect(visible(_user({'stores.manage'})), isNot(contains('stores')));
    expect(visible(_user(null, role: 'owner')), contains('stores'));
  });
}
