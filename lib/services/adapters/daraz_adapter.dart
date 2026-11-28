import 'dart:convert';

import '../../models/offer.dart';
import '../../models/site_config.dart';
import '../price_parser.dart';
import '../text_utils.dart';
import 'base_adapter.dart';

/// Daraz-এর catalog ajax JSON (best effort — মাঝে মাঝে captcha দেয়)।
class DarazAdapter extends SiteAdapter {
  @override
  Future<List<Offer>> search(SiteConfig site, String query, AdapterContext ctx) async {
    final url = 'https://www.daraz.com.bd/catalog/?ajax=true&q=${SiteAdapter.enc(query)}';
    final body = (await ctx.net.getText(url, headers: {
      'Accept': 'application/json, text/plain, */*',
      'Referer': 'https://www.daraz.com.bd/',
    }))
        .trim();
    if (!body.startsWith('{')) {
      throw BlockedException('Daraz অনুরোধ আটকে দিয়েছে (captcha) — ওয়েব সার্চ দিয়ে চেষ্টা হবে');
    }
    final dynamic j;
    try {
      j = jsonDecode(body);
    } catch (_) {
      throw BlockedException('Daraz JSON পড়া যায়নি');
    }
    final items = j['mods']?['listItems'];
    if (items is! List) {
      if (body.contains('captcha') || body.contains('x5sec')) {
        throw BlockedException('Daraz captcha দিয়েছে');
      }
      return [];
    }
    final out = <Offer>[];
    for (final it in items.whereType<Map>()) {
      final name = (it['name'] ?? '').toString().trim();
      var link = (it['itemUrl'] ?? it['productUrl'] ?? '').toString();
      if (name.isEmpty || link.isEmpty) continue;
      if (link.startsWith('//')) link = 'https:$link';
      link = TextUtils.absoluteUrl('https://www.daraz.com.bd', link.split('?').first);
      final price = PriceParser.toDouble(it['price']);
      final old = PriceParser.toDouble(it['originalPrice']);
      out.add(Offer(
        siteId: site.id,
        siteName: site.name,
        title: TextUtils.decodeEntities(name),
        url: link,
        price: price,
        oldPrice: (old != null && price != null && old > price) ? old : null,
        inStock: it['inStock'] != false,
        imageUrl: it['image']?.toString(),
      ));
    }
    return out;
  }
}
