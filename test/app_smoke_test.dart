import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sosta_koi/app.dart';
import 'package:sosta_koi/models/offer.dart';
import 'package:sosta_koi/models/product_query.dart';
import 'package:sosta_koi/models/search_progress.dart';
import 'package:sosta_koi/models/watch_item.dart';
import 'package:sosta_koi/screens/about_screen.dart';
import 'package:sosta_koi/screens/add_site_screen.dart';
import 'package:sosta_koi/screens/history_screen.dart';
import 'package:sosta_koi/screens/offer_detail_screen.dart';
import 'package:sosta_koi/screens/results_screen.dart';
import 'package:sosta_koi/screens/settings_screen.dart';
import 'package:sosta_koi/screens/sources_screen.dart';
import 'package:sosta_koi/screens/watchlist_screen.dart';
import 'package:sosta_koi/services/search_orchestrator.dart';
import 'package:sosta_koi/services/site_registry.dart';
import 'package:sosta_koi/services/storage.dart';
import 'package:sosta_koi/state/history_state.dart';
import 'package:sosta_koi/state/search_state.dart';
import 'package:sosta_koi/state/settings_state.dart';
import 'package:sosta_koi/state/watchlist_state.dart';

void main() {
  late SettingsState settings;
  late SiteRegistry registry;
  late HistoryState history;
  late WatchlistState watchlist;
  late SearchState search;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    await Store.prefs.clear();
    settings = SettingsState()..load();
    registry = SiteRegistry();
    await registry.load();
    history = HistoryState()..load();
    watchlist = WatchlistState()..load();
    search = SearchState();
  });

  Widget wrap(Widget child) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: registry),
          ChangeNotifierProvider.value(value: history),
          ChangeNotifierProvider.value(value: watchlist),
          ChangeNotifierProvider.value(value: search),
        ],
        child: child,
      );

  Widget screen(Widget s) => wrap(MaterialApp(home: s));

  testWidgets('bundled sites.json loads', (t) async {
    expect(registry.all.length, greaterThanOrEqualTo(20));
    expect(registry.all.first.id, 'daraz');
  });

  testWidgets('home screen renders in Bangla and English', (t) async {
    await t.pumpWidget(wrap(const SostaKoiApp()));
    await t.pumpAndSettle();
    expect(find.text('সস্তা কই?'), findsWidgets);
    expect(find.text('খুঁজুন'), findsWidgets);
    await settings.update((s) => s.language = 'en');
    await t.pumpAndSettle();
    expect(find.text('Search'), findsWidgets);
  });

  testWidgets('empty search shows a message', (t) async {
    await t.pumpWidget(wrap(const SostaKoiApp()));
    await t.pumpAndSettle();
    await t.tap(find.text('খুঁজুন').last);
    await t.pump();
    expect(find.text('কিছু লিখুন বা লিংক দিন'), findsOneWidget);
  });

  testWidgets('photo without AI key shows settings prompt', (t) async {
    await t.pumpWidget(wrap(const SostaKoiApp()));
    await t.pumpAndSettle();
    await t.tap(find.text('ছবি'));
    await t.pumpAndSettle();
    expect(find.text('Settings খুলুন'), findsOneWidget);
  });

  testWidgets('settings, sources, add site, about, history, watchlist render', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    for (final s in <Widget>[
      const SettingsScreen(),
      const SourcesScreen(),
      const AddSiteScreen(prefillUrl: 'https://example.com.bd'),
      const AboutScreen(),
      const HistoryScreen(),
      const WatchlistScreen(),
    ]) {
      await t.pumpWidget(screen(s));
      await t.pumpAndSettle();
      final ex = t.takeException();
      expect(ex, isNull, reason: s.runtimeType.toString());
    }
    // AI প্রোভাইডার বাছলে key ফিল্ড আসে
    await settings.update((s) => s.aiProvider = 'gemini');
    await t.pumpWidget(screen(const SettingsScreen()));
    await t.pumpAndSettle();
    expect(find.text('API key'), findsOneWidget);
  });

  testWidgets('results screen shows cheapest card and offers', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final q = ProductQuery(inputType: 'text', rawText: 'Redmi Note 14 8/256', category: 'electronics');
    final p = SearchProgress()
      ..finished = true
      ..stage = 'stage_done';
    p.offers.addAll([
      Offer(siteId: 'a', siteName: 'Shop A', title: 'Redmi Note 14 8/256', url: 'https://a/1', price: 23500, oldPrice: 26000, matchScore: 0.95, group: MatchGroup.exact),
      Offer(siteId: 'b', siteName: 'Shop B', title: 'Redmi Note 14 8/256', url: 'https://b/1', price: 24500, matchScore: 0.9, group: MatchGroup.exact),
      Offer(siteId: 'c', siteName: 'Shop C', title: 'Redmi Note 14 8/128', url: 'https://c/1', price: 21000, matchScore: 0.6, group: MatchGroup.similar),
      Offer(siteId: 'd', siteName: 'Shop D', title: 'Cover', url: 'https://d/1', price: 300, matchScore: 0.1),
    ]);
    p.errors['X'] = 'timeout';
    p.verdict = 'Shop A-তে সবচেয়ে কম।';
    SearchOrchestrator.finalize(p, q);
    search.query = q;
    search.progress = p;

    await t.pumpWidget(screen(const ResultsScreen()));
    await t.pumpAndSettle();
    expect(find.text('সবচেয়ে কম দাম'), findsOneWidget);
    expect(find.text('৳২৩,৫০০'), findsWidgets);
    expect(find.text('AI পরামর্শ'), findsOneWidget);
    expect(find.textContaining('লুকানো'), findsOneWidget);
    await t.tap(find.textContaining('লুকানো'));
    await t.pumpAndSettle();
    expect(find.text('Shop C'), findsOneWidget);

    await t.pumpWidget(screen(OfferDetailScreen(offer: p.offers.first)));
    await t.pumpAndSettle();
    expect(find.text('দোকানে দেখুন'), findsOneWidget);
  });

  testWidgets('watch detail with history renders sparkline', (t) async {
    final w = await watchlist.add(query: 'Redmi Note 14', title: 'Redmi Note 14');
    w.history.addAll([
      PricePoint(at: DateTime(2026, 11, 1), price: 25000, site: 'A', url: 'https://a'),
      PricePoint(at: DateTime(2026, 11, 10), price: 23500, site: 'B', url: 'https://b'),
    ]);
    w.targetPrice = 24000;
    await t.pumpWidget(screen(WatchDetailScreen(itemId: w.id)));
    await t.pumpAndSettle();
    expect(find.text('🎯 টার্গেট দামে পৌঁছেছে!'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
