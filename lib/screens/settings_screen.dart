import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../services/ai/ai_service.dart';
import '../services/search_orchestrator.dart';
import '../services/site_registry.dart';
import '../state/settings_state.dart';
import '../widgets/common.dart';
import 'about_screen.dart';
import 'sources_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  List<String> _models = [];
  bool _loadingModels = false;
  bool _testingAi = false;
  bool _testingSerper = false;
  String? _aiStatus;
  String? _serperStatus;

  SettingsState get s => context.read<SettingsState>();

  Future<void> _loadModels() async {
    setState(() {
      _loadingModels = true;
      _aiStatus = null;
    });
    try {
      final ai = s.makeAi(s.makeNet());
      if (ai == null) throw AiException(L.tr('need_ai_key', s.bangla));
      final list = await ai.listModels();
      if (!mounted) return;
      setState(() => _models = list);
      if (s.aiModel.isEmpty && list.isNotEmpty) {
        await s.update((x) => x.aiModels[x.aiProvider] = list.first);
      }
      setState(() => _aiStatus = '${list.length} models');
    } catch (e) {
      if (mounted) setState(() => _aiStatus = '❌ $e');
    } finally {
      if (mounted) setState(() => _loadingModels = false);
    }
  }

  Future<void> _testAi() async {
    setState(() {
      _testingAi = true;
      _aiStatus = null;
    });
    try {
      final ai = s.makeAi(s.makeNet());
      if (ai == null || s.aiModel.isEmpty) throw AiException(L.tr('need_ai_key', s.bangla));
      final r = await ai.complete(
        system: 'Reply with JSON only.',
        user: 'Return {"ok": true} as JSON.',
      );
      if (!mounted) return;
      setState(() => _aiStatus = r.contains('ok') ? L.tr('key_ok', s.bangla) : '⚠️ $r');
    } catch (e) {
      if (mounted) setState(() => _aiStatus = '❌ $e');
    } finally {
      if (mounted) setState(() => _testingAi = false);
    }
  }

  Future<void> _testSerper() async {
    setState(() {
      _testingSerper = true;
      _serperStatus = null;
    });
    try {
      final web = s.makeWeb(s.makeNet());
      if (web == null) throw Exception('key?');
      final r = await web.search('redmi note');
      if (mounted) setState(() => _serperStatus = '${L.tr('key_ok', s.bangla)} (${r.length})');
    } catch (e) {
      if (mounted) setState(() => _serperStatus = '❌ $e');
    } finally {
      if (mounted) setState(() => _testingSerper = false);
    }
  }

  Future<void> _import() async {
    final b = s.bangla;
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L.tr('import_settings', b)),
        content: TextField(controller: ctrl, maxLines: 8, decoration: InputDecoration(hintText: L.tr('import_hint', b))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.tr('cancel', b))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(L.tr('ok', b))),
        ],
      ),
    );
    if (text == null || !mounted) return;
    toast(context, L.tr(s.importJson(text) ? 'imported' : 'invalid_json', b));
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<SettingsState>();
    final provider = st.aiProvider;
    final models = {..._models, if (st.aiModel.isNotEmpty) st.aiModel}.toList();

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('settings'))),
      body: ListView(children: [
        SectionTitle(context.tr('general')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(children: [
            const Icon(Icons.translate),
            const SizedBox(width: 16),
            Expanded(child: Text(context.tr('language'))),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: 'bn', label: Text('বাংলা')), ButtonSegment(value: 'en', label: Text('EN'))],
              selected: {st.language},
              onSelectionChanged: (v) => st.update((x) => x.language = v.first),
            ),
          ]),
        ),
        ListTile(
          leading: const Icon(Icons.dark_mode_outlined),
          title: Text(context.tr('theme')),
          trailing: DropdownButton<String>(
            value: st.theme,
            isDense: true,
            underline: const SizedBox(),
            items: [
              DropdownMenuItem(value: 'system', child: Text(context.tr('theme_system'))),
              DropdownMenuItem(value: 'light', child: Text(context.tr('theme_light'))),
              DropdownMenuItem(value: 'dark', child: Text(context.tr('theme_dark'))),
            ],
            onChanged: (v) => st.update((x) => x.theme = v ?? 'system'),
          ),
        ),

        SectionTitle('🤖 ${context.tr('ai_section')}'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DropdownButtonFormField<String>(
            initialValue: provider,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.tr('ai_provider')),
            items: [
              for (final p in AiProviders.all) DropdownMenuItem(value: p, child: Text(AiProviders.labels[p] ?? p)),
            ],
            onChanged: (v) {
              setState(() {
                _models = [];
                _aiStatus = null;
              });
              st.update((x) => x.aiProvider = v ?? AiProviders.none);
            },
          ),
        ),
        if (provider != AiProviders.none) ...[
          if (provider == AiProviders.custom)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _SyncedField(
                key: const ValueKey('custom-base'),
                initial: st.customBaseUrl,
                label: context.tr('base_url'),
                hint: 'https://…/v1',
                onChanged: (v) => st.update((x) => x.customBaseUrl = v.trim()),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _SyncedField(
              key: ValueKey('key-$provider'),
              initial: st.aiKey,
              label: context.tr('api_key'),
              hint: AiProviders.keyHelp[provider],
              obscure: true,
              onChanged: (v) => st.update((x) => x.aiKeys[x.aiProvider] = v.trim()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: models.isEmpty
                ? _SyncedField(
                    key: ValueKey('model-$provider'),
                    initial: st.aiModel,
                    label: context.tr('model'),
                    hint: context.tr('model_hint'),
                    onChanged: (v) => st.update((x) => x.aiModels[x.aiProvider] = v.trim()),
                  )
                : DropdownButtonFormField<String>(
                    initialValue: st.aiModel.isEmpty ? null : st.aiModel,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: context.tr('model'), helperText: context.tr('model_hint')),
                    items: [for (final m in models) DropdownMenuItem(value: m, child: Text(m, overflow: TextOverflow.ellipsis))],
                    onChanged: (v) => st.update((x) => x.aiModels[x.aiProvider] = v ?? ''),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(spacing: 8, children: [
              OutlinedButton.icon(
                onPressed: _loadingModels ? null : _loadModels,
                icon: _loadingModels
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.download),
                label: Text(context.tr('load_models')),
              ),
              OutlinedButton.icon(
                onPressed: _testingAi ? null : _testAi,
                icon: _testingAi
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.check_circle_outline),
                label: Text(context.tr('test_key')),
              ),
            ]),
          ),
          if (_aiStatus != null)
            Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0), child: Text(_aiStatus!, style: const TextStyle(fontSize: 12.5))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Text(context.tr('key_privacy'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
          ),
          SectionTitle(context.tr('ai_features')),
          SwitchListTile(value: st.aiQuery, title: Text(context.tr('ai_query')), onChanged: (v) => st.update((x) => x.aiQuery = v)),
          SwitchListTile(value: st.aiLink, title: Text(context.tr('ai_link')), onChanged: (v) => st.update((x) => x.aiLink = v)),
          SwitchListTile(value: st.aiHtml, title: Text(context.tr('ai_html')), onChanged: (v) => st.update((x) => x.aiHtml = v)),
          SwitchListTile(value: st.aiVerify, title: Text(context.tr('ai_verify')), onChanged: (v) => st.update((x) => x.aiVerify = v)),
          SwitchListTile(value: st.aiVerdict, title: Text(context.tr('ai_verdict_toggle')), onChanged: (v) => st.update((x) => x.aiVerdict = v)),
          SwitchListTile(
            value: st.aiDeep,
            title: Text(context.tr('ai_deep_toggle')),
            subtitle: Text(context.tr('ai_deep_note'), style: const TextStyle(fontSize: 12)),
            onChanged: provider == AiProviders.gemini ? (v) => st.update((x) => x.aiDeep = v) : null,
          ),
        ],

        SectionTitle('🌐 ${context.tr('web_section')}'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _SyncedField(
            key: const ValueKey('serper'),
            initial: st.serperKey,
            label: context.tr('serper_key'),
            hint: context.tr('serper_note'),
            obscure: true,
            onChanged: (v) => st.update((x) => x.serperKey = v.trim()),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(children: [
            OutlinedButton.icon(
              onPressed: _testingSerper || !st.hasSerper ? null : _testSerper,
              icon: _testingSerper
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check_circle_outline),
              label: Text(context.tr('test_key')),
            ),
            const SizedBox(width: 10),
            if (_serperStatus != null) Expanded(child: Text(_serperStatus!, style: const TextStyle(fontSize: 12.5))),
          ]),
        ),

        SectionTitle('🔎 ${context.tr('search_section')}'),
        SwitchListTile(value: st.defaultDeep, title: Text(context.tr('default_deep')), onChanged: (v) => st.update((x) => x.defaultDeep = v)),
        SwitchListTile(
            value: st.searchAllCategories,
            title: Text(context.tr('search_all_cat')),
            onChanged: (v) => st.update((x) => x.searchAllCategories = v)),
        _slider(context, context.tr('timeout'), st.timeoutSec, 5, 30, (v) => st.update((x) => x.timeoutSec = v)),
        _slider(context, context.tr('max_sites'), st.maxSites, 5, 60, (v) => st.update((x) => x.maxSites = v)),
        _slider(context, context.tr('concurrency'), st.concurrency, 1, 10, (v) => st.update((x) => x.concurrency = v)),
        ListTile(
          leading: const Icon(Icons.storefront_outlined),
          title: Text(context.tr('sources')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SourcesScreen())),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: _SyncedField(
            key: const ValueKey('remote'),
            initial: st.remoteRegistryUrl,
            label: context.tr('remote_registry'),
            hint: context.tr('remote_hint'),
            onChanged: (v) => st.update((x) => x.remoteRegistryUrl = v.trim()),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(children: [
            OutlinedButton.icon(
              onPressed: st.remoteRegistryUrl.isEmpty
                  ? null
                  : () async {
                      final reg = context.read<SiteRegistry>();
                      await reg.refreshRemote(st.remoteRegistryUrl, st.makeNet());
                      if (context.mounted && reg.remoteStatus != null) toast(context, reg.remoteStatus!);
                    },
              icon: const Icon(Icons.cloud_download_outlined),
              label: Text(context.tr('load_now')),
            ),
          ]),
        ),
        const Divider(height: 32),
        ListTile(
          leading: const Icon(Icons.cleaning_services_outlined),
          title: Text(context.tr('clear_cache')),
          onTap: () {
            SearchOrchestrator.clearCache();
            toast(context, context.trr('cache_cleared'));
          },
        ),
        ListTile(
          leading: const Icon(Icons.upload_outlined),
          title: Text(context.tr('export_settings')),
          onTap: () => copyText(context, st.exportJson()),
        ),
        ListTile(
          leading: const Icon(Icons.download_outlined),
          title: Text(context.tr('import_settings')),
          onTap: _import,
        ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(context.tr('about')),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen())),
        ),
        const SizedBox(height: 40),
      ]),
    );
  }

  Widget _slider(BuildContext context, String label, int value, int min, int max, ValueChanged<int> onChanged) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          Expanded(flex: 3, child: Text(label)),
          Expanded(
            flex: 4,
            child: Slider(
              value: value.clamp(min, max).toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: max - min,
              label: '$value',
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
          SizedBox(width: 28, child: Text('$value', textAlign: TextAlign.end)),
        ]),
      );
}

/// নিজের controller সহ টেক্সট ফিল্ড — প্রতিবার টাইপে সেভ হয়।
class _SyncedField extends StatefulWidget {
  final String initial;
  final String label;
  final String? hint;
  final bool obscure;
  final ValueChanged<String> onChanged;
  const _SyncedField({
    super.key,
    required this.initial,
    required this.label,
    required this.onChanged,
    this.hint,
    this.obscure = false,
  });

  @override
  State<_SyncedField> createState() => _SyncedFieldState();
}

class _SyncedFieldState extends State<_SyncedField> {
  late final TextEditingController _c = TextEditingController(text: widget.initial);
  late bool _hidden = widget.obscure;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        obscureText: _hidden,
        autocorrect: false,
        enableSuggestions: !widget.obscure,
        onChanged: widget.onChanged,
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.hint,
          helperMaxLines: 3,
          suffixIcon: widget.obscure
              ? IconButton(
                  icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _hidden = !_hidden),
                )
              : IconButton(
                  icon: const Icon(Icons.content_paste, size: 20),
                  onPressed: () async {
                    final d = await Clipboard.getData(Clipboard.kTextPlain);
                    final t = d?.text?.trim();
                    if (t != null && t.isNotEmpty) {
                      _c.text = t;
                      widget.onChanged(t);
                    }
                  },
                ),
        ),
      );
}
