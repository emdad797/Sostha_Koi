import '../../models/offer.dart';
import '../../models/site_config.dart';
import '../html_utils.dart';
import 'base_adapter.dart';

/// OpenCart শপ (বাংলাদেশের অনেক কম্পিউটার/গ্যাজেট শপ)।
class OpenCartAdapter extends SiteAdapter {
  static const defaultSelectors = {
    'item': '.product-thumb, .product-layout, .product-grid-item, .p-item',
    'title': '.caption h4 a, .name a, h4 a, .product-name a, .p-item-name a',
    'link': '.caption h4 a, .name a, h4 a, .product-name a, .p-item-name a',
    'price': '.price-new, .price, .p-item-price',
    'oldPrice': '.price-old',
    'image': 'img',
  };

  @override
  Future<List<Offer>> search(SiteConfig site, String query, AdapterContext ctx) async {
    final url = site.searchUrl != null && site.searchUrl!.contains('{q}')
        ? site.searchUrl!.replaceAll('{q}', SiteAdapter.enc(query))
        : '${site.baseUrl}/index.php?route=product/search&search=${SiteAdapter.enc(query)}';
    final html = await ctx.net.getText(url);
    final doc = HtmlUtils.parse(html);
    final sel = site.selectors.isNotEmpty ? site.selectors : defaultSelectors;
    final items = HtmlListParser.parse(doc, sel, site);
    if (items.isNotEmpty) return items;
    return HtmlUtils.heuristicOffers(doc, site.baseUrl, site.id, site.name);
  }
}
