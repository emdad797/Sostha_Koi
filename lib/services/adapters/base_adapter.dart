import 'package:html/dom.dart';

import '../../models/offer.dart';
import '../../models/site_config.dart';
import '../ai/ai_tasks.dart';
import '../html_utils.dart';
import '../net.dart';
import '../price_parser.dart';
import '../text_utils.dart';
import 'daraz_adapter.dart';
import 'generic_adapter.dart';
import 'html_selectors_adapter.dart';
import 'json_api_adapter.dart';
import 'opencart_adapter.dart';
import 'shopify_adapter.dart';
import 'woocommerce_adapter.dart';

class AdapterContext {
  final Net net;
  final AiTasks? ai;
  final bool aiHtmlFallback;

  AdapterContext({required this.net, this.ai, this.aiHtmlFallback = true});
}

class BlockedException implements Exception {
  final String message;
  BlockedException(this.message);
  @override
  String toString() => message;
}

abstract class SiteAdapter {
  Future<List<Offer>> search(SiteConfig site, String query, AdapterContext ctx);

  static String enc(String q) => Uri.encodeQueryComponent(q);

  static SiteAdapter forType(String type) {
    switch (type) {
      case 'woocommerce':
        return WooCommerceAdapter();
      case 'shopify':
        return ShopifyAdapter();
      case 'opencart':
        return OpenCartAdapter();
      case 'html_selectors':
        return HtmlSelectorsAdapter();
      case 'daraz':
        return DarazAdapter();
      case 'json_api':
        return JsonApiAdapter();
      default:
        return GenericAdapter();
    }
  }
}

/// CSS selector দিয়ে প্রোডাক্ট কার্ড পার্স করা (opencart ও html_selectors দুটোই ব্যবহার করে)।
class HtmlListParser {
  static List<Offer> parse(Document doc, Map<String, String> sel, SiteConfig site) {
    final itemSel = sel['item'];
    if (itemSel == null || itemSel.isEmpty) return [];
    final out = <Offer>[];
    final seen = <String>{};
    for (final item in doc.querySelectorAll(itemSel)) {
      Element? titleEl = _q(item, sel['title']);
      final linkEl = _q(item, sel['link']) ??
          (titleEl?.localName == 'a' ? titleEl : titleEl?.querySelector('a')) ??
          item.querySelector('a[href]');
      titleEl ??= linkEl;
      var title = titleEl?.text.trim().replaceAll(RegExp(r'\s+'), ' ') ?? '';
      if (title.isEmpty) title = linkEl?.attributes['title']?.trim() ?? '';
      final href = linkEl?.attributes['href'];
      if (title.isEmpty || href == null || href.isEmpty) continue;
      final url = TextUtils.absoluteUrl(site.baseUrl, href);
      if (!seen.add(url)) continue;

      final priceEl = _q(item, sel['price']);
      final oldEl = _q(item, sel['oldPrice']);
      var priceText = priceEl?.text;
      String? oldText = oldEl?.text;
      // কিছু সাইটে .price এর ভেতরে নতুন ও পুরনো দুটো দাম থাকে
      if (priceEl != null && oldEl == null) {
        final del = priceEl.querySelector('del, .price-old, s, strike');
        final ins = priceEl.querySelector('ins, .price-new');
        if (ins != null) priceText = ins.text;
        if (del != null) oldText = del.text;
      }
      final p = PriceParser.parse(priceText);
      final old = PriceParser.parse(oldText).value;
      final stockSel = sel['outOfStock'];
      final outOfStock = (stockSel != null && stockSel.isNotEmpty && item.querySelector(stockSel) != null) ||
          PriceParser.looksOutOfStock(item.text);

      out.add(Offer(
        siteId: site.id,
        siteName: site.name,
        title: title,
        url: url,
        price: p.value,
        oldPrice: (old != null && p.value != null && old > p.value!) ? old : null,
        isRange: p.isRange,
        inStock: !outOfStock && p.value != null,
        imageUrl: HtmlUtils.imageOfElement(_q(item, sel['image']) ?? item.querySelector('img'), site.baseUrl),
      ));
      if (out.length >= 30) break;
    }
    return out;
  }

  static Element? _q(Element root, String? sel) {
    if (sel == null || sel.trim().isEmpty) return null;
    try {
      return root.querySelector(sel);
    } catch (_) {
      return null;
    }
  }
}
