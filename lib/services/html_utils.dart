import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../models/offer.dart';
import 'price_parser.dart';
import 'text_utils.dart';

/// JSON-LD / meta / হিউরিস্টিক দিয়ে HTML থেকে পণ্য ও দাম বের করা।
class HtmlUtils {
  static Document parse(String html) => html_parser.parse(html);

  /// সব JSON-LD অবজেক্ট (ফ্ল্যাট করে)।
  static List<Map<String, dynamic>> jsonLdObjects(Document doc) {
    final out = <Map<String, dynamic>>[];
    void walk(dynamic v) {
      if (v is Map) {
        final m = Map<String, dynamic>.from(v);
        out.add(m);
        for (final val in m.values) {
          if (val is Map || val is List) walk(val);
        }
      } else if (v is List) {
        for (final e in v) {
          walk(e);
        }
      }
    }

    for (final s in doc.querySelectorAll('script[type="application/ld+json"]')) {
      try {
        walk(jsonDecode(s.text.trim()));
      } catch (_) {}
    }
    return out;
  }

  static bool _isType(Map<String, dynamic> m, String type) {
    final t = m['@type'];
    if (t is String) return t.toLowerCase() == type.toLowerCase();
    if (t is List) return t.any((e) => e.toString().toLowerCase() == type.toLowerCase());
    return false;
  }

  static String? _imageOf(dynamic img) {
    if (img is String) return img;
    if (img is List && img.isNotEmpty) return _imageOf(img.first);
    if (img is Map) return img['url']?.toString();
    return null;
  }

  /// JSON-LD Product অবজেক্ট থেকে অফার।
  static Offer? offerFromProductLd(Map<String, dynamic> p, String pageUrl, String siteId, String siteName) {
    final name = p['name']?.toString();
    if (name == null || name.trim().isEmpty) return null;
    dynamic offers = p['offers'];
    if (offers is List && offers.isNotEmpty) offers = offers.first;
    double? price;
    bool inStock = true;
    if (offers is Map) {
      price = PriceParser.toDouble(offers['price'] ?? offers['lowPrice']);
      final cur = offers['priceCurrency']?.toString().toUpperCase();
      if (cur != null && cur.isNotEmpty && cur != 'BDT' && cur != 'TK' && cur != '৳') return null;
      final av = offers['availability']?.toString() ?? '';
      if (av.toLowerCase().contains('outofstock') || av.toLowerCase().contains('soldout')) {
        inStock = false;
      }
    }
    final url = (p['url']?.toString().isNotEmpty == true) ? TextUtils.absoluteUrl(pageUrl, p['url'].toString()) : pageUrl;
    return Offer(
      siteId: siteId,
      siteName: siteName,
      title: TextUtils.decodeEntities(name.trim()),
      url: url,
      price: (price != null && price > 0) ? price : null,
      inStock: inStock,
      imageUrl: _imageOf(p['image']),
    );
  }

  /// সার্চ পেজের JSON-LD থেকে অফার লিস্ট (Product / ItemList)।
  static List<Offer> offersFromJsonLd(Document doc, String pageUrl, String siteId, String siteName) {
    final out = <Offer>[];
    for (final m in jsonLdObjects(doc)) {
      if (_isType(m, 'Product')) {
        final o = offerFromProductLd(m, pageUrl, siteId, siteName);
        if (o != null && o.hasPrice) out.add(o);
      }
    }
    final seen = <String>{};
    return out.where((o) => seen.add('${o.url}|${o.title}')).toList();
  }

  static String? meta(Document doc, List<String> keys) {
    for (final k in keys) {
      final e = doc.querySelector('meta[property="$k"]') ??
          doc.querySelector('meta[name="$k"]') ??
          doc.querySelector('meta[itemprop="$k"]');
      final c = e?.attributes['content'];
      if (c != null && c.trim().isNotEmpty) return c.trim();
    }
    return null;
  }

  static String? attrOrText(Element? e, {String? attr}) {
    if (e == null) return null;
    if (attr != null) return e.attributes[attr];
    return e.text.trim();
  }

  static String? imageOfElement(Element? img, String base) {
    if (img == null) return null;
    final src = img.attributes['data-src'] ??
        img.attributes['data-lazy-src'] ??
        img.attributes['data-original'] ??
        img.attributes['src'];
    if (src == null || src.startsWith('data:')) return null;
    return TextUtils.absoluteUrl(base, src);
  }

  static final _pricePattern =
      RegExp(r'(৳|tk\.?|bdt|টাকা)\s*[\d০-৯][\d০-৯,]*(\.\d+)?|[\d০-৯][\d০-৯,]*(\.\d+)?\s*(৳|tk|bdt|টাকা)',
          caseSensitive: false);

  /// AI ছাড়া হিউরিস্টিক: যে লিংকের কাছাকাছি দাম লেখা আছে, সেগুলো অফার ধরা।
  static List<Offer> heuristicOffers(Document doc, String base, String siteId, String siteName) {
    final out = <Offer>[];
    final seen = <String>{};
    final host = TextUtils.hostOf(base);
    for (final a in doc.querySelectorAll('a[href]')) {
      final href = a.attributes['href'] ?? '';
      if (href.startsWith('#') || href.startsWith('javascript')) continue;
      final abs = TextUtils.absoluteUrl(base, href);
      if (TextUtils.hostOf(abs) != host) continue;
      var title = a.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (title.length < 8) title = (a.attributes['title'] ?? '').trim();
      if (title.length < 8 || title.length > 200) continue;
      Element? box = a.parent;
      String? priceText;
      for (var i = 0; i < 4 && box != null; i++) {
        final txt = box.text;
        if (txt.length > 1500) break;
        final m = _pricePattern.firstMatch(txt);
        if (m != null) {
          priceText = m.group(0);
          break;
        }
        box = box.parent;
      }
      if (priceText == null) continue;
      final price = PriceParser.parse(priceText).value;
      if (price == null || price < 10) continue;
      if (!seen.add(abs)) continue;
      out.add(Offer(
        siteId: siteId,
        siteName: siteName,
        title: title,
        url: abs,
        price: price,
        inStock: !PriceParser.looksOutOfStock(box?.text),
        imageUrl: imageOfElement(box?.querySelector('img'), base),
      ));
      if (out.length >= 30) break;
    }
    return out;
  }

  /// AI-কে পাঠানোর জন্য পেজকে ছোট "markdown-এর মতো" টেক্সটে রূপান্তর।
  static String toCompactText(Document doc, String base, {int maxChars = 12000}) {
    for (final sel in ['script', 'style', 'noscript', 'svg', 'iframe', 'footer', 'nav', 'header']) {
      for (final e in doc.querySelectorAll(sel)) {
        e.remove();
      }
    }
    final b = StringBuffer();
    const blocks = {'div', 'p', 'li', 'tr', 'section', 'article', 'h1', 'h2', 'h3', 'h4', 'br', 'ul'};
    void walk(Node n) {
      if (b.length > maxChars) return;
      if (n is Text) {
        final t = n.text.replaceAll(RegExp(r'\s+'), ' ');
        if (t.trim().isNotEmpty) b.write(t);
      } else if (n is Element) {
        if (n.localName == 'a') {
          final href = n.attributes['href'];
          final t = n.text.trim().replaceAll(RegExp(r'\s+'), ' ');
          if (href != null && t.isNotEmpty && !href.startsWith('#')) {
            b.write(' [$t](${TextUtils.absoluteUrl(base, href)}) ');
            return;
          }
        }
        if (blocks.contains(n.localName)) b.write('\n');
        for (final c in n.nodes) {
          walk(c);
        }
      }
    }

    final body = doc.body;
    if (body != null) walk(body);
    var s = b.toString().replaceAll(RegExp(r'\n\s*\n+'), '\n').trim();
    if (s.length > maxChars) s = s.substring(0, maxChars);
    return s;
  }
}
