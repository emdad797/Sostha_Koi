import '../../models/offer.dart';
import '../../models/site_config.dart';
import '../html_utils.dart';
import '../net.dart';
import 'base_adapter.dart';

/// অজানা সাইট: সার্চ পেজ খুলে JSON-LD → হিউরিস্টিক → AI দিয়ে দাম বের করা।
class GenericAdapter extends SiteAdapter {
  static List<String> candidateUrls(SiteConfig site, String query) {
    final q = SiteAdapter.enc(query);
    if (site.searchUrl != null && site.searchUrl!.contains('{q}')) {
      return [site.searchUrl!.replaceAll('{q}', q)];
    }
    return [
      '${site.baseUrl}/?s=$q&post_type=product',
      '${site.baseUrl}/search?q=$q',
    ];
  }

  @override
  Future<List<Offer>> search(SiteConfig site, String query, AdapterContext ctx) async {
    Object? lastError;
    for (final url in candidateUrls(site, query)) {
      try {
        final html = await ctx.net.getText(url);
        final doc = HtmlUtils.parse(html);
        var items = HtmlUtils.offersFromJsonLd(doc, url, site.id, site.name);
        if (items.isEmpty) items = HtmlUtils.heuristicOffers(doc, site.baseUrl, site.id, site.name);
        if (items.isEmpty && ctx.ai != null && ctx.aiHtmlFallback) {
          final text = HtmlUtils.toCompactText(HtmlUtils.parse(html), site.baseUrl);
          if (text.length > 200) {
            items = await ctx.ai!.extractOffersFromPage(text, query, site.id, site.name);
          }
        }
        if (items.isNotEmpty) return items;
      } catch (e) {
        lastError = e;
      }
    }
    if (lastError != null) throw lastError;
    return [];
  }
}

/// নতুন সাইটের প্ল্যাটফর্ম চেনা।
class AutoDetector {
  static Future<String> detect(String base, Net net) async {
    final results = await Future.wait([
      _probeWoo(base, net),
      _probeShopify(base, net),
      _probeOpenCart(base, net),
    ]);
    if (results[0]) return 'woocommerce';
    if (results[1]) return 'shopify';
    if (results[2]) return 'opencart';
    return 'generic';
  }

  static Future<bool> _probeWoo(String b, Net n) async {
    try {
      final d = await n.getJson('$b/wp-json/wc/store/v1/products?per_page=1', timeout: const Duration(seconds: 7));
      return d is List;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _probeShopify(String b, Net n) async {
    try {
      final d = await n.getJson('$b/products.json?limit=1', timeout: const Duration(seconds: 7));
      return d is Map && d['products'] is List;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _probeOpenCart(String b, Net n) async {
    try {
      final html = await n.getText('$b/index.php?route=product/search&search=a',
          timeout: const Duration(seconds: 7));
      return html.contains('product-thumb') || html.contains('route=product/product');
    } catch (_) {
      return false;
    }
  }
}
