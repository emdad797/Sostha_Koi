import '../../models/offer.dart';
import '../../models/site_config.dart';
import '../html_utils.dart';
import '../net.dart';
import 'base_adapter.dart';

/// sites.json-এ দেওয়া searchUrl ও CSS selector দিয়ে পার্স।
class HtmlSelectorsAdapter extends SiteAdapter {
  @override
  Future<List<Offer>> search(SiteConfig site, String query, AdapterContext ctx) async {
    final tpl = site.searchUrl;
    if (tpl == null || !tpl.contains('{q}')) throw NetException('searchUrl-এ {q} নেই');
    final html = await ctx.net.getText(tpl.replaceAll('{q}', SiteAdapter.enc(query)));
    final doc = HtmlUtils.parse(html);
    var items = HtmlListParser.parse(doc, site.selectors, site);
    if (items.isEmpty) items = HtmlUtils.offersFromJsonLd(doc, site.baseUrl, site.id, site.name);
    if (items.isEmpty) items = HtmlUtils.heuristicOffers(doc, site.baseUrl, site.id, site.name);
    return items;
  }
}
