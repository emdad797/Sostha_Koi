import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../services/ai/ai_service.dart';
import '../services/ai/ai_tasks.dart';
import '../services/net.dart';
import '../services/search_orchestrator.dart';
import '../services/storage.dart';
import '../services/web_search_service.dart';

/// সব সেটিংস। API key আলাদা করে রাখা হয় (export-এ যায় না)।
class SettingsState extends ChangeNotifier {
  static const _kSettings = 'settings_v1';
  static const _kSecrets = 'secrets_v1';

  String language = 'bn';
  String theme = 'system';
  String aiProvider = AiProviders.none;
  Map<String, String> aiKeys = {};
  Map<String, String> aiModels = {};
  String customBaseUrl = '';
  String serperKey = '';

  bool aiQuery = true;
  bool aiLink = true;
  bool aiHtml = true;
  bool aiVerify = true;
  bool aiVerdict = true;
  bool aiDeep = false;

  bool defaultDeep = false;
  int timeoutSec = 12;
  int maxSites = 30;
  int concurrency = 6;
  bool searchAllCategories = false;
  String remoteRegistryUrl = '';

  bool get bangla => language == 'bn';
  String get aiKey => aiKeys[aiProvider] ?? '';
  String get aiModel => aiModels[aiProvider] ?? '';
  bool get hasAi => aiProvider != AiProviders.none && aiKey.trim().isNotEmpty && aiModel.trim().isNotEmpty;
  bool get hasSerper => serperKey.trim().isNotEmpty;

  Map<String, dynamic> _publicJson() => {
        'language': language,
        'theme': theme,
        'aiProvider': aiProvider,
        'aiModels': aiModels,
        'customBaseUrl': customBaseUrl,
        'aiQuery': aiQuery,
        'aiLink': aiLink,
        'aiHtml': aiHtml,
        'aiVerify': aiVerify,
        'aiVerdict': aiVerdict,
        'aiDeep': aiDeep,
        'defaultDeep': defaultDeep,
        'timeoutSec': timeoutSec,
        'maxSites': maxSites,
        'concurrency': concurrency,
        'searchAllCategories': searchAllCategories,
        'remoteRegistryUrl': remoteRegistryUrl,
      };

  void _applyPublic(Map j) {
    language = (j['language'] ?? language).toString();
    theme = (j['theme'] ?? theme).toString();
    aiProvider = (j['aiProvider'] ?? aiProvider).toString();
    if (!AiProviders.all.contains(aiProvider)) aiProvider = AiProviders.none;
    if (j['aiModels'] is Map) {
      aiModels = (j['aiModels'] as Map).map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    customBaseUrl = (j['customBaseUrl'] ?? customBaseUrl).toString();
    bool b(String k, bool d) => j[k] is bool ? j[k] as bool : d;
    int n(String k, int d, int lo, int hi) => ((j[k] as num?)?.toInt() ?? d).clamp(lo, hi);
    aiQuery = b('aiQuery', aiQuery);
    aiLink = b('aiLink', aiLink);
    aiHtml = b('aiHtml', aiHtml);
    aiVerify = b('aiVerify', aiVerify);
    aiVerdict = b('aiVerdict', aiVerdict);
    aiDeep = b('aiDeep', aiDeep);
    defaultDeep = b('defaultDeep', defaultDeep);
    timeoutSec = n('timeoutSec', timeoutSec, 5, 40);
    maxSites = n('maxSites', maxSites, 3, 80);
    concurrency = n('concurrency', concurrency, 1, 12);
    searchAllCategories = b('searchAllCategories', searchAllCategories);
    remoteRegistryUrl = (j['remoteRegistryUrl'] ?? remoteRegistryUrl).toString();
  }

  void load() {
    final j = Store.getJson(_kSettings);
    if (j is Map) _applyPublic(j);
    final s = Store.getJson(_kSecrets);
    if (s is Map) {
      if (s['aiKeys'] is Map) {
        aiKeys = (s['aiKeys'] as Map).map((k, v) => MapEntry(k.toString(), v.toString()));
      }
      serperKey = (s['serperKey'] ?? '').toString();
    }
    notifyListeners();
  }

  Future<void> save() async {
    await Store.setJson(_kSettings, _publicJson());
    await Store.setJson(_kSecrets, {'aiKeys': aiKeys, 'serperKey': serperKey});
  }

  Future<void> update(void Function(SettingsState s) fn) async {
    fn(this);
    notifyListeners();
    await save();
  }

  String exportJson() => const JsonEncoder.withIndent('  ').convert(_publicJson());

  bool importJson(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map) return false;
      _applyPublic(j);
      notifyListeners();
      save();
      return true;
    } catch (_) {
      return false;
    }
  }

  Net makeNet() => Net(timeout: Duration(seconds: timeoutSec));

  AiService? makeAi(Net net) => AiProviders.create(
        provider: aiProvider,
        apiKey: aiKey,
        model: aiModel,
        customBaseUrl: customBaseUrl,
        net: net,
      );

  AiTasks? makeAiTasks(Net net) {
    if (!hasAi) return null;
    final ai = makeAi(net);
    return ai == null ? null : AiTasks(ai);
  }

  WebSearchService? makeWeb(Net net) => hasSerper ? WebSearchService(apiKey: serperKey.trim(), net: net) : null;

  SearchConfig buildConfig({required bool deep, required Net net}) => SearchConfig(
        deep: deep,
        maxSites: maxSites,
        concurrency: concurrency,
        searchAllCategories: searchAllCategories,
        ai: makeAiTasks(net),
        aiQuery: aiQuery,
        aiLink: aiLink,
        aiHtml: aiHtml,
        aiVerify: aiVerify,
        aiVerdict: aiVerdict,
        aiDeep: aiDeep,
        web: makeWeb(net),
        bangla: bangla,
      );
}
