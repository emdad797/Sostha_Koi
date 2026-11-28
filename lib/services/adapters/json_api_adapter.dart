import '../../models/offer.dart';
import '../../models/site_config.dart';
import '../net.dart';
import '../price_parser.dart';
import '../text_utils.dart';
import 'base_adapter.dart';

/// যেকোনো JSON সার্চ API — jsonMap দিয়ে ফিল্ড ম্যাপ করা হয়।
/// jsonMap কী: itemsPath, title, price, oldPrice, url, urlPrefix, image, inStock
class JsonApiAdapter extends SiteAdapter {
  static dynamic path(dynamic root, String? p) {
    if (p == null || p.isEmpty) return root;
    dynamic cur = root;
    for (final part in p.split('.')) {
      if (cur == null) return null;
      final idx = int.tryParse(part);
      if (idx != null && cur is List) {
        cur = idx < cur.length ? cur[idx] : null;
      } else if (cur is Map) {
        cur = cur[part];
      } else {
        return null;
      }
    }
    return cur;
  }

  @override
  Future<List<Offer>> search(SiteConfig site, String query, AdapterContext ctx) async {
    final tpl = site.searchUrl;
    if (tpl == null || !tpl.contains('{q}')) throw NetException('searchUrl-এ {q} নেই');
    final data = await ctx.net.getJson(tpl.replaceAll('{q}', SiteAdapter.enc(query)));
    final m = site.jsonMap;
    final items = path(data, m['itemsPath']);
    if (items is! List) throw NetException('itemsPath-এ লিস্ট পাওয়া যায়নি');
    final out = <Offer>[];
    for (final it in items) {
      final title = path(it, m['title'] ?? 'name')?.toString().trim() ?? '';
      var url = path(it, m['url'] ?? 'url')?.toString() ?? '';
      if (title.isEmpty || url.isEmpty) continue;
      final prefix = m['urlPrefix'];
      if (prefix != null && !url.startsWith('http')) url = '$prefix$url';
      url = TextUtils.absoluteUrl(site.baseUrl, url);
      final price = PriceParser.toDouble(path(it, m['price'] ?? 'price'));
      final old = PriceParser.toDouble(path(it, m['oldPrice']));
      final stock = path(it, m['inStock']);
      final img = path(it, m['image'])?.toString();
      out.add(Offer(
        siteId: site.id,
        siteName: site.name,
        title: TextUtils.decodeEntities(title),
        url: url,
        price: price,
        oldPrice: (old != null && price != null && old > price) ? old : null,
        inStock: stock != false && stock != 0 && stock != 'false',
        imageUrl: img == null ? null : TextUtils.absoluteUrl(site.baseUrl, img),
      ));
    }
    return out;
  }
}
