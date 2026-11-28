import 'dart:math';

import '../../models/offer.dart';
import '../../models/site_config.dart';
import '../net.dart';
import '../text_utils.dart';
import 'base_adapter.dart';

/// WooCommerce Store API (অনেক বাংলাদেশি WordPress শপে খোলা থাকে)।
class WooCommerceAdapter extends SiteAdapter {
  @override
  Future<List<Offer>> search(SiteConfig site, String query, AdapterContext ctx) async {
    final url = '${site.baseUrl}/wp-json/wc/store/v1/products?search=${SiteAdapter.enc(query)}&per_page=20';
    final data = await ctx.net.getJson(url);
    if (data is! List) throw NetException('WooCommerce API সাড়া দেয়নি');
    final out = <Offer>[];
    for (final p in data.whereType<Map>()) {
      final prices = p['prices'] is Map ? p['prices'] as Map : const {};
      final minor = int.tryParse('${prices['currency_minor_unit'] ?? 0}') ?? 0;
      final div = pow(10, minor).toDouble();
      double? conv(dynamic v) {
        final d = v == null ? null : double.tryParse(v.toString());
        if (d == null || d <= 0) return null;
        return d / div;
      }

      var price = conv(prices['price']);
      final regular = conv(prices['regular_price']);
      var isRange = false;
      final range = prices['price_range'];
      if (range is Map && range['min_amount'] != null) {
        price = conv(range['min_amount']) ?? price;
        isRange = conv(range['max_amount']) != price;
      }
      final cur = prices['currency_code']?.toString().toUpperCase();
      if (cur != null && cur.isNotEmpty && cur != 'BDT') continue;

      final images = p['images'];
      String? img;
      if (images is List && images.isNotEmpty && images.first is Map) {
        img = (images.first as Map)['thumbnail']?.toString() ?? (images.first as Map)['src']?.toString();
      }
      final name = TextUtils.stripTags((p['name'] ?? '').toString());
      final link = (p['permalink'] ?? '').toString();
      if (name.isEmpty || link.isEmpty) continue;
      out.add(Offer(
        siteId: site.id,
        siteName: site.name,
        title: name,
        url: link,
        price: price,
        oldPrice: (regular != null && price != null && regular > price) ? regular : null,
        isRange: isRange,
        inStock: p['is_in_stock'] != false && price != null,
        imageUrl: img,
      ));
    }
    return out;
  }
}
