import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/product_query.dart';
import '../models/watch_item.dart';
import '../services/site_registry.dart';
import '../services/text_utils.dart';
import '../state/history_state.dart';
import '../state/search_state.dart';
import '../state/settings_state.dart';
import '../state/watchlist_state.dart';
import '../widgets/common.dart';
import '../widgets/offer_widgets.dart';
import 'results_screen.dart';

class WatchlistScreen extends StatelessWidget {
  const WatchlistScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final w = context.watch<WatchlistState>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('watchlist'))),
      body: w.items.isEmpty
          ? Center(
              child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(context.tr('watch_empty'), textAlign: TextAlign.center),
            ))
          : ListView.builder(
              itemCount: w.items.length,
              itemBuilder: (context, i) {
                final it = w.items[i];
                final latest = it.latest;
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  child: ListTile(
                    leading: SiteAvatar(latest?.site ?? it.title),
                    title: Text(it.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text([
                      if (latest != null) '${context.tr('latest')}: ${bdt(context, latest.price)} (${latest.site})',
                      if (it.lowestEver != null) '${context.tr('lowest_ever')}: ${bdt(context, it.lowestEver)}',
                      if (it.targetReached) context.tr('target_reached'),
                    ].join('\n')),
                    isThreeLine: latest != null,
                    trailing: w.checking.contains(it.id)
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WatchDetailScreen(itemId: it.id))),
                  ),
                );
              },
            ),
    );
  }
}

class WatchDetailScreen extends StatelessWidget {
  final String itemId;
  const WatchDetailScreen({super.key, required this.itemId});

  Future<void> _setTarget(BuildContext context, WatchItem it) async {
    final b = context.read<SettingsState>().bangla;
    final ctrl = TextEditingController(text: it.targetPrice?.round().toString() ?? '');
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L.tr('set_target', b)),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: L.tr('target_price', b)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.tr('cancel', b))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(L.tr('save', b))),
        ],
      ),
    );
    if (v == null || !context.mounted) return;
    await context.read<WatchlistState>().setTarget(it.id, double.tryParse(TextUtils.bnToEnDigits(v.trim())));
  }

  @override
  Widget build(BuildContext context) {
    final w = context.watch<WatchlistState>();
    final found = w.items.where((x) => x.id == itemId).toList();
    if (found.isEmpty) return Scaffold(appBar: AppBar());
    final it = found.first;
    final checking = w.checking.contains(it.id);
    final latest = it.latest;

    return Scaffold(
      appBar: AppBar(
        title: Text(it.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: context.tr('delete'),
            onPressed: () async {
              await w.remove(it.id);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (it.targetReached)
          Card(
            color: const Color(0xFFFFF4DC),
            child: ListTile(leading: const Text('🎯', style: TextStyle(fontSize: 26)), title: Text(context.tr('target_reached'))),
          ),
        Row(children: [
          Expanded(
            child: _stat(context, context.tr('latest'), latest != null ? bdt(context, latest.price) : '—'),
          ),
          Expanded(child: _stat(context, context.tr('lowest_ever'), bdt(context, it.lowestEver))),
          Expanded(
            child: InkWell(
              onTap: () => _setTarget(context, it),
              child: _stat(context, context.tr('target_price'), it.targetPrice != null ? bdt(context, it.targetPrice) : '✎'),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        SectionTitle(context.tr('price_history')),
        if (it.history.length >= 2) Sparkline(it.history.map((h) => h.price).toList()),
        if (it.history.isEmpty) Text(context.tr('no_history')),
        for (final h in it.history.reversed)
          ListTile(
            dense: true,
            title: Text('${bdt(context, h.price)} — ${h.site}'),
            subtitle: Text('${h.at.day}/${h.at.month}/${h.at.year}  ${h.at.hour.toString().padLeft(2, '0')}:${h.at.minute.toString().padLeft(2, '0')}'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => openLink(context, h.url),
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: checking
              ? null
              : () async {
                  final settings = context.read<SettingsState>();
                  final msg = L.tr('not_found_now', settings.bangla);
                  final c = await w.recheck(it, settings, context.read<SiteRegistry>());
                  if (c == null && context.mounted) toast(context, msg);
                },
          icon: checking
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.refresh),
          label: Text(context.tr('recheck')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () {
            final settings = context.read<SettingsState>();
            context.read<SearchState>().start(
                  ProductQuery(inputType: 'text', rawText: it.query),
                  deep: settings.defaultDeep,
                  settings: settings,
                  registry: context.read<SiteRegistry>(),
                  history: context.read<HistoryState>(),
                );
            Navigator.push(context, MaterialPageRoute(builder: (_) => const ResultsScreen()));
          },
          icon: const Icon(Icons.search),
          label: Text(context.tr('search')),
        ),
      ]),
    );
  }

  Widget _stat(BuildContext context, String label, String value) => Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(children: [
            Text(label, style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.outline), textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ]),
        ),
      );
}
