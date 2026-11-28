import 'package:flutter/foundation.dart';

import '../models/watch_item.dart';
import '../services/storage.dart';

class HistoryState extends ChangeNotifier {
  static const _k = 'history_v1';
  List<HistoryEntry> items = [];

  void load() {
    final j = Store.getJson(_k);
    if (j is List) {
      items = j.whereType<Map>().map((e) => HistoryEntry.fromJson(Map<String, dynamic>.from(e))).toList();
    }
    notifyListeners();
  }

  Future<void> _save() => Store.setJson(_k, items.map((e) => e.toJson()).toList());

  Future<void> add(HistoryEntry e) async {
    items.removeWhere((x) => x.query.toLowerCase() == e.query.toLowerCase());
    items.insert(0, e);
    if (items.length > 100) items = items.sublist(0, 100);
    notifyListeners();
    await _save();
  }

  Future<void> removeAt(int i) async {
    if (i < 0 || i >= items.length) return;
    items.removeAt(i);
    notifyListeners();
    await _save();
  }

  Future<void> clear() async {
    items = [];
    notifyListeners();
    await _save();
  }

  List<String> get recentQueries => items.take(8).map((e) => e.query).toList();
}
