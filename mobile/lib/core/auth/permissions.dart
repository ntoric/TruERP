import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session.dart';
import 'session_controller.dart';

/// What a route needs: any one of [any] (when non-empty) and every one of
/// [all].
class _Rule {
  const _Rule(this.pattern, this.any, [this.all = const []]);
  final String pattern;
  final List<String> any;
  final List<String> all;
}

/// Permissions that open each screen. Mirrors `frontend/lib/permissions.ts`
/// for the mobile routes; the API enforces the same rules
/// (backend/middleware/permissions.go), this only decides what to show.
///
/// `*` matches one path segment. The rule matching the most segments wins,
/// literals beating wildcards; routes not listed need nothing.
const _rules = <_Rule>[
  // Tabs
  _Rule('/tab/sales', ['invoices.read']),
  _Rule('/tab/purchases', ['purchases.read']),
  _Rule('/tab/parties', ['parties.read']),
  // Parties
  _Rule('/parties', ['parties.read']),
  _Rule('/parties/new', ['parties.create']),
  _Rule('/parties/*/edit', ['parties.update']),
  // Products & inventory
  _Rule('/products', ['products.read', 'products.create']),
  _Rule('/products/new', ['products.create']),
  _Rule('/products/*', ['products.read']),
  _Rule('/products/*/edit', ['products.update']),
  _Rule('/categories', ['categories.manage']),
  _Rule('/stock', ['inventory.read', 'inventory.adjust', 'inventory.transfer']),
  _Rule('/stock/movements', ['inventory.read']),
  _Rule('/stock/transfers', ['inventory.read', 'inventory.transfer']),
  _Rule('/stock/transfers/new', ['inventory.transfer']),
  _Rule('/warehouses', ['warehouses.manage', 'inventory.read']),
  _Rule('/warehouses/new', ['warehouses.manage']),
  _Rule('/warehouses/*/edit', ['warehouses.manage']),
  // Sales
  _Rule('/invoices', ['invoices.read']),
  _Rule('/invoices/new', ['invoices.create']),
  _Rule('/estimates', ['estimates.read']),
  _Rule('/estimates/new', ['estimates.create']),
  _Rule('/estimates/*/edit', ['estimates.update']),
  _Rule('/delivery-challans', ['delivery_challans.read']),
  _Rule('/delivery-challans/new', ['delivery_challans.create']),
  _Rule('/sales-returns', ['sales_returns.read']),
  _Rule('/sales-returns/new', ['sales_returns.create']),
  _Rule('/credit-notes', ['credit_notes.read']),
  _Rule('/credit-notes/new', ['credit_notes.create']),
  _Rule('/discounts', ['discounts.read', 'discounts.manage']),
  _Rule('/payments-in', ['payments.read']),
  _Rule('/payments-in/new', ['payments.create']),
  // Purchases
  _Rule('/purchases', ['purchases.read']),
  _Rule('/purchases/new', ['purchases.create']),
  _Rule('/purchase-orders', ['purchases.read']),
  _Rule('/purchase-orders/new', ['purchases.create']),
  _Rule('/purchase-returns', ['purchase_returns.read']),
  _Rule('/purchase-returns/new', ['purchase_returns.create']),
  _Rule('/debit-notes', ['debit_notes.read']),
  _Rule('/debit-notes/new', ['debit_notes.create']),
  _Rule('/payments-out', ['payment_outs.read']),
  _Rule('/payments-out/new', ['payment_outs.create']),
  // Money
  _Rule('/expenses', ['expenses.read']),
  _Rule('/expenses/new', ['expenses.create']),
  _Rule('/expenses/categories', ['expense_categories.manage']),
  _Rule('/expenses/*/edit', ['expenses.update']),
  _Rule('/cash-bank', ['cash_bank.read', 'cash_bank.manage']),
  _Rule('/cash-bank/routing', ['cash_bank.manage']),
  _Rule('/cash-bank/accounts', ['cash_bank.manage']),
  _Rule('/profit-distribution', [
    'profit_distribution.read',
    'profit_distribution.manage',
  ]),
  _Rule('/profit-distribution/new', ['profit_distribution.manage']),
  _Rule('/accounting', ['accounting.read', 'accounting.manage']),
  _Rule('/accounting/profit-loss', ['accounting.read', 'reports.profit']),
  // Reports
  // The hub opens for any report access and shows only what each role can see.
  _Rule('/reports', ['reports.read', 'reports.profit', 'gst.read', 'gst.file']),
  _Rule('/reports/*', ['reports.read']),
  _Rule('/reports/profit-loss', ['reports.profit']),
  _Rule('/reports/daily-profit', ['reports.profit']),
  _Rule('/reports/billwise-profit', ['reports.profit']),
  _Rule('/reports/party-balance', ['reports.read'], ['parties.balances']),
  _Rule('/gst', ['gst.read', 'gst.file']),
  // HR & payroll
  _Rule('/staff', ['staff.read']),
  _Rule('/staff/new', ['staff.create']),
  _Rule('/staff/*/edit', ['staff.update']),
  _Rule('/attendance', ['attendance.read', 'attendance.mark']),
  _Rule('/attendance-reminder', ['attendance.reminders']),
  _Rule('/payroll', ['payroll.read', 'payroll.run']),
  _Rule('/payroll/new', ['payroll.run']),
  // POS
  _Rule('/pos', ['pos.use']),
  _Rule('/pos/sessions', ['pos.sessions']),
  // Coming-soon modules (marketing, admin)
  _Rule('/m/loyalty', ['loyalty.read', 'loyalty.manage']),
  _Rule('/m/sms', ['marketing.read', 'marketing.send']),
  _Rule('/m/email', ['marketing.read', 'marketing.send']),
  _Rule('/m/whatsapp', ['marketing.read', 'marketing.send']),
  _Rule('/m/notifications', ['notifications.read']),
  _Rule('/m/users', [
    'users.read',
    'users.create',
    'users.update',
    'users.delete',
    'roles.manage',
  ]),
  _Rule('/m/audit', ['audit.read']),
  _Rule('/m/stores', ['stores.manage']),
  _Rule('/m/business', ['settings.read', 'settings.update']),
];

List<String> _segments(String path) =>
    path.split('/').where((s) => s.isNotEmpty).toList();

/// Score of [rule] against [path]: -1 when it doesn't match, otherwise higher
/// for more segments and more literals.
int _score(_Rule rule, List<String> path) {
  final pat = _segments(rule.pattern);
  if (pat.length > path.length) return -1;
  var literals = 0;
  for (var i = 0; i < pat.length; i++) {
    if (pat[i] == '*') continue;
    if (pat[i] != path[i]) return -1;
    literals++;
  }
  return pat.length * 100 + literals;
}

extension AppUserAccess on AppUser {
  /// True when the user holds at least one of [keys].
  bool canAny(Iterable<String> keys) => keys.any(can);

  /// True when the user holds every one of [keys].
  bool canAll(Iterable<String> keys) => keys.every(can);

  /// Whether the screen at [location] (a path, query string ignored) opens
  /// for this user.
  bool canOpen(String location) {
    final path = _segments(Uri.parse(location).path);
    _Rule? best;
    var bestScore = -1;
    for (final r in _rules) {
      final s = _score(r, path);
      if (s > bestScore) {
        best = r;
        bestScore = s;
      }
    }
    if (best == null) return true;
    return (best.any.isEmpty || canAny(best.any)) && canAll(best.all);
  }
}

/// Permission checks for widgets. Each call watches the current user, so the
/// widget rebuilds when a profile refresh changes the role.
extension PermissionRef on WidgetRef {
  bool can(String key) => watch(currentUserProvider)?.can(key) ?? false;
  bool canAny(Iterable<String> keys) =>
      watch(currentUserProvider)?.canAny(keys) ?? false;
  bool canOpen(String location) =>
      watch(currentUserProvider)?.canOpen(location) ?? false;
}
