import 'package:flutter/foundation.dart';

import '../models/offer.dart';
import '../models/product_query.dart';
import '../models/search_progress.dart';
import '../models/watch_item.dart';
import '../services/search_orchestrator.dart';
import '../services/site_registry.dart';
import 'history_state.dart';
import 'settings_state.dart';

enum SortMode { priceAsc, priceDesc, match, site }

/// রেজাল্ট স্ক্রিনের অবস্থা: চলমান সার্চ, ফিল্টার, সর্টিং।
class SearchState extends ChangeNotifier {
  SearchProgress? progress;
  ProductQuery? query;
  bool deep = false;
  bool running = false;
  int _searchId = 0;

  bool inStockOnly = false;
  bool exactOnly = true;
  bool officialOnly = false;
  bool showIrrelevant = false;
  SortMode sort = SortMode.priceAsc;

  Future<void> start(
    ProductQuery q, {
    required bool deep,
    required SettingsState settings,
    required SiteRegistry registry,
    required HistoryState history,
    bool forceRefresh = false,
  }) async {
    final id = ++_searchId;
    query = q;
    this.deep = deep;
    running = true;
    officialOnly = q.officialOnly;
    progress = SearchProgress();
    notifyListeners();

    final net = settings.makeNet();
    final orch = SearchOrchestrator(registry: registry, net: net);
    try {
      final result = await orch.run(
        q,
        settings.buildConfig(deep: deep, net: net),
        (p) {
          if (id != _searchId) return;
          progress = p;
          notifyListeners();
        },
        isCancelled: () => id != _searchId,
        forceRefresh: forceRefresh,
      );
      if (id != _searchId) return;
      progress = result;
      if (q.rawText.trim().isNotEmpty) {
        await history.add(HistoryEntry(
          query: q.rawText.trim(),
          inputType: q.inputType,
          at: DateTime.now(),
          cheapestPrice: result.cheapest?.price,
          cheapestSite: result.cheapest?.siteName,
          cheapestUrl: result.cheapest?.url,
        ));
      }
    } catch (e) {
      if (id != _searchId) return;
      progress ??= SearchProgress();
      progress!.fatalError = e.toString();
      progress!.finished = true;
    } finally {
      if (id == _searchId) {
        running = false;
        notifyListeners();
      }
    }
  }

  void cancel() {
    _searchId++;
    running = false;
    notifyListeners();
  }

  void setFilter({bool? inStock, bool? exact, bool? official, bool? irrelevant, SortMode? sortMode}) {
    if (inStock != null) inStockOnly = inStock;
    if (exact != null) exactOnly = exact;
    if (official != null) officialOnly = official;
    if (irrelevant != null) showIrrelevant = irrelevant;
    if (sortMode != null) sort = sortMode;
    notifyListeners();
  }

  bool _isOfficial(Offer o) =>
      RegExp(r'(official|অফিসিয়াল)', caseSensitive: false).hasMatch('${o.title} ${o.siteName}');

  List<Offer> get visibleOffers {
    final p = progress;
    if (p == null) return [];
    final q = query;
    var list = p.offers.where((o) {
      if (o.group == MatchGroup.irrelevant) return false;
      if (exactOnly && o.group != MatchGroup.exact) return false;
      if (inStockOnly && !o.inStock) return false;
      if (officialOnly && !_isOfficial(o)) return false;
      if (q?.minBudget != null && o.price != null && o.price! < q!.minBudget!) return false;
      if (q?.maxBudget != null && o.price != null && o.price! > q!.maxBudget!) return false;
      return true;
    }).toList();
    int byPrice(Offer a, Offer b) {
      if (a.price == null && b.price == null) return 0;
      if (a.price == null) return 1;
      if (b.price == null) return -1;
      return a.price!.compareTo(b.price!);
    }

    switch (sort) {
      case SortMode.priceAsc:
        list.sort(byPrice);
      case SortMode.priceDesc:
        list.sort((a, b) => -byPrice(a, b));
      case SortMode.match:
        list.sort((a, b) => b.matchScore.compareTo(a.matchScore));
      case SortMode.site:
        list.sort((a, b) => a.siteName.toLowerCase().compareTo(b.siteName.toLowerCase()));
    }
    return list;
  }

  List<Offer> get irrelevantOffers =>
      progress?.offers.where((o) => o.group == MatchGroup.irrelevant).toList() ?? [];

  int get hiddenSimilarCount =>
      exactOnly ? (progress?.offers.where((o) => o.group == MatchGroup.similar).length ?? 0) : 0;
}
