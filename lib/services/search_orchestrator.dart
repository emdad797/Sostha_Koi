import 'dart:math';

import '../models/offer.dart';
import '../models/product_query.dart';
import '../models/search_progress.dart';
import '../models/site_config.dart';
import 'adapters/base_adapter.dart';
import 'adapters/generic_adapter.dart';
import 'ai/ai_json.dart';
import 'ai/ai_tasks.dart';
import 'link_extractor.dart';
import 'matcher.dart';
import 'net.dart';
import 'site_registry.dart';
import 'text_utils.dart';
import 'web_search_service.dart';

/// একটি সার্চের জন্য সেটিংসের স্ন্যাপশট।
class SearchConfig {
  final bool deep;
  final int maxSites;
  final int concurrency;
  final bool searchAllCategories;
  final AiTasks? ai;
  final bool aiQuery;
  final bool aiLink;
  final bool aiHtml;
  final bool aiVerify;
  final bool aiVerdict;
  final bool aiDeep;
  final WebSearchService? web;
  final bool bangla;

  const SearchConfig({
    required this.deep,
    this.maxSites = 30,
    this.concurrency = 6,
    this.searchAllCategories = false,
    this.ai,
    this.aiQuery = true,
    this.aiLink = true,
    this.aiHtml = true,
    this.aiVerify = true,
    this.aiVerdict = true,
    this.aiDeep = false,
    this.web,
    this.bangla = true,
  });
}

/// পুরো সার্চ পাইপলাইন: কোয়েরি বোঝা → সব সাইটে সমান্তরালে খোঁজা → মিলানো → সবচেয়ে কম দাম।
class SearchOrchestrator {
  final SiteRegistry registry;
  final Net net;

  SearchOrchestrator({required this.registry, required this.net});

  static final Map<String, (DateTime, SearchProgress)> _cache = {};
  static void clearCache() => _cache.clear();

  static Future<void> pool<T>(List<T> items, int concurrency, Future<void> Function(T) task) async {
    var index = 0;
    Future<void> worker() async {
      while (index < items.length) {
        final item = items[index++];
        await task(item);
      }
    }

    final n = min(max(concurrency, 1), items.length);
    await Future.wait(List.generate(n, (_) => worker()));
  }

  static bool _official(Offer o) =>
      RegExp(r'(official|অফিসিয়াল)', caseSensitive: false).hasMatch('${o.title} ${o.siteName}');

  Future<SearchProgress> run(
    ProductQuery q,
    SearchConfig cfg,
    void Function(SearchProgress) onUpdate, {
    bool Function()? isCancelled,
    bool forceRefresh = false,
  }) async {
    final p = SearchProgress();
    bool cancelled() => isCancelled?.call() ?? false;
    void emit() {
      if (!cancelled()) onUpdate(p);
    }

    final seenUrls = <String>{};
    void addOffers(List<Offer> items, {bool deepList = false}) {
      var count = 0;
      for (final o in items) {
        if (o.title.trim().isEmpty || o.url.trim().isEmpty) continue;
        final key = o.url.split('#').first.replaceAll(RegExp(r'/+$'), '');
        if (!seenUrls.add(key)) continue;
        OfferMatcher.score(q, o);
        (deepList ? p.aiDeepOffers : p.offers).add(o);
        if (++count >= 30) break;
      }
    }

    emit();

    // ধাপ ১: লিংক থেকে পণ্যের তথ্য
    if (q.inputType == 'link' && q.sourceUrl != null && !q.prepared) {
      p.stage = 'stage_link';
      emit();
      final info = await LinkExtractor.extract(q.sourceUrl!, net,
          ai: cfg.aiLink ? cfg.ai : null, aiFallback: cfg.aiLink);
      if (info.aiUsed) p.aiUsed = true;
      final title = info.title;
      if (title == null || title.trim().isEmpty) {
        p.fatalError = 'err_link_failed';
        p.finished = true;
        p.stage = 'stage_done';
        emit();
        return p;
      }
      q.rawText = title;
      q.brand ??= info.brand;
      q.referencePrice = info.price;
      q.referenceSite = info.siteName;
      q.referenceImage = info.image;
      if (info.price != null) {
        final ref = Offer(
          siteId: 'ref:${TextUtils.hostOf(q.sourceUrl!)}',
          siteName: registry.byHost(TextUtils.hostOf(q.sourceUrl!))?.name ?? info.siteName ?? 'Link',
          title: title,
          url: q.sourceUrl!,
          price: info.price,
          inStock: info.inStock ?? true,
          imageUrl: info.image,
          source: 'reference',
        );
        seenUrls.add(q.sourceUrl!.split('#').first.replaceAll(RegExp(r'/+$'), ''));
        ref.matchScore = 1;
        ref.group = MatchGroup.exact;
        p.offers.add(ref);
      }
    }

    // ক্যাশ
    final cacheKey = '${q.rawText.toLowerCase().trim()}|${cfg.deep}|${q.newOnly}|${q.officialOnly}|${q.minBudget}|${q.maxBudget}';
    final cached = _cache[cacheKey];
    if (!forceRefresh && cached != null && DateTime.now().difference(cached.$1).inMinutes < 30) {
      onUpdate(cached.$2);
      return cached.$2;
    }

    // ধাপ ২: AI দিয়ে কোয়েরি বোঝা
    if (!q.prepared && cfg.ai != null && cfg.aiQuery && q.rawText.trim().isNotEmpty) {
      p.stage = 'stage_ai_query';
      emit();
      try {
        final r = await cfg.ai!.understandQuery(q.rawText);
        q.brand ??= AiJson.str(r['brand']);
        q.model ??= AiJson.str(r['model']);
        q.variant ??= AiJson.str(r['variant']);
        final cat = AiJson.str(r['category']);
        if (cat != null && kCategories.contains(cat)) q.category ??= cat;
        q.mustHave = AiJson.strList(r['must_have_tokens']);
        q.exclude = AiJson.strList(r['exclude_tokens']);
        final qs = AiJson.strList(r['search_queries']);
        if (qs.isNotEmpty) q.searchQueries = qs.take(4).toList();
        q.aiUsed = true;
        p.aiUsed = true;
      } catch (e) {
        p.errors['AI'] = e.toString();
      }
    }
    q.category ??= TextUtils.guessCategory(q.rawText);
    q.prepared = true;
    // লিংক থেকে আসা রেফারেন্স অফার নতুন কোয়েরি দিয়ে আবার স্কোর করা লাগবে না (এটা নিজেই পণ্য)

    if (cancelled()) return p;

    // ধাপ ৩: সাইট বাছাই
    var sites = registry.all.where((s) => s.enabled).toList();
    if (!cfg.searchAllCategories) sites = sites.where((s) => s.fitsCategory(q.category)).toList();
    if (!cfg.deep) sites = sites.where((s) => !registry.health(s.id).unhealthy).toList();
    if (sites.length > cfg.maxSites) sites = sites.take(cfg.maxSites).toList();

    final useWeb = cfg.deep && cfg.web != null;
    final useAiDeep = cfg.deep && cfg.aiDeep && cfg.ai != null && cfg.ai!.ai.supportsWebSearch;
    p.total = sites.length + (useWeb ? 1 : 0) + (useAiDeep ? 1 : 0);
    p.stage = 'stage_sites';
    emit();

    final ctx = AdapterContext(net: net, ai: cfg.ai, aiHtmlFallback: cfg.aiHtml);
    final query = q.primaryQuery;
    final blockedHosts = <String>[];

    await pool<SiteConfig>(sites, cfg.concurrency, (s) async {
      if (cancelled()) return;
      final sw = Stopwatch()..start();
      try {
        var site = s;
        if (site.adapter == 'auto') {
          final det = await AutoDetector.detect(site.baseUrl, net);
          await registry.setDetected(site.id, det);
          site = site.copyWith(adapter: det);
        }
        final adapter = SiteAdapter.forType(site.adapter);
        var items = await adapter.search(site, query, ctx);
        if (items.isEmpty && q.searchQueries.length > 1) {
          items = await adapter.search(site, q.searchQueries[1], ctx);
        }
        registry.recordSuccess(site.id, sw.elapsedMilliseconds);
        addOffers(items);
      } on BlockedException catch (e) {
        registry.recordFailure(s.id, e.message);
        p.errors[s.name] = e.message;
        blockedHosts.add(s.host);
      } catch (e) {
        registry.recordFailure(s.id, e.toString());
        p.errors[s.name] = e.toString();
      } finally {
        p.done++;
        emit();
      }
    });

    if (cancelled()) return p;

    // ধাপ ৪: ওয়েব সার্চ (গভীর মোড)
    if (useWeb) {
      p.stage = 'stage_web';
      emit();
      final web = cfg.web!;
      try {
        addOffers(await web.shopping(query));
      } catch (e) {
        p.errors['Google Shopping'] = e.toString();
      }
      try {
        final results = <WebResult>[...await web.search(query)];
        for (final h in blockedHosts.take(2)) {
          try {
            results.addAll(await web.search(query, site: h));
          } catch (_) {}
        }
        final known = registry.knownHosts;
        final links = <String>[];
        for (final r in results) {
          final key = r.link.split('#').first.replaceAll(RegExp(r'/+$'), '');
          if (seenUrls.contains(key) || links.contains(r.link)) continue;
          if (WebSearchService.looksLikeShopLink(r.link, known)) links.add(r.link);
          if (links.length >= 8) break;
        }
        final found = <Offer>[];
        await pool<String>(links, 4, (link) async {
          if (cancelled()) return;
          try {
            final info = await LinkExtractor.extract(link, net, ai: cfg.aiHtml ? cfg.ai : null, aiFallback: cfg.aiHtml);
            if (info.title != null && info.price != null && !info.fromSlugOnly) {
              final host = TextUtils.hostOf(link);
              if (info.aiUsed) p.aiUsed = true;
              found.add(Offer(
                siteId: 'web:$host',
                siteName: registry.byHost(host)?.name ?? info.siteName ?? host,
                title: info.title!,
                url: link,
                price: info.price,
                inStock: info.inStock ?? true,
                imageUrl: info.image,
                source: 'web',
              ));
            }
          } catch (_) {}
        });
        addOffers(found);
      } catch (e) {
        p.errors['Web search'] = e.toString();
      }
      p.done++;
      emit();
    }

    // ধাপ ৫: AI Deep Search (Gemini + Google Search)
    if (useAiDeep) {
      p.stage = 'stage_ai_deep';
      emit();
      try {
        addOffers(await cfg.ai!.deepSearch(q.rawText), deepList: true);
        p.aiUsed = true;
      } catch (e) {
        p.errors['AI Deep Search'] = e.toString();
      }
      p.done++;
      emit();
    }

    if (cancelled()) return p;

    // ধাপ ৬: AI দিয়ে মিল যাচাই
    if (cfg.ai != null && cfg.aiVerify) {
      final candidates = p.offers
          .where((o) => o.hasPrice && o.source != 'reference' && o.matchScore >= 0.3)
          .toList()
        ..sort((a, b) => a.price!.compareTo(b.price!));
      final top = candidates.take(15).toList();
      if (top.length >= 2) {
        p.stage = 'stage_ai_verify';
        emit();
        try {
          final res = await cfg.ai!.verifyMatches(q.rawText, top);
          res.forEach((i, v) {
            final o = top[i];
            o.aiVerified = true;
            o.aiReason = v.$2;
            if (v.$1) {
              o.matchScore = max(o.matchScore, 0.85);
              o.group = MatchGroup.exact;
            } else {
              o.matchScore = min(o.matchScore, 0.6);
              if (o.group == MatchGroup.exact) o.group = MatchGroup.similar;
            }
          });
          p.aiUsed = true;
        } catch (e) {
          p.errors['AI যাচাই'] = e.toString();
        }
      }
    }

    // ধাপ ৭: সবচেয়ে কম দাম বাছাই
    finalize(p, q);

    // ধাপ ৮: AI পরামর্শ
    if (cfg.ai != null && cfg.aiVerdict && p.cheapest != null && !cancelled()) {
      p.stage = 'stage_ai_verdict';
      emit();
      try {
        final eligible = p.offers.where((o) => o.group == MatchGroup.exact && o.hasPrice).toList()
          ..sort((a, b) => a.price!.compareTo(b.price!));
        final v = await cfg.ai!.verdict(q.rawText, eligible, bangla: cfg.bangla);
        if (v.isNotEmpty) p.verdict = v;
        p.aiUsed = true;
      } catch (e) {
        p.errors['AI পরামর্শ'] = e.toString();
      }
    }

    p.stage = 'stage_done';
    p.finished = true;
    emit();
    await registry.saveHealth();
    if (p.offers.isNotEmpty) _cache[cacheKey] = (DateTime.now(), p);
    return p;
  }

  /// গ্রুপ, সন্দেহজনক দাম, সবচেয়ে কম দাম ও মিডিয়ান হিসাব।
  static void finalize(SearchProgress p, ProductQuery q) {
    p.offers.sort((a, b) {
      if (a.price == null && b.price == null) return b.matchScore.compareTo(a.matchScore);
      if (a.price == null) return 1;
      if (b.price == null) return -1;
      return a.price!.compareTo(b.price!);
    });
    final exact = p.offers.where((o) => o.group == MatchGroup.exact && o.hasPrice).toList();
    p.median = OfferMatcher.median(exact.map((o) => o.price!).toList());
    for (final o in p.offers) {
      o.suspicious = exact.length >= 3 && o.hasPrice && p.median != null && o.price! < p.median! * 0.6;
    }
    var eligible = exact.where((o) => o.inStock && o.matchScore >= 0.75 && !o.suspicious).toList();
    if (q.minBudget != null) eligible = eligible.where((o) => o.price! >= q.minBudget!).toList();
    if (q.maxBudget != null) eligible = eligible.where((o) => o.price! <= q.maxBudget!).toList();
    if (q.officialOnly) eligible = eligible.where(_official).toList();
    eligible.sort((a, b) => a.price!.compareTo(b.price!));
    p.cheapest = eligible.isNotEmpty ? eligible.first : null;
    p.secondCheapest = eligible.length > 1 ? eligible[1] : null;
  }
}
