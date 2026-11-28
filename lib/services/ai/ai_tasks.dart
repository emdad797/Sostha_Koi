import 'dart:convert';
import 'dart:typed_data';

import '../../models/offer.dart';
import '../price_parser.dart';
import 'ai_json.dart';
import 'ai_service.dart';

const kCategories = ['electronics', 'grocery', 'books', 'beauty', 'fashion', 'home', 'general'];

/// AI দিয়ে যে যে কাজ হয় — প্রতিটির জন্য আলাদা প্রম্পট।
class AiTasks {
  final AiService ai;
  AiTasks(this.ai);

  static const _baseSystem =
      'You are a product-search assistant for Bangladeshi online shopping. '
      'Users write in Bangla, English or mixed Banglish. Prices are in BDT (Taka). '
      'Always answer with valid JSON only, no markdown, no commentary.';

  Future<dynamic> _json(String system, String user,
      {Uint8List? image, String mime = 'image/jpeg', bool webSearch = false}) async {
    final first = await ai.complete(
        system: system, user: user, image: image, imageMime: mime, json: true, webSearch: webSearch);
    final parsed = AiJson.tryParse(first);
    if (parsed != null) return parsed;
    final second = await ai.complete(
        system: system,
        user: '$user\n\nYour previous answer was not valid JSON. Return ONLY valid JSON.',
        image: image,
        imageMime: mime,
        json: true,
        webSearch: webSearch);
    final p2 = AiJson.tryParse(second);
    if (p2 == null) throw AiException('AI সঠিক JSON দেয়নি');
    return p2;
  }

  /// টেক্সট কোয়েরি বোঝা।
  Future<Map<String, dynamic>> understandQuery(String text) async {
    final r = await _json(_baseSystem, '''
The user is searching for this product: "$text"

Return JSON:
{
  "canonical_name": "clean English product name with brand, model and variant",
  "brand": "brand or null",
  "model": "model or null",
  "variant": "e.g. 8GB/256GB, 25W, 1kg, or null",
  "category": one of ${jsonEncode(kCategories)},
  "must_have_tokens": ["tokens that MUST appear in a matching product title"],
  "exclude_tokens": ["words that indicate a different product, e.g. case, cover, used for a phone"],
  "search_queries": ["2 to 4 short shop-search queries, English first; add a Bangla one only if the product is usually sold with a Bangla name"]
}
Keep search_queries short (2-6 words), like what you would type in a shop's search box.''');
    return AiJson.asMap(r) ?? {};
  }

  /// ছবি থেকে পণ্য চেনা।
  Future<Map<String, dynamic>> identifyImage(Uint8List image, String mime) async {
    final r = await _json(_baseSystem, '''
Identify the product in this photo as precisely as possible (brand, exact model, variant like storage/size/weight if visible on the product or box).
Return JSON:
{
  "product_name": "best full English product name",
  "brand": "brand or null",
  "model": "model or null",
  "variant": "variant or null",
  "category": one of ${jsonEncode(kCategories)},
  "search_queries": ["2 to 4 short shop-search queries"],
  "confidence": 0.0 to 1.0,
  "notes_bn": "one short Bangla sentence about what you see"
}''', image: image, mime: mime);
    return AiJson.asMap(r) ?? {};
  }

  /// পণ্যের পেজ থেকে তথ্য।
  Future<Map<String, dynamic>> extractProductFromPage(String pageText, String url) async {
    final r = await _json(_baseSystem, '''
This is the text of a product page ($url). Extract the main product.
Return JSON: {"title": "...", "brand": "... or null", "model": "... or null", "variant": "... or null", "price": number or null (BDT, the current selling price), "in_stock": true/false/null}

PAGE:
$pageText''');
    return AiJson.asMap(r) ?? {};
  }

  /// সার্চ-রেজাল্ট পেজ থেকে অফার লিস্ট।
  Future<List<Offer>> extractOffersFromPage(
      String pageText, String query, String siteId, String siteName) async {
    final r = await _json(_baseSystem, '''
This is a shop's search-results page for "$query". Links are written as [text](url).
List the products on the page (max 20) with their current selling price in BDT.
Return JSON: {"items": [{"title": "...", "price": number or null, "old_price": number or null, "url": "full url", "in_stock": true/false}]}
Only include real products with a product URL from the page. Do not invent anything.

PAGE:
$pageText''');
    return AiJson.asList(r)
        .map((m) {
          final title = AiJson.str(m['title']);
          final url = AiJson.str(m['url']);
          if (title == null || url == null) return null;
          return Offer(
            siteId: siteId,
            siteName: siteName,
            title: title,
            url: url,
            price: PriceParser.toDouble(m['price']),
            oldPrice: PriceParser.toDouble(m['old_price']),
            inStock: m['in_stock'] != false,
          );
        })
        .whereType<Offer>()
        .toList();
  }

  /// একসাথে অনেকগুলো অফার যাচাই — একই পণ্য ও ভ্যারিয়েন্ট কি না।
  Future<Map<int, (bool, String)>> verifyMatches(String query, List<Offer> offers) async {
    final list = [
      for (var i = 0; i < offers.length; i++) {'i': i, 'title': offers[i].title, 'price': offers[i].price}
    ];
    final r = await _json(_baseSystem, '''
The user wants exactly this product: "$query".
For each listing below, decide if it is the SAME product AND the same variant (same model, same storage/size/weight; not an accessory, not used/refurbished unless asked).
Return JSON: {"results": [{"i": index, "same": true/false, "reason": "very short reason in Bangla"}]}

LISTINGS:
${jsonEncode(list)}''');
    final out = <int, (bool, String)>{};
    for (final m in AiJson.asList(r)) {
      final i = (m['i'] as num?)?.toInt();
      if (i == null || i < 0 || i >= offers.length) continue;
      out[i] = (m['same'] == true, AiJson.str(m['reason']) ?? '');
    }
    return out;
  }

  /// বাংলায় সংক্ষিপ্ত পরামর্শ।
  Future<String> verdict(String query, List<Offer> offers, {required bool bangla}) async {
    final list = offers
        .take(12)
        .map((o) => {'site': o.siteName, 'title': o.title, 'price': o.price, 'in_stock': o.inStock})
        .toList();
    final r = await _json(_baseSystem, '''
Product searched: "$query". Offers found (sorted by price):
${jsonEncode(list)}

Write a short buying advice (3-5 lines) in ${bangla ? 'simple Bangla' : 'simple English'}: where it is cheapest, whether the cheapest looks official or unofficial/grey-market, and what to check before buying (warranty, delivery charge, seller). Do not invent prices.
Return JSON: {"verdict": "..."}''');
    return AiJson.str(AiJson.asMap(r)?['verdict']) ?? '';
  }

  /// Gemini গুগল সার্চ দিয়ে খোঁজা।
  Future<List<Offer>> deepSearch(String query) async {
    final r = await _json(_baseSystem, '''
Search the web for current prices of "$query" in Bangladeshi online shops (sites selling in BDT, e.g. .com.bd shops, Daraz, Star Tech, Ryans, Pickaboo and others).
Return JSON: {"items": [{"site": "shop name", "title": "product title", "price": number in BDT, "url": "direct product page url", "in_stock": true/false}]}
Max 15 items, only real shop pages you found. Prefer the exact variant.''', webSearch: true);
    return AiJson.asList(r)
        .map((m) {
          final url = AiJson.str(m['url']);
          final title = AiJson.str(m['title']);
          if (url == null || title == null) return null;
          final site = AiJson.str(m['site']) ?? Uri.tryParse(url)?.host ?? 'web';
          return Offer(
            siteId: 'ai:$site',
            siteName: site,
            title: title,
            url: url,
            price: PriceParser.toDouble(m['price']),
            inStock: m['in_stock'] != false,
            source: 'ai_deep',
          );
        })
        .whereType<Offer>()
        .toList();
  }

  /// নতুন সাইটের জন্য CSS selector প্রস্তাব।
  Future<Map<String, String>> proposeSelectors(String htmlSnippet, String query) async {
    final r = await _json(_baseSystem, '''
Below is raw HTML of a shop's search results page for "$query".
Propose CSS selectors to scrape the product list. Return JSON:
{"item": "selector of each product card", "title": "selector inside card for the title", "link": "selector inside card for the <a> with product url", "price": "selector inside card for current price", "oldPrice": "selector for old price or empty", "image": "selector for <img> or empty"}

HTML:
$htmlSnippet''');
    final m = AiJson.asMap(r) ?? {};
    return m.map((k, v) => MapEntry(k, v?.toString() ?? ''))..removeWhere((k, v) => v.isEmpty);
  }
}
