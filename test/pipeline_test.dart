import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sosta_koi/models/offer.dart';
import 'package:sosta_koi/models/product_query.dart';
import 'package:sosta_koi/models/site_config.dart';
import 'package:sosta_koi/services/ai/ai_service.dart';
import 'package:sosta_koi/services/ai/ai_tasks.dart';
import 'package:sosta_koi/services/net.dart';
import 'package:sosta_koi/services/search_orchestrator.dart';
import 'package:sosta_koi/services/site_registry.dart';
import 'package:sosta_koi/services/storage.dart';

/// নকল দোকান — আসল সাইটের মতো রেসপন্স দেয়।
http.Response _route(http.Request req) {
  final u = req.url.toString();
  http.Response json(Object o) => http.Response.bytes(utf8.encode(jsonEncode(o)), 200,
      headers: {'content-type': 'application/json; charset=utf-8'});
  http.Response html(String s) =>
      http.Response.bytes(utf8.encode(s), 200, headers: {'content-type': 'text/html; charset=utf-8'});

  // WooCommerce (minor unit = 2)
  if (u.startsWith('https://woo.test/wp-json/wc/store/v1/products')) {
    return json([
      {
        'name': 'Xiaomi Redmi Note 14 8GB/256GB &#8211; Black',
        'permalink': 'https://woo.test/p/redmi-note-14',
        'is_in_stock': true,
        'prices': {'price': '2450000', 'regular_price': '2600000', 'currency_code': 'BDT', 'currency_minor_unit': 2},
        'images': [
          {'src': 'https://woo.test/a.jpg'}
        ]
      },
      {
        'name': 'Redmi Note 14 Silicone Back Cover',
        'permalink': 'https://woo.test/p/cover',
        'is_in_stock': true,
        'prices': {'price': '35000', 'currency_code': 'BDT', 'currency_minor_unit': 2},
      },
    ]);
  }
  // Auto-detect হয়ে WooCommerce
  if (u.startsWith('https://auto.test/wp-json/wc/store/v1/products')) {
    if (u.contains('search=')) {
      return json([
        {
          'name': 'Redmi Note 14 (8/256GB)',
          'permalink': 'https://auto.test/p/rn14',
          'is_in_stock': true,
          'prices': {'price': '23900', 'currency_code': 'BDT', 'currency_minor_unit': 0},
        }
      ]);
    }
    return json([{}]);
  }
  // Shopify
  if (u.startsWith('https://shop.test/search/suggest.json')) {
    return json({
      'resources': {
        'results': {
          'products': [
            {'title': 'Redmi Note 14 8/256 Official', 'url': '/products/rn14?variant=1', 'price': '24,999.00', 'available': true},
            {'title': 'Redmi Note 14 Pro 8/256', 'url': '/products/rn14pro', 'price': '32000', 'available': true},
          ]
        }
      }
    });
  }
  // Star Tech ধাঁচের HTML
  if (u.startsWith('https://st.test/product/search')) {
    return html('''
<html><body>
<div class="p-item"><div class="p-item-img"><img src="/i/1.jpg"></div>
  <h4 class="p-item-name"><a href="https://st.test/xiaomi-redmi-note-14">Xiaomi Redmi Note 14 (8/256GB)</a></h4>
  <div class="p-item-price"><span class="price-new">২৪,৫০০৳</span> <span class="price-old">২৬,০০০৳</span></div></div>
<div class="p-item">
  <h4 class="p-item-name"><a href="https://st.test/xiaomi-redmi-note-14-128">Xiaomi Redmi Note 14 (8/128GB)</a></h4>
  <div class="p-item-price"><span>21,999৳</span></div></div>
<div class="p-item">
  <h4 class="p-item-name"><a href="https://st.test/xiaomi-redmi-note-14-up">Xiaomi Redmi Note 14 8/256</a></h4>
  <div class="p-item-price"><span>Out Of Stock</span></div></div>
</body></html>''');
  }
  // Daraz
  if (u.startsWith('https://www.daraz.com.bd/catalog/')) {
    return json({
      'mods': {
        'listItems': [
          {'name': 'Redmi Note 14 8GB 256GB', 'price': '23500', 'originalPrice': '27000', 'itemUrl': '//www.daraz.com.bd/products/rn14-i1.html', 'inStock': true},
          {'name': 'Redmi Note 14 8/256 - Used', 'price': '15000', 'itemUrl': '//www.daraz.com.bd/products/used-i2.html'},
          {'name': 'Redmi Note 14 8/256 super cheap', 'price': '9000', 'itemUrl': '//www.daraz.com.bd/products/cheap-i3.html'},
        ]
      }
    });
  }
  // JSON-LD সাইট (generic)
  if (u.startsWith('https://ld.test/search')) {
    return html('''<html><head><script type="application/ld+json">
{"@context":"https://schema.org","@type":"ItemList","itemListElement":[
 {"@type":"ListItem","item":{"@type":"Product","name":"Redmi Note 14 8GB+256GB","url":"https://ld.test/p/1",
  "offers":{"@type":"Offer","price":"24200","priceCurrency":"BDT","availability":"https://schema.org/InStock"}}}]}
</script></head><body></body></html>''');
  }
  if (u.startsWith('https://ld.test/product/redmi')) {
    return html('''<html><head><meta property="og:site_name" content="LD Shop">
<script type="application/ld+json">{"@type":"Product","name":"Redmi Note 14 8/256","brand":{"name":"Xiaomi"},
"offers":{"price":26000,"priceCurrency":"BDT"}}</script></head><body><h1>x</h1></body></html>''');
  }
  if (u.startsWith('https://blocked.test')) return http.Response('denied', 403);
  return http.Response('not found', 404);
}

class FakeAi extends AiService {
  @override
  String get providerName => 'fake';

  @override
  Future<String> complete({
    required String system,
    required String user,
    Uint8List? image,
    String imageMime = 'image/jpeg',
    bool json = true,
    bool webSearch = false,
  }) async {
    if (user.contains('canonical_name')) {
      return '```json\n{"canonical_name":"Xiaomi Redmi Note 14 8GB/256GB","brand":"Xiaomi","category":"electronics",'
          '"must_have_tokens":["note","14"],"exclude_tokens":["cover"],"search_queries":["Redmi Note 14 8/256"]}\n```';
    }
    if (user.contains('LISTINGS')) {
      final listJson = user.substring(user.indexOf('LISTINGS:') + 9).trim();
      final list = jsonDecode(listJson) as List;
      return jsonEncode({
        'results': [
          for (final m in list) {'i': m['i'], 'same': !(m['title'] as String).contains('128'), 'reason': 'ok'}
        ]
      });
    }
    if (user.contains('buying advice')) return '{"verdict":"সবচেয়ে কম দাম auto.test-এ।"}';
    return '{}';
  }

  @override
  Future<List<String>> listModels() async => ['fake-1'];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    SearchOrchestrator.clearCache();
  });

  List<SiteConfig> sites() => [
        const SiteConfig(id: 'woo', name: 'Woo Shop', baseUrl: 'https://woo.test', adapter: 'woocommerce', categories: ['electronics']),
        const SiteConfig(id: 'auto', name: 'Auto Shop', baseUrl: 'https://auto.test', adapter: 'auto', categories: ['general']),
        const SiteConfig(id: 'shop', name: 'Shopify Shop', baseUrl: 'https://shop.test', adapter: 'shopify', categories: ['electronics']),
        const SiteConfig(
          id: 'st',
          name: 'ST',
          baseUrl: 'https://st.test',
          adapter: 'html_selectors',
          searchUrl: 'https://st.test/product/search?search={q}',
          selectors: {
            'item': '.p-item',
            'title': '.p-item-name a',
            'link': '.p-item-name a',
            'price': '.p-item-price .price-new, .p-item-price span',
            'oldPrice': '.p-item-price .price-old',
          },
          categories: ['electronics'],
        ),
        const SiteConfig(id: 'daraz', name: 'Daraz', baseUrl: 'https://www.daraz.com.bd', adapter: 'daraz'),
        const SiteConfig(id: 'ld', name: 'LD', baseUrl: 'https://ld.test', adapter: 'generic', categories: ['electronics']),
        const SiteConfig(id: 'blk', name: 'Blocked', baseUrl: 'https://blocked.test', adapter: 'woocommerce', categories: ['electronics']),
        const SiteConfig(id: 'grocer', name: 'Grocer', baseUrl: 'https://grocer.test', adapter: 'woocommerce', categories: ['grocery']),
      ];

  Future<(SiteRegistry, Net)> setup() async {
    final reg = SiteRegistry();
    reg.setSitesForTest(sites());
    final net = Net(client: MockClient((r) async => _route(r)));
    return (reg, net);
  }

  test('quick search without AI finds the cheapest exact in-stock offer', () async {
    final (reg, net) = await setup();
    final orch = SearchOrchestrator(registry: reg, net: net);
    var updates = 0;
    final p = await orch.run(
      ProductQuery(inputType: 'text', rawText: 'Redmi Note 14 8/256'),
      const SearchConfig(deep: false),
      (_) => updates++,
    );

    expect(p.finished, true);
    expect(updates, greaterThan(3));
    // grocery সাইট বাদ পড়েছে (ক্যাটাগরি electronics)
    expect(p.total, 7);
    expect(p.errors.containsKey('Blocked'), true);
    expect(p.errors.containsKey('Grocer'), false);

    Offer byUrl(String url) => p.offers.firstWhere((o) => o.url == url);
    // WooCommerce minor unit: 2450000/100
    expect(byUrl('https://woo.test/p/redmi-note-14').price, 24500);
    expect(byUrl('https://woo.test/p/redmi-note-14').oldPrice, 26000);
    expect(byUrl('https://woo.test/p/redmi-note-14').title.contains('–'), true);
    expect(byUrl('https://woo.test/p/cover').group, MatchGroup.irrelevant);
    // Shopify relative URL + query stripped
    expect(byUrl('https://shop.test/products/rn14').price, 24999);
    expect(byUrl('https://shop.test/products/rn14pro').group, isNot(MatchGroup.exact));
    // HTML: বাংলা সংখ্যা
    expect(byUrl('https://st.test/xiaomi-redmi-note-14').price, 24500);
    expect(byUrl('https://st.test/xiaomi-redmi-note-14').oldPrice, 26000);
    expect(byUrl('https://st.test/xiaomi-redmi-note-14-128').group, isNot(MatchGroup.exact));
    expect(byUrl('https://st.test/xiaomi-redmi-note-14-up').inStock, false);
    // Daraz
    expect(byUrl('https://www.daraz.com.bd/products/rn14-i1.html').price, 23500);
    expect(byUrl('https://www.daraz.com.bd/products/used-i2.html').group, isNot(MatchGroup.exact));
    expect(byUrl('https://www.daraz.com.bd/products/cheap-i3.html').suspicious, true);
    // JSON-LD
    expect(byUrl('https://ld.test/p/1').price, 24200);
    // auto → woocommerce
    expect(byUrl('https://auto.test/p/rn14').price, 23900);
    expect(reg.all.firstWhere((s) => s.id == 'auto').adapter, 'woocommerce');

    // সবচেয়ে কম: Daraz 23500 (9000-এরটা সন্দেহজনক তাই বাদ)
    expect(p.cheapest?.url, 'https://www.daraz.com.bd/products/rn14-i1.html');
    expect(p.secondCheapest?.price, 23900);
    expect(p.median, isNotNull);
    expect(reg.health('blk').consecutiveFailures, 1);
    expect(reg.health('woo').successes, 1);
  });

  test('budget filter changes cheapest', () async {
    final (reg, net) = await setup();
    final orch = SearchOrchestrator(registry: reg, net: net);
    final q = ProductQuery(inputType: 'text', rawText: 'Redmi Note 14 8/256', minBudget: 24000);
    final p = await orch.run(q, const SearchConfig(deep: false), (_) {});
    expect(p.cheapest?.price, 24200);
  });

  test('link input extracts reference product and compares', () async {
    final (reg, net) = await setup();
    final orch = SearchOrchestrator(registry: reg, net: net);
    final q = ProductQuery(inputType: 'link', sourceUrl: 'https://ld.test/product/redmi');
    final p = await orch.run(q, const SearchConfig(deep: false), (_) {});
    expect(q.rawText, 'Redmi Note 14 8/256');
    expect(q.referencePrice, 26000);
    expect(q.brand, 'Xiaomi');
    expect(p.offers.any((o) => o.source == 'reference'), true);
    expect(p.cheapest!.price! < 26000, true);
  });

  test('AI pipeline: understand + verify + verdict', () async {
    final (reg, net) = await setup();
    final orch = SearchOrchestrator(registry: reg, net: net);
    final q = ProductQuery(inputType: 'text', rawText: 'রেডমি নোট ১৪ ৮/২৫৬');
    final p = await orch.run(q, SearchConfig(deep: false, ai: AiTasks(FakeAi())), (_) {});
    expect(q.primaryQuery, 'Redmi Note 14 8/256');
    expect(q.category, 'electronics');
    expect(p.aiUsed, true);
    expect(p.verdict, isNotNull);
    expect(p.offers.where((o) => o.aiVerified).isNotEmpty, true);
    expect(p.cheapest, isNotNull);
    expect(p.errors.keys.where((k) => k.startsWith('AI')), isEmpty);
  });

  test('cache returns same result within 30 min', () async {
    final (reg, net) = await setup();
    final orch = SearchOrchestrator(registry: reg, net: net);
    final a = await orch.run(ProductQuery(inputType: 'text', rawText: 'Redmi Note 14 8/256'), const SearchConfig(deep: false), (_) {});
    final b = await orch.run(ProductQuery(inputType: 'text', rawText: 'Redmi Note 14 8/256'), const SearchConfig(deep: false), (_) {});
    expect(identical(a, b), true);
  });
}
