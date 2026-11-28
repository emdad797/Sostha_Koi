import 'dart:convert';

/// AI-এর উত্তর থেকে নিরাপদে JSON বের করা।
class AiJson {
  static dynamic tryParse(String text) {
    var t = text.trim();
    t = t.replaceAll(RegExp(r'^```(?:json|JSON)?\s*', multiLine: false), '');
    t = t.replaceAll(RegExp(r'\s*```\s*$'), '');
    try {
      return jsonDecode(t);
    } catch (_) {}
    final firstObj = t.indexOf('{');
    final firstArr = t.indexOf('[');
    int start;
    if (firstObj < 0 && firstArr < 0) return null;
    if (firstObj < 0) {
      start = firstArr;
    } else if (firstArr < 0) {
      start = firstObj;
    } else {
      start = firstObj < firstArr ? firstObj : firstArr;
    }
    final close = t[start] == '{' ? '}' : ']';
    final end = t.lastIndexOf(close);
    if (end <= start) return null;
    try {
      return jsonDecode(t.substring(start, end + 1));
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? asMap(dynamic v) {
    if (v is Map) return Map<String, dynamic>.from(v);
    if (v is List && v.isNotEmpty && v.first is Map) return Map<String, dynamic>.from(v.first as Map);
    return null;
  }

  /// লিস্ট বা {"items":[...]} / {"offers":[...]} যেকোনোটা থেকে লিস্ট।
  static List<Map<String, dynamic>> asList(dynamic v, {List<String> keys = const ['items', 'offers', 'results', 'products', 'data']}) {
    dynamic list = v;
    if (v is Map) {
      for (final k in keys) {
        if (v[k] is List) {
          list = v[k];
          break;
        }
      }
    }
    if (list is List) {
      return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return [];
  }

  static List<String> strList(dynamic v) {
    if (v is List) return v.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList();
    if (v is String && v.trim().isNotEmpty) return [v.trim()];
    return [];
  }

  static String? str(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty || s == 'null' ? null : s;
  }
}
