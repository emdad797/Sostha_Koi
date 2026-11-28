import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/site_config.dart';
import '../services/adapters/base_adapter.dart';
import '../services/adapters/generic_adapter.dart';
import '../services/ai/ai_tasks.dart';
import '../services/site_registry.dart';
import '../services/site_tester.dart';
import '../state/settings_state.dart';
import '../widgets/common.dart';

class AddSiteScreen extends StatefulWidget {
  final String? prefillUrl;
  final String? prefillName;
  const AddSiteScreen({super.key, this.prefillUrl, this.prefillName});

  @override
  State<AddSiteScreen> createState() => _AddSiteScreenState();
}

class _AddSiteScreenState extends State<AddSiteScreen> {
  late final _url = TextEditingController(text: widget.prefillUrl ?? '');
  late final _name = TextEditingController(text: widget.prefillName ?? '');
  final _searchUrl = TextEditingController();
  final _testQuery = TextEditingController(text: 'charger');
  final Set<String> _cats = {'general'};
  String _adapter = 'auto';
  Map<String, String> _selectors = {};
  bool _busy = false;
  String? _status;

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    _searchUrl.dispose();
    _testQuery.dispose();
    super.dispose();
  }

  String? get _base {
    var u = _url.text.trim();
    if (u.isEmpty) return null;
    if (!u.startsWith('http')) u = 'https://$u';
    final uri = Uri.tryParse(u);
    if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) return null;
    return '${uri.scheme}://${uri.host}';
  }

  SiteConfig? _build() {
    final base = _base;
    if (base == null) return null;
    final host = Uri.parse(base).host.replaceFirst('www.', '');
    final su = _searchUrl.text.trim();
    return SiteConfig(
      id: 'user_${host.replaceAll('.', '_')}',
      name: _name.text.trim().isEmpty ? host : _name.text.trim(),
      baseUrl: base,
      adapter: _adapter,
      searchUrl: su.isEmpty ? null : su,
      selectors: _selectors,
      categories: _cats.toList(),
      priority: 60,
      userAdded: true,
    );
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => _status = '❌ $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _detect() => _run(() async {
        final base = _base;
        if (base == null) throw Exception(L.tr('invalid_url', context.read<SettingsState>().bangla));
        final det = await AutoDetector.detect(base, context.read<SettingsState>().makeNet());
        if (!mounted) return;
        setState(() {
          _adapter = det;
          _status = '${L.tr('detected', context.read<SettingsState>().bangla)}: $det';
        });
      });

  Future<void> _test() => _run(() async {
        final site = _build();
        final settings = context.read<SettingsState>();
        if (site == null) throw Exception(L.tr('invalid_url', settings.bangla));
        final net = settings.makeNet();
        final r = await SiteTester.test(site, _testQuery.text.trim().isEmpty ? 'charger' : _testQuery.text.trim(), net,
            ai: settings.aiHtml ? settings.makeAiTasks(net) : null);
        if (!mounted) return;
        setState(() {
          if (_adapter == 'auto') _adapter = r.adapter;
          _status = r.error != null
              ? '❌ ${r.error}'
              : '✅ ${r.offers.length} ${L.tr('items_found', settings.bangla)} (${r.adapter}, ${r.ms} ms)\n'
                  '${r.offers.take(3).map((o) => '• ${o.title} — ${o.price?.round() ?? '?'}').join('\n')}';
        });
      });

  Future<void> _aiSelectors() => _run(() async {
        final settings = context.read<SettingsState>();
        final net = settings.makeNet();
        final AiTasks? ai = settings.makeAiTasks(net);
        if (ai == null) throw Exception(L.tr('need_ai_key', settings.bangla));
        final site = _build();
        if (site == null) throw Exception(L.tr('invalid_url', settings.bangla));
        final q = _testQuery.text.trim().isEmpty ? 'charger' : _testQuery.text.trim();
        String? html;
        String? usedTemplate;
        for (final url in GenericAdapter.candidateUrls(site, q)) {
          try {
            html = await net.getText(url);
            usedTemplate = url.replaceAll(SiteAdapter.enc(q), '{q}');
            break;
          } catch (_) {}
        }
        if (html == null) throw Exception('search page?');
        var snippet = html
            .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), '')
            .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), '')
            .replaceAll(RegExp(r'<svg[\s\S]*?</svg>', caseSensitive: false), '')
            .replaceAll(RegExp(r'\s+'), ' ');
        final bodyStart = snippet.indexOf('<body');
        if (bodyStart > 0) snippet = snippet.substring(bodyStart);
        if (snippet.length > 30000) snippet = snippet.substring(0, 30000);
        final sel = await ai.proposeSelectors(snippet, q);
        if (sel['item'] == null) throw Exception('AI selector দিতে পারেনি');
        if (!mounted) return;
        setState(() {
          _selectors = sel;
          _adapter = 'html_selectors';
          if (_searchUrl.text.trim().isEmpty && usedTemplate != null) _searchUrl.text = usedTemplate;
          _status = 'AI: ${sel.entries.map((e) => '${e.key}: ${e.value}').join('\n')}';
        });
      });

  Future<void> _save() async {
    final settings = context.read<SettingsState>();
    final site = _build();
    if (site == null) {
      toast(context, L.tr('invalid_url', settings.bangla));
      return;
    }
    await context.read<SiteRegistry>().addUserSite(site);
    if (!mounted) return;
    toast(context, L.tr('site_saved', settings.bangla));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsState>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('add_site'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _url, keyboardType: TextInputType.url, decoration: InputDecoration(labelText: context.tr('site_url'))),
        const SizedBox(height: 12),
        TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('site_name'))),
        const SizedBox(height: 12),
        TextField(controller: _searchUrl, keyboardType: TextInputType.url, decoration: InputDecoration(labelText: context.tr('search_url'))),
        const SizedBox(height: 12),
        Text(context.tr('categories'), style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in kCategories)
            FilterChip(
              label: Text(c),
              selected: _cats.contains(c),
              onSelected: (v) => setState(() {
                v ? _cats.add(c) : _cats.remove(c);
                if (_cats.isEmpty) _cats.add('general');
              }),
            ),
        ]),
        const SizedBox(height: 12),
        TextField(controller: _testQuery, decoration: InputDecoration(labelText: context.tr('test_query'))),
        const SizedBox(height: 12),
        Text('Adapter: $_adapter', style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(onPressed: _busy ? null : _detect, icon: const Icon(Icons.radar), label: Text(context.tr('detect'))),
          OutlinedButton.icon(onPressed: _busy ? null : _test, icon: const Icon(Icons.play_arrow), label: Text(context.tr('test'))),
          if (settings.hasAi)
            OutlinedButton.icon(
              onPressed: _busy ? null : _aiSelectors,
              icon: const Icon(Icons.auto_awesome),
              label: Text(context.tr('ai_selectors')),
            ),
        ]),
        if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
        if (_status != null)
          Card(
            margin: const EdgeInsets.only(top: 12),
            child: Padding(padding: const EdgeInsets.all(12), child: SelectableText(_status!, style: const TextStyle(fontSize: 12.5))),
          ),
        const SizedBox(height: 20),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: _busy ? null : _save,
          icon: const Icon(Icons.save),
          label: Text(context.tr('save')),
        ),
      ]),
    );
  }
}
