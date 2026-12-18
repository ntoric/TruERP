import 'package:intl/intl.dart';

final _inr = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);
final _inr0 = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);

/// ₹1,23,456.50 — drops the paise when the amount is whole.
String money(num v) =>
    v == v.roundToDouble() ? _inr0.format(v) : _inr.format(v);

/// 12, 2.5, 0.125 — no trailing zeros.
String qty(num v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v
      .toStringAsFixed(3)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

String qtyUnit(num v, String unit) => unit.isEmpty ? qty(v) : '${qty(v)} $unit';

String dateTime(DateTime? d) =>
    d == null ? '' : DateFormat('d MMM yyyy, h:mm a').format(d.toLocal());
String date(DateTime? d) =>
    d == null ? '' : DateFormat('d MMM yyyy').format(d.toLocal());

/// "Today, 3:10 PM" / "Yesterday" / "12 Mar".
String relativeDay(DateTime? d, {DateTime? now}) {
  if (d == null) return '';
  final local = d.toLocal();
  final n = now ?? DateTime.now();
  final days = DateTime(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime(local.year, local.month, local.day)).inDays;
  if (days == 0) return 'Today, ${DateFormat('h:mm a').format(local)}';
  if (days == 1) return 'Yesterday';
  if (local.year == n.year) return DateFormat('d MMM').format(local);
  return DateFormat('d MMM yyyy').format(local);
}

/// Last 10 digits of a phone number — how the server compares phones.
String phoneKey(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  return digits.length >= 10 ? digits.substring(digits.length - 10) : '';
}

final gstinPattern = RegExp(r'^[0-9]{2}[A-Z0-9]{13}$');
