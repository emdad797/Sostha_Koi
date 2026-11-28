import 'package:flutter/foundation.dart';

import '../models/offer.dart';
import '../models/product_query.dart';
import '../models/watch_item.dart';
import '../services/search_orchestrator.dart';
import '../services/site_registry.dart';
import '../services/storage.dart';
import 'settings_state.dart';

class WatchlistState extends ChangeNotifier {
  static const _k = 'watchlist_v1';
  List<WatchItem> items = [];
  final Set<String> checking = {};

  void load() {
    final j = Store.getJson(_k);
    if (j is List) {
      items = j.whereType<Map>().map((e) => WatchItem.fromJson(Map<String, dynamic>.from(e))).toList();
    }
    notifyListeners();
  }

  Future<void> _save() => Store.setJson(_k, items.map((e) => e.toJson()).toList());

  bool contains(String query) => items.any((w) => w.query.toLowerCase() == query.toLowerCase());

  Future<WatchItem> add({required String query, required String title, Offer? current, double? target}) async {
    final existing = items.where((w) => w.query.toLowerCase() == query.toLowerCase()).toList();
    if (existing.isNotEmpty) return existing.first;
    final w = WatchItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      query: query,
      title: title,
      targetPrice: target,
    );
    if (current != null && current.price != null) {
      w.history.add(PricePoint(at: DateTime.now(), price: current.price!, site: current.siteName, url: current.url));
    }
    items.insert(0, w);
    notifyListeners();
    await _save();
    return w;
  }

  Future<void> remove(String id) async {
    items.removeWhere((w) => w.id == id);
    notifyListeners();
    await _save();
  }

  Future<void> setTarget(String id, double? target) async {
    for (final w in items) {
      if (w.id == id) w.targetPrice = target;
    }
    notifyListeners();
    await _save();
  }

  /// আবার খুঁজে নতুন দাম ইতিহাসে যোগ করা। ফলাফলের সবচেয়ে কম দামের অফার ফেরত দেয়।
  Future<Offer?> recheck(WatchItem w, SettingsState settings, SiteRegistry registry) async {
    if (checking.contains(w.id)) return null;
    checking.add(w.id);
    notifyListeners();
    try {
      final net = settings.makeNet();
      final orch = SearchOrchestrator(registry: registry, net: net);
      final q = ProductQuery(inputType: 'text', rawText: w.query);
      final res = await orch.run(q, settings.buildConfig(deep: false, net: net), (_) {}, forceRefresh: true);
      final c = res.cheapest;
      if (c != null && c.price != null) {
        w.history.add(PricePoint(at: DateTime.now(), price: c.price!, site: c.siteName, url: c.url));
        if (w.history.length > 60) w.history = w.history.sublist(w.history.length - 60);
        await _save();
      }
      return c;
    } finally {
      checking.remove(w.id);
      notifyListeners();
    }
  }
}
