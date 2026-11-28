import '../models/offer.dart';
import '../models/product_query.dart';
import 'text_utils.dart';

/// ভ্যারিয়েন্ট তথ্য: RAM/স্টোরেজ/ওয়াট/সাইজ/mAh
class VariantInfo {
  final int? ram;
  final int? storage;
  final int? watt;
  final double? inch;
  final int? mah;
  final Set<String> qualifiers;

  VariantInfo({this.ram, this.storage, this.watt, this.inch, this.mah, Set<String>? qualifiers})
      : qualifiers = qualifiers ?? {};

  static const qualifierWords = {
    'pro', 'plus', 'max', 'ultra', 'lite', 'mini', 'neo', 'prime', 'fe', 'air', 'turbo', 'edge',
  };

  static VariantInfo of(String text) {
    final t = TextUtils.normalize(text);
    int? ram, storage, watt, mah;
    double? inch;

    final slash = RegExp(r'\b(\d{1,2})\s*(?:gb)?\s*/\s*(\d{2,4})\s*(gb|tb)?\b').firstMatch(t);
    if (slash != null) {
      ram = int.tryParse(slash.group(1)!);
      storage = int.tryParse(slash.group(2)!);
      if (slash.group(3) == 'tb' && storage != null) storage = storage * 1024;
    } else {
      final gbs = RegExp(r'\b(\d{1,4})\s*(gb|tb)\b').allMatches(t).toList();
      final nums = gbs.map((m) {
        final v = int.parse(m.group(1)!);
        return m.group(2) == 'tb' ? v * 1024 : v;
      }).toList();
      if (nums.length >= 2) {
        nums.sort();
        ram = nums.first;
        storage = nums.last;
      } else if (nums.length == 1) {
        if (nums.first >= 32) {
          storage = nums.first;
        } else {
          ram = nums.first;
        }
      }
    }
    final w = RegExp(r'\b(\d{1,3})\s*(w|watt|ওয়াট)\b').firstMatch(t);
    if (w != null) watt = int.tryParse(w.group(1)!);
    final inchM = RegExp(r'\b(\d{1,3}(?:\.\d)?)\s*(inch|in\b|"|ইঞ্চি)').firstMatch(t);
    if (inchM != null) inch = double.tryParse(inchM.group(1)!);
    final mahM = RegExp(r'\b(\d{3,5})\s*mah\b').firstMatch(t);
    if (mahM != null) mah = int.tryParse(mahM.group(1)!);

    final toks = TextUtils.tokens(t).toSet();
    final q = toks.intersection(qualifierWords);
    return VariantInfo(ram: ram, storage: storage, watt: watt, inch: inch, mah: mah, qualifiers: q);
  }

  /// কোনো স্পষ্ট অমিল আছে কি না
  bool conflictsWith(VariantInfo other) {
    bool diff<T>(T? a, T? b) => a != null && b != null && a != b;
    return diff(ram, other.ram) ||
        diff(storage, other.storage) ||
        diff(watt, other.watt) ||
        diff(inch, other.inch) ||
        diff(mah, other.mah);
  }
}

class OfferMatcher {
  static const accessoryWords = [
    'case', 'cover', 'glass', 'protector', 'screen guard', 'tempered', 'strap', 'skin',
    'sticker', 'holder', 'stand', 'pouch', 'back cover', 'replacement', 'spare', 'parts',
    'কভার', 'গ্লাস', 'প্রটেক্টর',
  ];
  static const usedWords = [
    'used', 'refurbished', 'renewed', 'second hand', 'pre-owned', 'preowned', 'open box',
    'copy', 'replica', 'master copy', 'clone', 'first copy', 'পুরাতন', 'ব্যবহৃত', 'কপি',
  ];

  /// একটি অফারের সাথে কোয়েরির মিল 0..1 এবং গ্রুপ ঠিক করে।
  static void score(ProductQuery q, Offer o) {
    final query = q.primaryQuery;
    final qNorm = TextUtils.normalize(query);
    final title = TextUtils.normalize(o.title);
    final titleCompact = TextUtils.compact(o.title);
    final titleTokens = TextUtils.tokens(title).toSet();

    final qTokens = TextUtils.significantTokens(query);
    if (qTokens.isEmpty) {
      o.matchScore = 0.5;
      o.group = MatchGroup.similar;
      return;
    }

    bool has(String tok) => titleTokens.contains(tok) || titleCompact.contains(TextUtils.compact(tok));

    var found = 0;
    for (final t in qTokens) {
      if (has(t)) found++;
    }
    double s = found / qTokens.length;

    // মডেল নম্বর অবশ্যই মিলতে হবে
    final modelTokens = qTokens.where((t) => TextUtils.isModelToken(t) || RegExp(r'^\d{2,4}$').hasMatch(t));
    for (final m in modelTokens) {
      if (!has(m)) s *= 0.55;
    }

    // ব্র্যান্ড
    final brand = q.brand?.toLowerCase().trim();
    if (brand != null && brand.isNotEmpty && !title.contains(brand)) s *= 0.7;

    // must-have
    for (final m in q.mustHave) {
      if (m.trim().isNotEmpty && !has(m.toLowerCase())) s *= 0.75;
    }

    // ভ্যারিয়েন্ট
    final qv = VariantInfo.of(qNorm);
    final tv = VariantInfo.of(title);
    var variantMismatch = qv.conflictsWith(tv);
    final extraQualifiers = tv.qualifiers.difference(qv.qualifiers);
    final missingQualifiers = qv.qualifiers.difference(tv.qualifiers);
    if (extraQualifiers.isNotEmpty || missingQualifiers.isNotEmpty) variantMismatch = true;
    if (variantMismatch) s *= 0.7;

    // অ্যাক্সেসরিজ / ব্যবহৃত
    bool queryHas(List<String> words) => words.any((w) => qNorm.contains(w));
    bool titleHas(List<String> words) => words.any((w) => title.contains(w));
    if (!queryHas(accessoryWords) && titleHas(accessoryWords)) s *= 0.3;
    if (q.newOnly && !queryHas(usedWords) && titleHas(usedWords)) s *= 0.3;
    for (final ex in q.exclude) {
      final e = ex.toLowerCase().trim();
      if (e.isNotEmpty && !qNorm.contains(e) && title.contains(e)) s *= 0.4;
    }

    o.matchScore = s.clamp(0.0, 1.0).toDouble();
    if (o.matchScore >= 0.75 && !variantMismatch) {
      o.group = MatchGroup.exact;
    } else if (o.matchScore >= 0.4) {
      o.group = MatchGroup.similar;
    } else {
      o.group = MatchGroup.irrelevant;
    }
  }

  static double? median(List<double> values) {
    if (values.isEmpty) return null;
    final v = [...values]..sort();
    final mid = v.length ~/ 2;
    return v.length.isOdd ? v[mid] : (v[mid - 1] + v[mid]) / 2;
  }
}
