import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// shared_preferences-এর ছোট র‍্যাপার — JSON হিসেবে সেভ/লোড।
class Store {
  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  static SharedPreferences get prefs {
    final p = _prefs;
    if (p == null) throw StateError('Store.init() আগে কল করতে হবে');
    return p;
  }

  static dynamic getJson(String key) {
    final s = prefs.getString(key);
    if (s == null || s.isEmpty) return null;
    try {
      return jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  static Future<void> setJson(String key, Object? value) async {
    if (value == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, jsonEncode(value));
    }
  }

  static String? getString(String key) => prefs.getString(key);
  static Future<void> setString(String key, String value) => prefs.setString(key, value);
  static Future<void> remove(String key) => prefs.remove(key);
}
