import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/offer.dart';
import '../services/site_registry.dart';
import '../services/text_utils.dart';
import '../state/history_state.dart';
import '../state/search_state.dart';
import '../state/settings_state.dart';
import '../state/watchlist_state.dart';
import '../widgets/common.dart';
import '../widgets/offer_widgets.dart';
import 'offer_detail_screen.dart';

class ResultsScreen extends StatelessWidget {
  const ResultsScreen({super.key});

  void _openOffer(BuildContext context, Offer o) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => OfferDetailScreen(offer: o)));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SearchState>();
    final p = s.progress;
    final q = s.query;
    final cs = Theme.of(context).colorScheme;
    final watch = context.watch<WatchlistState>();
    final title = q?.displayName ?? context.tr('results');

    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (q != null && q.rawText.isNotEmpty)
            IconButton(
              tooltip: context.tr('add_watch'),
              icon: Icon(watch.contains(q.rawText) ? Icons.star : Icons.star_outline),
              onPressed: () async {
                final msg = context.trr('added_watch');
                await watch.add(query: q.rawText, title: p?.cheapest?.title ?? q.rawText, current: p?.cheapest);
                if (context.mounted) toast(context, msg);
              },
            ),
          if (!s.running && q != null)
            IconButton(
              tooltip: context.tr('refresh'),
              icon: const Icon(Icons.refresh),
              onPressed: () {
                q.prepared = false;
                s.start(q,
                    deep: s.deep,
                    settings: context.read<SettingsState>(),
                    registry: context.read<SiteRegistry>(),
                    history: context.read<HistoryState>(),
                    forceRefresh: true);
              },
            ),
          PopupMenuButton<SortMode>(
            tooltip: context.tr('sort'),
            icon: const Icon(Icons.sort),
            onSelected: (m) => s.setFilter(sortMode: m),
            itemBuilder: (_) => [
              PopupMenuItem(value: SortMode.priceAsc, child: Text(context.trr('sort_price_asc'))),
              PopupMenuItem(value: SortMode.priceDesc, child: Text(context.trr('sort_price_desc'))),
              PopupMenuItem(value: SortMode.match, child: Text(context.trr('sort_match'))),
              PopupMenuItem(value: SortMode.site, child: Text(context.trr('sort_site'))),
            ],
          ),
        ],
      ),
      body: p == null
          ? const Center(child: CircularProgressIndicator())
          : Builder(builder: (context) {
              final offers = s.visibleOffers;
              return ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  if (s.running)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        LinearProgressIndicator(value: p.total > 0 ? p.fraction : null, minHeight: 6, borderRadius: BorderRadius.circular(6)),
                        const SizedBox(height: 6),
                        Row(children: [
                          Expanded(
                            child: Text(
                              '${context.tr(p.stage)}${p.total > 0 ? '  ${_n(context, p.done)}/${_n(context, p.total)} ${context.tr('sites_checked')}' : ''}',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          TextButton(onPressed: s.cancel, child: Text(context.tr('stop'))),
                        ]),
                      ]),
                    ),
                  if (p.fatalError != null)
                    Card(
                      margin: const EdgeInsets.all(12),
                      color: cs.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(context.tr(p.fatalError!), style: TextStyle(color: cs.onErrorContainer)),
                      ),
                    ),
                  if (q != null && q.primaryQuery.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text('${context.tr('searching_for')}: "${q.primaryQuery}"',
                            style: TextStyle(fontSize: 12.5, color: cs.outline)),
                        if (q.category != null) SmallChip(q.category!, color: cs.primary),
                        if (p.aiUsed) SmallChip(context.tr('ai_used'), color: const Color(0xFF6A1B9A), icon: Icons.auto_awesome),
                      ]),
                    ),
                  if (p.cheapest != null)
                    CheapestCard(
                      p: p,
                      referencePrice: q?.referencePrice,
                      onDetails: () => _openOffer(context, p.cheapest!),
                    ),
                  if (p.verdict != null)
                    Card(
                      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            const Icon(Icons.auto_awesome, color: Color(0xFF6A1B9A), size: 18),
                            const SizedBox(width: 6),
                            Text(context.tr('ai_verdict'), style: const TextStyle(fontWeight: FontWeight.bold)),
                          ]),
                          const SizedBox(height: 6),
                          Text(p.verdict!, style: const TextStyle(height: 1.45)),
                        ]),
                      ),
                    ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                    child: Row(children: [
                      FilterChip(
                        label: Text(context.tr('exact_only')),
                        selected: s.exactOnly,
                        onSelected: (v) => s.setFilter(exact: v),
                      ),
                      const SizedBox(width: 6),
                      FilterChip(
                        label: Text(context.tr('in_stock')),
                        selected: s.inStockOnly,
                        onSelected: (v) => s.setFilter(inStock: v),
                      ),
                      const SizedBox(width: 6),
                      FilterChip(
                        label: Text(context.tr('official')),
                        selected: s.officialOnly,
                        onSelected: (v) => s.setFilter(official: v),
                      ),
                    ]),
                  ),
                  for (final o in offers)
                    OfferTile(offer: o, isCheapest: identical(o, p.cheapest), onTap: () => _openOffer(context, o)),
                  if (offers.isEmpty && p.finished && p.fatalError == null)
                    Card(
                      margin: const EdgeInsets.all(12),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(children: [
                          Icon(Icons.search_off, size: 40, color: cs.outline),
                          const SizedBox(height: 8),
                          Text(context.tr('no_results'), style: const TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text(context.tr('no_results_tip'), textAlign: TextAlign.center),
                        ]),
                      ),
                    ),
                  if (s.hiddenSimilarCount > 0)
                    Center(
                      child: TextButton.icon(
                        onPressed: () => s.setFilter(exact: false),
                        icon: const Icon(Icons.unfold_more),
                        label: Text('${_n(context, s.hiddenSimilarCount)} ${context.tr('hidden_similar')} — ${context.tr('show_all')}'),
                      ),
                    ),
                  if (p.aiDeepOffers.isNotEmpty) ...[
                    SectionTitle('🤖 ${context.tr('ai_deep_section')}'),
                    for (final o in ([...p.aiDeepOffers]..sort((a, b) => (a.price ?? 1e12).compareTo(b.price ?? 1e12))))
                      OfferTile(offer: o, onTap: () => _openOffer(context, o)),
                  ],
                  if (s.irrelevantOffers.isNotEmpty)
                    ExpansionTile(
                      title: Text('${context.tr('irrelevant')} (${_n(context, s.irrelevantOffers.length)})',
                          style: const TextStyle(fontSize: 14)),
                      children: [
                        for (final o in s.irrelevantOffers) OfferTile(offer: o, onTap: () => _openOffer(context, o)),
                      ],
                    ),
                  if (p.errors.isNotEmpty && !s.running)
                    ExpansionTile(
                      leading: Icon(Icons.error_outline, color: cs.error),
                      title: Text('${_n(context, p.errors.length)} ${context.tr('site_errors')}',
                          style: const TextStyle(fontSize: 14)),
                      children: [
                        for (final e in p.errors.entries)
                          ListTile(
                            dense: true,
                            title: Text(e.key),
                            subtitle: Text(e.value, maxLines: 3, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                    ),
                ],
              );
            }),
    );
  }

  String _n(BuildContext context, int n) => context.bangla ? TextUtils.enToBnDigits('$n') : '$n';
}
