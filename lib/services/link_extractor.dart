import 'ai/ai_json.dart';
import 'ai/ai_tasks.dart';
import 'html_utils.dart';
import 'net.dart';
import 'price_parser.dart';
import 'text_utils.dart';

class ProductInfo {
  String? title;
  String? brand;
  String? model;
  String? variant;
  String? image;
  String? siteName;
  String url;
  double? price;
  bool? inStock;
  bool aiUsed = false;
  bool fromSlugOnly = false;

  ProductInfo({required this.url});
}

/// একটি পণ্যের লিংক থেকে নাম, দাম, ছবি বের করা।
class LinkExtractor {
  static Future<ProductInfo> extract(String url, Net net, {AiTasks? ai, bool aiFallback = true}) async {
    final info = ProductInfo(url: url);
    info.siteName = TextUtils.hostOf(url);
    String? html;
    try {
      html = await net.getText(url);
    } catch (_) {
      html = null;
    }

    if (html != null) {
      final doc = HtmlUtils.parse(html);
      for (final m in HtmlUtils.jsonLdObjects(doc)) {
        final t = m['@type'];
        final isProduct = t == 'Product' || (t is List && t.contains('Product'));
        if (!isProduct) continue;
        final o = HtmlUtils.offerFromProductLd(m, url, '', '');
        if (o != null) {
          info.title ??= o.title;
          info.price ??= o.price;
          info.image ??= o.imageUrl;
          info.inStock ??= o.inStock;
          final b = m['brand'];
          info.brand ??= b is Map ? AiJson.str(b['name']) : AiJson.str(b);
          break;
        }
      }
      info.title ??= HtmlUtils.meta(doc, ['og:title', 'twitter:title']) ?? doc.querySelector('h1')?.text.trim();
      if (info.title == null || info.title!.isEmpty) {
        final t = doc.querySelector('title')?.text.trim();
        if (t != null && t.isNotEmpty) info.title = t.split(RegExp(r'\s[|\-–]\s')).first.trim();
      }
      info.image ??= HtmlUtils.meta(doc, ['og:image', 'twitter:image']);
      info.siteName = HtmlUtils.meta(doc, ['og:site_name']) ?? info.siteName;
      info.price ??= PriceParser.toDouble(
          HtmlUtils.meta(doc, ['product:price:amount', 'og:price:amount', 'price']));
      if (info.price == null) {
        final el = doc.querySelector('[itemprop="price"]');
        info.price = PriceParser.toDouble(el?.attributes['content'] ?? el?.text);
      }

      if ((info.title == null || info.price == null) && ai != null && aiFallback) {
        try {
          final text = HtmlUtils.toCompactText(HtmlUtils.parse(html), url, maxChars: 8000);
          if (text.length > 100) {
            final r = await ai.extractProductFromPage(text, url);
            info.title ??= AiJson.str(r['title']);
            info.brand ??= AiJson.str(r['brand']);
            info.model = AiJson.str(r['model']);
            info.variant = AiJson.str(r['variant']);
            info.price ??= PriceParser.toDouble(r['price']);
            if (r['in_stock'] is bool) info.inStock ??= r['in_stock'] as bool;
            info.aiUsed = true;
          }
        } catch (_) {}
      }
    }

    if (info.title == null || info.title!.trim().isEmpty) {
      info.title = TextUtils.titleFromUrlSlug(url);
      info.fromSlugOnly = info.title != null;
    }
    if (info.title != null) {
      info.title = TextUtils.decodeEntities(info.title!).replaceAll(RegExp(r'\s+'), ' ').trim();
    }
    return info;
  }
}
