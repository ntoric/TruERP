import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Small JSON-in-SharedPreferences helper. Corrupt or missing values fall
/// back to [fallback] instead of throwing, so a bad write never bricks the app.
T readJson<T>(
  SharedPreferences prefs,
  String key,
  T Function(dynamic) parse,
  T fallback,
) {
  final raw = prefs.getString(key);
  if (raw == null || raw.isEmpty) return fallback;
  try {
    return parse(jsonDecode(raw));
  } catch (_) {
    return fallback;
  }
}

Future<void> writeJson(SharedPreferences prefs, String key, Object? value) =>
    value == null ? prefs.remove(key) : prefs.setString(key, jsonEncode(value));
