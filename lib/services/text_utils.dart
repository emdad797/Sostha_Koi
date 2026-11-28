/// টেক্সট নরমালাইজেশন, বাংলা সংখ্যা, ক্যাটাগরি অনুমান ইত্যাদি।
class TextUtils {
  static const _bnDigits = '০১২৩৪৫৬৭৮৯';
  static const _enDigits = '0123456789';

  static String bnToEnDigits(String s) {
    final b = StringBuffer();
    for (final ch in s.split('')) {
      final i = _bnDigits.indexOf(ch);
      b.write(i >= 0 ? _enDigits[i] : ch);
    }
    return b.toString();
  }

  static String enToBnDigits(String s) {
    final b = StringBuffer();
    for (final ch in s.split('')) {
      final i = _enDigits.indexOf(ch);
      b.write(i >= 0 ? _bnDigits[i] : ch);
    }
    return b.toString();
  }

  /// ছোট হাতের অক্ষর, বাংলা সংখ্যা → ইংরেজি, অপ্রয়োজনীয় চিহ্ন বাদ।
  static String normalize(String s) {
    var t = bnToEnDigits(s).toLowerCase();
    t = t.replaceAll(RegExp(r'[​-‍﻿]'), '');
    t = t.replaceAll(RegExp(r'[(){}\[\],;:!?"“”‘’|*_+=~`<>]'), ' ');
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t;
  }

  /// টোকেন: ইংরেজি অক্ষর/সংখ্যা ও বাংলা অক্ষর রাখা হয়।
  static List<String> tokens(String s) {
    final n = normalize(s).replaceAll(RegExp(r'[^a-z0-9ঀ-৿/.\s-]'), ' ');
    return n
        .split(RegExp(r'[\s\-]+'))
        .map((e) => e.replaceAll(RegExp(r'^[./]+|[./]+$'), ''))
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static String compact(String s) =>
      normalize(s).replaceAll(RegExp(r'[^a-z0-9ঀ-৿]'), '');

  static const stopWords = {
    'price', 'in', 'bangladesh', 'bd', 'the', 'for', 'with', 'and', 'new', 'original',
    'best', 'buy', 'online', 'shop', 'official', 'latest', 'a', 'an', 'of', 'by',
    'দাম', 'বাংলাদেশে', 'বাংলাদেশ', 'নতুন', 'অরিজিনাল', 'কত', 'এর', 'কিনুন',
  };

  static List<String> significantTokens(String s) =>
      tokens(s).where((t) => !stopWords.contains(t)).toList();

  /// মডেল-টাইপ টোকেন (অক্ষর+সংখ্যা মিশ্র, যেমন a55, s24, rtx4060)।
  static bool isModelToken(String t) =>
      RegExp(r'[a-z]').hasMatch(t) && RegExp(r'\d').hasMatch(t) && t.length >= 2;

  static bool looksLikeUrl(String s) {
    final t = s.trim();
    return RegExp(r'^(https?://|www\.)\S+$', caseSensitive: false).hasMatch(t) ||
        RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+/\S*$', caseSensitive: false).hasMatch(t);
  }

  static String? firstUrlIn(String s) {
    final m = RegExp(r'(https?://[^\s]+)', caseSensitive: false).firstMatch(s);
    if (m != null) return m.group(1);
    if (looksLikeUrl(s)) return s.trim().startsWith('http') ? s.trim() : 'https://${s.trim()}';
    return null;
  }

  static bool looksLikeImageUrl(String s) =>
      RegExp(r'^https?://\S+\.(jpe?g|png|webp|gif)(\?\S*)?$', caseSensitive: false)
          .hasMatch(s.trim());

  /// কী-ওয়ার্ড দেখে ক্যাটাগরি অনুমান (AI ছাড়া)।
  static String? guessCategory(String s) {
    final t = normalize(s);
    bool any(List<String> words) => words.any((w) => t.contains(w));
    if (any([
      'phone', 'mobile', 'laptop', 'charger', ' tv', 'television', 'monitor', 'headphone',
      'earbud', 'earphone', 'smartwatch', 'router', 'ssd', 'hdd', 'camera', 'tablet', 'ipad',
      'iphone', 'samsung', 'xiaomi', 'redmi', 'realme', 'oppo', 'vivo', 'infinix', 'tecno',
      'keyboard', 'mouse', 'speaker', 'power bank', 'powerbank', 'fridge', 'refrigerator',
      'air conditioner', 'oven', 'blender', 'iron', 'printer', 'gpu', 'graphics card',
      'processor', 'motherboard', 'macbook', 'pixel', 'oneplus', 'walton', 'cable', 'adapter',
      'মোবাইল', 'ফোন', 'ল্যাপটপ', 'চার্জার', 'টিভি', 'ফ্রিজ', 'হেডফোন', 'মনিটর',
    ])) {
      return 'electronics';
    }
    if (any([
      'rice', 'oil', 'dal', 'lentil', 'sugar', 'salt', 'milk', 'egg', 'atta', 'flour',
      'spice', 'masala', 'tea', 'coffee', 'biscuit', 'noodles', 'ghee', 'honey',
      'চাল', 'তেল', 'ডাল', 'চিনি', 'লবণ', 'দুধ', 'ডিম', 'আটা', 'মসলা', 'চা', 'মধু', 'ঘি',
    ])) {
      return 'grocery';
    }
    if (any(['book', 'novel', 'বই', 'উপন্যাস'])) return 'books';
    if (any([
      'cream', 'lotion', 'shampoo', 'face wash', 'facewash', 'serum', 'lipstick', 'perfume',
      'sunscreen', 'moisturizer', 'toner', 'ক্রিম', 'শ্যাম্পু', 'লোশন', 'পারফিউম',
    ])) {
      return 'beauty';
    }
    if (any([
      'shirt', 't-shirt', 'panjabi', 'saree', 'shoe', 'sandal', 'jeans', 'bag', 'kurti',
      'শার্ট', 'পাঞ্জাবি', 'শাড়ি', 'জুতা', 'ব্যাগ',
    ])) {
      return 'fashion';
    }
    return null;
  }

  /// সাধারণ HTML entity ডিকোড।
  static String decodeEntities(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#039;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&#8211;', '–')
      .replaceAll('&#8217;', '’')
      .replaceAll('&#2547;', '৳');

  static String stripTags(String s) =>
      decodeEntities(s.replaceAll(RegExp(r'<[^>]*>'), ' ')).replaceAll(RegExp(r'\s+'), ' ').trim();

  static String absoluteUrl(String base, String href) {
    final h = href.trim();
    if (h.isEmpty) return base;
    if (h.startsWith('//')) return 'https:$h';
    if (h.startsWith('http://') || h.startsWith('https://')) return h;
    try {
      return Uri.parse(base.endsWith('/') ? base : '$base/').resolve(h).toString();
    } catch (_) {
      return h;
    }
  }

  static String hostOf(String url) {
    try {
      return Uri.parse(url).host.replaceFirst(RegExp(r'^www\.'), '');
    } catch (_) {
      return url;
    }
  }

  /// লিংকের শেষ অংশ থেকে পণ্যের নাম অনুমান (সাইট ব্লক করলে কাজে লাগে)।
  static String? titleFromUrlSlug(String url) {
    try {
      final segs = Uri.parse(url).pathSegments.where((s) => s.isNotEmpty).toList();
      if (segs.isEmpty) return null;
      var slug = segs.last;
      if (slug.length < 6 && segs.length > 1) slug = segs[segs.length - 2];
      slug = slug.replaceAll(RegExp(r'\.(html?|php|aspx?)$'), '');
      slug = slug.replaceAll(RegExp(r'-i\d+(-s\d+)?$'), ''); // Daraz id
      slug = slug.replaceAll(RegExp(r'[-_+]+'), ' ').trim();
      if (slug.length < 4 || RegExp(r'^\d+$').hasMatch(slug)) return null;
      return Uri.decodeComponent(slug);
    } catch (_) {
      return null;
    }
  }
}
