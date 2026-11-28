import 'package:flutter_test/flutter_test.dart';
import 'package:sosta_koi/models/offer.dart';
import 'package:sosta_koi/models/product_query.dart';
import 'package:sosta_koi/services/ai/ai_json.dart';
import 'package:sosta_koi/services/matcher.dart';
import 'package:sosta_koi/services/price_parser.dart';
import 'package:sosta_koi/services/text_utils.dart';

void main() {
  group('PriceParser', () {
    test('taka symbol with Indian grouping', () => expect(PriceParser.parse('৳ 1,25,000').value, 125000));
    test('Tk with decimals', () => expect(PriceParser.parse('Tk. 1,25,000.00').value, 125000));
    test('BDT prefix', () => expect(PriceParser.parse('BDT 999').value, 999));
    test('Bangla digits', () => expect(PriceParser.parse('১,২৫,০০০ টাকা').value, 125000));
    test('range takes lower', () {
      final p = PriceParser.parse('৳999 – ৳1,299');
      expect(p.value, 999);
      expect(p.max, 1299);
      expect(p.isRange, true);
    });
    test('percent discount ignored', () => expect(PriceParser.parse('-20%  ৳ 1,200  ৳1,500').value, 1200));
    test('save amount ignored', () => expect(PriceParser.parse('Save ৳300 ৳2,700').value, 2700));
    test('call for price → none', () => expect(PriceParser.parse('Call for Price').noPrice, true));
    test('out of stock → none', () => expect(PriceParser.parse('Out of Stock').value, null));
    test('foreign currency rejected', () => expect(PriceParser.parse(r'$199.99').value, null));
    test('plain number', () => expect(PriceParser.parse('18500').value, 18500));
    test('number with trailing taka', () => expect(PriceParser.parse('2,450৳').value, 2450));
    test('null and empty', () {
      expect(PriceParser.parse(null).noPrice, true);
      expect(PriceParser.parse('  ').noPrice, true);
    });
    test('toDouble from num/string', () {
      expect(PriceParser.toDouble(1500), 1500);
      expect(PriceParser.toDouble('৳ 1,500'), 1500);
      expect(PriceParser.toDouble(null), null);
    });
    test('format BDT grouping', () {
      expect(PriceParser.formatBdt(125000), '৳1,25,000');
      expect(PriceParser.formatBdt(999), '৳999');
      expect(PriceParser.formatBdt(12345678), '৳1,23,45,678');
      expect(PriceParser.formatBdt(125000, bangla: true), '৳১,২৫,০০০');
    });
    test('out of stock words', () {
      expect(PriceParser.looksOutOfStock('Out Of Stock'), true);
      expect(PriceParser.looksOutOfStock('In stock'), false);
    });
  });

  group('TextUtils', () {
    test('bangla digits', () => expect(TextUtils.bnToEnDigits('৮/২৫৬'), '8/256'));
    test('url detection', () {
      expect(TextUtils.firstUrlIn('দেখো https://www.daraz.com.bd/products/x-i1.html ভাই'),
          'https://www.daraz.com.bd/products/x-i1.html');
      expect(TextUtils.firstUrlIn('www.startech.com.bd/xiaomi'), 'https://www.startech.com.bd/xiaomi');
      expect(TextUtils.firstUrlIn('redmi note 14'), null);
    });
    test('slug title', () {
      expect(TextUtils.titleFromUrlSlug('https://www.daraz.com.bd/products/xiaomi-redmi-note-14-8gb-256gb-i12345-s678.html'),
          'xiaomi redmi note 14 8gb 256gb');
    });
    test('category guess', () {
      expect(TextUtils.guessCategory('Samsung 25W charger'), 'electronics');
      expect(TextUtils.guessCategory('মিনিকেট চাল ৫ কেজি'), 'grocery');
      expect(TextUtils.guessCategory('হুমায়ূন আহমেদের বই'), 'books');
    });
  });

  group('Matcher', () {
    Offer o(String t) => Offer(siteId: 's', siteName: 'S', title: t, url: 'https://x/$t', price: 100);
    final q = ProductQuery(inputType: 'text', rawText: 'Redmi Note 14 8/256');

    test('exact variant matches', () {
      final x = o('Xiaomi Redmi Note 14 (8GB/256GB) - Midnight Black');
      OfferMatcher.score(q, x);
      expect(x.group, MatchGroup.exact);
    });
    test('different storage is similar', () {
      final x = o('Xiaomi Redmi Note 14 8GB/128GB');
      OfferMatcher.score(q, x);
      expect(x.group, isNot(MatchGroup.exact));
    });
    test('pro variant is not exact', () {
      final x = o('Xiaomi Redmi Note 14 Pro 8/256GB');
      OfferMatcher.score(q, x);
      expect(x.group, isNot(MatchGroup.exact));
    });
    test('accessory is irrelevant', () {
      final x = o('Redmi Note 14 Back Cover Case');
      OfferMatcher.score(ProductQuery(inputType: 'text', rawText: 'Redmi Note 14'), x);
      expect(x.group, MatchGroup.irrelevant);
    });
    test('used phone penalized', () {
      final x = o('Used Redmi Note 14 8/256');
      OfferMatcher.score(q, x);
      expect(x.group, isNot(MatchGroup.exact));
    });
    test('wrong model number', () {
      final x = o('Xiaomi Redmi Note 13 8/256');
      OfferMatcher.score(q, x);
      expect(x.group, isNot(MatchGroup.exact));
    });
    test('median', () {
      expect(OfferMatcher.median([1, 3, 2]), 2);
      expect(OfferMatcher.median([1, 2, 3, 4]), 2.5);
      expect(OfferMatcher.median([]), null);
    });
  });

  group('AiJson', () {
    test('fenced json', () => expect(AiJson.tryParse('```json\n{"a":1}\n```'), {'a': 1}));
    test('json with prose', () => expect(AiJson.tryParse('Sure! Here: {"a": [1,2]} hope it helps'), {'a': [1, 2]}));
    test('list wrapper', () => expect(AiJson.asList({'items': [{'x': 1}]}).length, 1));
    test('garbage', () => expect(AiJson.tryParse('no json here'), null));
  });
}
