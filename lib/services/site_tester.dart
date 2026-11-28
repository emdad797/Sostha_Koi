import '../models/offer.dart';
import '../models/site_config.dart';
import 'adapters/base_adapter.dart';
import 'adapters/generic_adapter.dart';
import 'ai/ai_tasks.dart';
import 'net.dart';
import 'site_registry.dart';

class SiteTestResult {
  final List<Offer> offers;
  final String? error;
  final String adapter;
  final int ms;
  SiteTestResult(this.offers, this.error, this.adapter, this.ms);
}

/// একটি সাইটে টেস্ট সার্চ চালানো (Sources ও Add Site স্ক্রিন ব্যবহার করে)।
class SiteTester {
  static Future<SiteTestResult> test(SiteConfig site, String query, Net net,
      {AiTasks? ai, SiteRegistry? registry}) async {
    final sw = Stopwatch()..start();
    var adapter = site.adapter;
    try {
      var s = site;
      if (adapter == 'auto') {
        adapter = await AutoDetector.detect(site.baseUrl, net);
        s = site.copyWith(adapter: adapter);
        await registry?.setDetected(site.id, adapter);
      }
      final items = await SiteAdapter.forType(adapter)
          .search(s, query, AdapterContext(net: net, ai: ai, aiHtmlFallback: ai != null));
      registry?.recordSuccess(site.id, sw.elapsedMilliseconds);
      await registry?.saveHealth();
      return SiteTestResult(items, null, adapter, sw.elapsedMilliseconds);
    } catch (e) {
      registry?.recordFailure(site.id, e.toString());
      await registry?.saveHealth();
      return SiteTestResult([], e.toString(), adapter, sw.elapsedMilliseconds);
    }
  }
}
