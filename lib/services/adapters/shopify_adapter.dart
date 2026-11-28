import '../../models/offer.dart';
import '../../models/site_config.dart';
import '../net.dart';
import '../price_parser.dart';
import '../text_utils.dart';
import 'base_adapter.dart';

/// Shopify স্টোরের predictive search JSON।
class ShopifyAdapter extends SiteAdapter {
  @override
  Future<List<Offer>> search(SiteConfig site, String query, AdapterContext ctx) async {
    final url = '${site.baseUrl}/search/suggest.json?q=${SiteAdapter.enc(query)}'
        '&resources%5Btype%5D=product&resources%5Blimit%5D=10';
    final data = await ctx.net.getJson(url);
    final products = data is Map ? (data['resources']?['results']?['products']) : null;
    if (products is! List) throw NetException('Shopify সার্চ সাড়া দেয়নি');
    final out = <Offer>[];
    for (final p in products.whereType<Map>()) {
      final title = (p['title'] ?? '').toString().trim();
      final href = (p['url'] ?? '').toString();
      if (title.isEmpty || href.isEmpty) continue;
      final price = PriceParser.toDouble(p['price'] ?? p['price_min']);
      final old = PriceParser.toDouble(p['compare_at_price_max'] ?? p['compare_at_price_min']);
      String? img;
      final image = p['image'] ?? p['featured_image'];
      if (image is String) img = image;
      if (image is Map) img = image['url']?.toString();
      out.add(Offer(
        siteId: site.id,
        siteName: site.name,
        title: TextUtils.decodeEntities(title),
        url: TextUtils.absoluteUrl(site.baseUrl, href.split('?').first),
        price: (price != null && price > 0) ? price : null,
        oldPrice: (old != null && price != null && old > price) ? old : null,
        inStock: p['available'] != false,
        imageUrl: img == null ? null : TextUtils.absoluteUrl(site.baseUrl, img),
      ));
    }
    return out;
  }
}
