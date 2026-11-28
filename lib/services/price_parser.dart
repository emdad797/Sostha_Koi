import 'text_utils.dart';

class ParsedPrice {
  final double? value;
  final double? max;
  final bool isRange;
  final bool noPrice;

  const ParsedPrice({this.value, this.max, this.isRange = false, this.noPrice = false});

  static const none = ParsedPrice(noPrice: true);
}

/// বাংলাদেশি দামের লেখা থেকে সংখ্যা বের করা: ৳ 1,25,000 / Tk. 999 / ১,২৫০ টাকা / ৳999 – ৳1,299
class PriceParser {
  static final _foreign = RegExp(r'(\$|€|£|₹|usd|eur|inr|rs\.?\s)', caseSensitive: false);
  static final _noPriceWords = RegExp(
    r'(call for price|out of stock|stock out|upcoming|coming soon|pre-?order|unavailable|স্টক নেই|আসছে)',
    caseSensitive: false,
  );
  static final _number = RegExp(r'\d[\d,]*(?:\.\d+)?');

  static ParsedPrice parse(String? input) {
    if (input == null) return ParsedPrice.none;
    var s = TextUtils.bnToEnDigits(TextUtils.decodeEntities(input)).trim();
    if (s.isEmpty) return ParsedPrice.none;
    if (_foreign.hasMatch(s) && !RegExp(r'(৳|tk|bdt|টাকা)', caseSensitive: false).hasMatch(s)) {
      return ParsedPrice.none;
    }
    // শতাংশ (ডিসকাউন্ট) বাদ
    s = s.replaceAll(RegExp(r'-?\d+(\.\d+)?\s*%'), ' ');
    // "Save ৳200" জাতীয় অংশ বাদ
    s = s.replaceAll(RegExp(r'(save|off|discount|ছাড়)\s*[:৳tk.bdt\s]*\d[\d,]*', caseSensitive: false), ' ');

    final matches = _number.allMatches(s).toList();
    if (matches.isEmpty) return ParsedPrice.none;

    final values = <double>[];
    for (final m in matches) {
      final raw = m.group(0)!.replaceAll(',', '');
      final v = double.tryParse(raw);
      if (v != null && v > 0) values.add(v);
    }
    if (values.isEmpty) {
      return _noPriceWords.hasMatch(s) ? ParsedPrice.none : ParsedPrice.none;
    }

    // রেঞ্জ: দুটি সংখ্যার মাঝে - / – / to
    if (matches.length >= 2) {
      final between = s.substring(matches[0].end, matches[1].start);
      if (RegExp(r'^\s*(৳|tk\.?|bdt)?\s*(-|–|—|to|থেকে)\s*(৳|tk\.?|bdt)?\s*$', caseSensitive: false)
          .hasMatch(between)) {
        final a = values[0], b = values.length > 1 ? values[1] : values[0];
        return ParsedPrice(value: a < b ? a : b, max: a < b ? b : a, isRange: true);
      }
    }
    return ParsedPrice(value: values.first);
  }

  /// JSON-এর সংখ্যা বা স্ট্রিং → double
  static double? toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    final p = parse(v.toString());
    return p.value;
  }

  static bool looksOutOfStock(String? s) {
    if (s == null) return false;
    return RegExp(r'(out of stock|stock out|sold out|unavailable|স্টক নেই|outofstock)',
            caseSensitive: false)
        .hasMatch(s);
  }

  /// 125000 → "1,25,000" (বাংলাদেশি গ্রুপিং)। bangla=true হলে বাংলা সংখ্যা।
  static String formatBdt(double? value, {bool bangla = false, bool symbol = true}) {
    if (value == null) return '—';
    final rounded = value.round();
    final neg = rounded < 0;
    var digits = rounded.abs().toString();
    String grouped;
    if (digits.length <= 3) {
      grouped = digits;
    } else {
      final last3 = digits.substring(digits.length - 3);
      var rest = digits.substring(0, digits.length - 3);
      final parts = <String>[];
      while (rest.length > 2) {
        parts.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) parts.insert(0, rest);
      grouped = '${parts.join(',')},$last3';
    }
    var out = '${neg ? '-' : ''}${symbol ? '৳' : ''}$grouped';
    if (bangla) out = TextUtils.enToBnDigits(out);
    return out;
  }
}
