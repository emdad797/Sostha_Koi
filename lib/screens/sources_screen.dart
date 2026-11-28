import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/site_config.dart';
import '../services/site_registry.dart';
import '../services/site_tester.dart';
import '../state/settings_state.dart';
import '../widgets/common.dart';
import 'add_site_screen.dart';

class SourcesScreen extends StatelessWidget {
  const SourcesScreen({super.key});

  static Future<void> runTest(BuildContext context, SiteConfig site, {String query = 'charger'}) async {
    final settings = context.read<SettingsState>();
    final registry = context.read<SiteRegistry>();
    final b = settings.bangla;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(children: [
          const CircularProgressIndicator(),
          const SizedBox(width: 16),
          Expanded(child: Text('${L.tr('testing', b)}\n${site.name}')),
        ]),
      ),
    );
    final net = settings.makeNet();
    final r = await SiteTester.test(site, query, net, ai: settings.aiHtml ? settings.makeAiTasks(net) : null, registry: registry);
    if (!context.mounted) return;
    Navigator.of(context).pop();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(site.name),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(shrinkWrap: true, children: [
            Text('adapter: ${r.adapter} · ${r.ms} ms', style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            if (r.error != null) Text('❌ ${r.error}', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
            if (r.error == null) Text('✅ ${r.offers.length} ${L.tr('items_found', b)} ("$query")'),
            for (final o in r.offers.take(6))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(o.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: Text(bdt(ctx, o.price), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.tr('close', b)))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reg = context.watch<SiteRegistry>();
    final sites = reg.all;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('${context.tr('sources_title')} (${sites.length})'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'reset') await reg.resetHealth();
              if (v == 'export' && context.mounted) await copyText(context, reg.exportUserSitesJson());
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'reset', child: Text(context.trr('reset_health'))),
              PopupMenuItem(value: 'export', child: Text(context.trr('export_user_sites'))),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddSiteScreen())),
        icon: const Icon(Icons.add),
        label: Text(context.tr('add_site')),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 90),
        itemCount: sites.length,
        itemBuilder: (context, i) {
          final s = sites[i];
          final h = reg.health(s.id);
          final color = h.untested ? cs.outline : (h.unhealthy || h.consecutiveFailures > 0 ? cs.error : Colors.green);
          final status = h.untested ? context.tr('untested') : (h.consecutiveFailures > 0 ? context.tr('unhealthy') : context.tr('healthy'));
          return ListTile(
            leading: Stack(children: [
              SiteAvatar(s.name),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: cs.surface, width: 2)),
                ),
              ),
            ]),
            title: Text(s.name),
            subtitle: Text(
              [
                '${s.host} · ${s.adapter} · ${s.categories.join(', ')}',
                '$status${h.avgMs > 0 ? ' · ${h.avgMs.round()} ms' : ''}${s.userAdded ? ' · ${context.tr('user_added')}' : ''}',
                if (h.consecutiveFailures > 0 && h.lastError != null) h.lastError!,
              ].join('\n'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
            isThreeLine: true,
            trailing: Switch(value: s.enabled, onChanged: (v) => reg.setEnabled(s.id, v)),
            onTap: () => runTest(context, s),
            onLongPress: s.userAdded
                ? () async {
                    final b = context.read<SettingsState>().bangla;
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        content: Text('${s.name} — ${L.tr('delete', b)}?'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L.tr('cancel', b))),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.tr('delete', b))),
                        ],
                      ),
                    );
                    if (ok == true) await reg.removeUserSite(s.id);
                  }
                : null,
          );
        },
      ),
    );
  }
}
