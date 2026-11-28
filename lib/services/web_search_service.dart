import 'dart:convert';

import '../models/offer.dart';
import 'net.dart';
import 'price_parser.dart';
import 'text_utils.dart';

class WebResult {
  final String title;
  final String link;
  final String snippet;
  WebResult(this.title, this.link, this.snippet);
}

/// Serper.dev — গুগল সার্চ রেজাল্ট (ফ্রি স্টার্টার ক্রেডিট আছে)।
class WebSearchService {
  final String apiKey;
  final Net net;

  WebSearchService({required this.apiKey, required this.net});

  static const _skipHosts = [
    'facebook.com', 'youtube.com', 'wikipedia.org', 'gsmarena.com', 'mobiledokan.com',
    'tiktok.com', 'instagram.com', 'reddit.com', 'quora.com', 'x.com', 'twitter.com',
    'pinterest.com', 'linkedin.com', 'amazon.com', 'aliexpress.com', 'alibaba.com',
    'ebay.com', 'flipkart.com', 'google.com',
  ];

  Map<String, String> get _h => {'X-API-KEY': apiKey};

  Future<dynamic> _post(String endpoint, Map<String, dynamic> body) async {
    final r = await net.postJsonRaw('https://google.serper.dev/$endpoint', body,
        headers: _h, timeout: const Duration(seconds: 20));
    if (r.statusCode != 200) {
      throw NetException('Serper ত্রুটি (${r.statusCode}) — key ঠিক আছে কি না দেখুন', statusCode: r.statusCode);
    }
    return jsonDecode(Net.decode(r));
  }

  Future<List<WebResult>> search(String query, {String? site}) async {
    final q = site == null ? '$query price in Bangladesh' : '$query site:$site';
    final j = await _post('search', {'q': q, 'gl': 'bd', 'hl': 'en', 'num': 20});
    final out = <WebResult>[];
    for (final o in (j['organic'] as List? ?? []).whereType<Map>()) {
      final link = o['link']?.toString() ?? '';
      if (link.isEmpty) continue;
      out.add(WebResult(o['title']?.toString() ?? '', link, o['snippet']?.toString() ?? ''));
    }
    return out;
  }

  /// গুগল শপিং — অনেক সময় সরাসরি দাম দেয়।
  Future<List<Offer>> shopping(String query) async {
    final j = await _post('shopping', {'q': query, 'gl': 'bd', 'hl': 'en', 'num': 20});
    final out = <Offer>[];
    for (final o in (j['shopping'] as List? ?? []).whereType<Map>()) {
      final title = o['title']?.toString() ?? '';
      final link = o['link']?.toString() ?? '';
      final priceStr = o['price']?.toString();
      if (title.isEmpty || link.isEmpty) continue;
      final p = PriceParser.parse(priceStr);
      if (p.value == null) continue;
      final source = o['source']?.toString() ?? TextUtils.hostOf(link);
      out.add(Offer(
        siteId: 'web:${source.toLowerCase()}',
        siteName: source,
        title: title,
        url: link,
        price: p.value,
        isRange: p.isRange,
        imageUrl: o['imageUrl']?.toString(),
        source: 'shopping',
      ));
    }
    return out;
  }

  /// ছবির URL দিয়ে Google Lens — পণ্যের নাম অনুমান।
  Future<String?> lensTitle(String imageUrl) async {
    final j = await _post('lens', {'url': imageUrl, 'gl': 'bd', 'hl': 'en'});
    final list = (j['organic'] ?? j['visual_matches']) as List?;
    if (list == null || list.isEmpty) return null;
    return (list.first as Map)['title']?.toString();
  }

  /// যে লিংকগুলো দোকানের পণ্যের পেজ হতে পারে।
  static bool looksLikeShopLink(String url, Set<String> knownHosts) {
    final host = TextUtils.hostOf(url);
    if (_skipHosts.any((h) => host == h || host.endsWith('.$h'))) return false;
    if (knownHosts.contains(host)) return true;
    if (host.endsWith('.bd')) return true;
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    return path.contains('/product') || path.contains('/shop/') || path.contains('/item');
  }
}
