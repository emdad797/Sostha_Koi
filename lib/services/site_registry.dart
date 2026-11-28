import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../models/site_config.dart';
import 'net.dart';
import 'storage.dart';

/// সাইটের তালিকা: অ্যাপের ভেতরের sites.json + GitHub-এর রিমোট sites.json + ইউজারের যোগ করা সাইট।
class SiteRegistry extends ChangeNotifier {
  static const _kRemote = 'registry_remote_cache';
  static const _kUser = 'registry_user_sites';
  static const _kEnabled = 'registry_enabled_overrides';
  static const _kDetected = 'registry_detected_adapters';
  static const _kHealth = 'registry_health';

  List<SiteConfig> _bundled = [];
  List<SiteConfig> _remote = [];
  List<SiteConfig> _user = [];
  Map<String, bool> _enabled = {};
  Map<String, String> _detected = {};
  Map<String, SiteHealth> _health = {};
  String? remoteStatus;

  static List<SiteConfig> parseSites(String jsonText) {
    final j = jsonDecode(jsonText);
    final list = j is Map ? j['sites'] : j;
    if (list is! List) return [];
    return list.whereType<Map>().map((e) => SiteConfig.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> load() async {
    try {
      _bundled = parseSites(await rootBundle.loadString('assets/sites.json'));
    } catch (e) {
      debugPrint('sites.json লোড হয়নি: $e');
      _bundled = [];
    }
    final rc = Store.getString(_kRemote);
    if (rc != null) {
      try {
        _remote = parseSites(rc);
      } catch (_) {}
    }
    final u = Store.getJson(_kUser);
    if (u is List) {
      _user = u.whereType<Map>().map((e) => SiteConfig.fromJson(Map<String, dynamic>.from(e))).toList();
    }
    final en = Store.getJson(_kEnabled);
    if (en is Map) _enabled = en.map((k, v) => MapEntry(k.toString(), v == true));
    final det = Store.getJson(_kDetected);
    if (det is Map) _detected = det.map((k, v) => MapEntry(k.toString(), v.toString()));
    final h = Store.getJson(_kHealth);
    if (h is Map) {
      _health = h.map((k, v) => MapEntry(k.toString(), SiteHealth.fromJson(Map<String, dynamic>.from(v as Map))));
    }
    notifyListeners();
  }

  @visibleForTesting
  void setSitesForTest(List<SiteConfig> sites) {
    _bundled = sites;
    _remote = [];
    _user = [];
    _enabled = {};
    _detected = {};
  }

  /// GitHub raw URL থেকে sites.json আনা।
  Future<bool> refreshRemote(String url, Net net) async {
    if (url.trim().isEmpty) return false;
    try {
      final text = await net.getText(url.trim(), timeout: const Duration(seconds: 15));
      final sites = parseSites(text);
      if (sites.isEmpty) {
        remoteStatus = 'রিমোট ফাইলে কোনো সাইট পাওয়া যায়নি';
        notifyListeners();
        return false;
      }
      _remote = sites;
      await Store.setString(_kRemote, text);
      remoteStatus = 'রিমোট থেকে ${sites.length}টি সাইট লোড হয়েছে';
      notifyListeners();
      return true;
    } catch (e) {
      remoteStatus = 'রিমোট লোড ব্যর্থ: $e';
      notifyListeners();
      return false;
    }
  }

  /// সব সাইট (bundled < remote < user), ইউজারের on/off ও ডিটেক্ট করা adapter প্রয়োগ করে।
  List<SiteConfig> get all {
    final map = <String, SiteConfig>{};
    for (final s in _bundled) {
      map[s.id] = s;
    }
    for (final s in _remote) {
      map[s.id] = s;
    }
    for (final s in _user) {
      map[s.id] = s;
    }
    final list = map.values.map((s) {
      var x = s;
      if (_enabled.containsKey(s.id)) x = x.copyWith(enabled: _enabled[s.id]);
      if (s.adapter == 'auto' && _detected.containsKey(s.id)) x = x.copyWith(adapter: _detected[s.id]);
      return x;
    }).toList();
    list.sort((a, b) => b.priority.compareTo(a.priority));
    return list;
  }

  Set<String> get knownHosts => all.map((s) => s.host).toSet();

  SiteConfig? byHost(String host) {
    final h = host.replaceFirst(RegExp(r'^www\.'), '');
    for (final s in all) {
      if (s.host == h) return s;
    }
    return null;
  }

  SiteHealth health(String id) => _health[id] ?? SiteHealth();

  Future<void> setEnabled(String id, bool v) async {
    _enabled[id] = v;
    await Store.setJson(_kEnabled, _enabled);
    notifyListeners();
  }

  Future<void> setDetected(String id, String adapter) async {
    _detected[id] = adapter;
    await Store.setJson(_kDetected, _detected);
  }

  Future<void> addUserSite(SiteConfig s) async {
    _user.removeWhere((e) => e.id == s.id);
    _user.add(s.copyWith(userAdded: true));
    await Store.setJson(_kUser, _user.map((e) => e.toJson()).toList());
    notifyListeners();
  }

  Future<void> removeUserSite(String id) async {
    _user.removeWhere((e) => e.id == id);
    await Store.setJson(_kUser, _user.map((e) => e.toJson()).toList());
    notifyListeners();
  }

  String exportUserSitesJson() =>
      const JsonEncoder.withIndent('  ').convert({'version': 1, 'sites': _user.map((e) => e.toJson()).toList()});

  void recordSuccess(String id, int ms) {
    final h = _health[id] ?? SiteHealth();
    h.successes++;
    h.consecutiveFailures = 0;
    h.lastOk = DateTime.now();
    h.avgMs = h.avgMs == 0 ? ms.toDouble() : (h.avgMs * 0.7 + ms * 0.3);
    _health[id] = h;
  }

  void recordFailure(String id, String error) {
    final h = _health[id] ?? SiteHealth();
    h.failures++;
    h.consecutiveFailures++;
    h.lastError = error;
    _health[id] = h;
  }

  Future<void> saveHealth() async {
    await Store.setJson(_kHealth, _health.map((k, v) => MapEntry(k, v.toJson())));
    notifyListeners();
  }

  Future<void> resetHealth() async {
    _health = {};
    _detected = {};
    await Store.remove(_kHealth);
    await Store.remove(_kDetected);
    notifyListeners();
  }
}
