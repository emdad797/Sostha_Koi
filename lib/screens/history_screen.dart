import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/product_query.dart';
import '../services/site_registry.dart';
import '../services/text_utils.dart';
import '../state/history_state.dart';
import '../state/search_state.dart';
import '../state/settings_state.dart';
import '../widgets/common.dart';
import 'results_screen.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final h = context.watch<HistoryState>();
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('history')),
        actions: [
          if (h.items.isNotEmpty)
            IconButton(
              tooltip: context.tr('clear_all'),
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () async {
                final b = context.read<SettingsState>().bangla;
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    content: Text(L.tr('confirm_clear', b)),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L.tr('cancel', b))),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.tr('clear_all', b))),
                    ],
                  ),
                );
                if (ok == true) await h.clear();
              },
            ),
        ],
      ),
      body: h.items.isEmpty
          ? Center(child: Text(context.tr('history_empty')))
          : ListView.builder(
              itemCount: h.items.length,
              itemBuilder: (context, i) {
                final e = h.items[i];
                final icon = switch (e.inputType) {
                  'link' => Icons.link,
                  'photo' => Icons.photo_camera_outlined,
                  _ => Icons.search,
                };
                return Dismissible(
                  key: ValueKey('${e.query}-${e.at.millisecondsSinceEpoch}'),
                  onDismissed: (_) => h.removeAt(i),
                  background: Container(color: Theme.of(context).colorScheme.errorContainer),
                  child: ListTile(
                    leading: Icon(icon),
                    title: Text(e.query, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(e.cheapestPrice != null
                        ? '${bdt(context, e.cheapestPrice)} — ${e.cheapestSite ?? ''}'
                        : '${e.at.day}/${e.at.month}/${e.at.year}'),
                    onTap: () {
                      final settings = context.read<SettingsState>();
                      final url = TextUtils.firstUrlIn(e.query);
                      final q = url != null && e.inputType == 'link'
                          ? ProductQuery(inputType: 'link', sourceUrl: url)
                          : ProductQuery(inputType: 'text', rawText: e.query);
                      context.read<SearchState>().start(q,
                          deep: settings.defaultDeep,
                          settings: settings,
                          registry: context.read<SiteRegistry>(),
                          history: h);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const ResultsScreen()));
                    },
                  ),
                );
              },
            ),
    );
  }
}
