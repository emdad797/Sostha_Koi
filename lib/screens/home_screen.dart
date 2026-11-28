import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app.dart';
import '../l10n/strings.dart';
import '../models/product_query.dart';
import '../services/ai/ai_json.dart';
import '../services/ai/ai_tasks.dart';
import '../services/text_utils.dart';
import '../services/site_registry.dart';
import '../state/history_state.dart';
import '../state/search_state.dart';
import '../state/settings_state.dart';
import '../widgets/common.dart';
import 'history_screen.dart';
import 'results_screen.dart';
import 'settings_screen.dart';
import 'watchlist_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _ctrl = TextEditingController();
  bool? _deep;
  bool _newOnly = true;
  bool _officialOnly = false;
  double? _minBudget;
  double? _maxBudget;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get deep => _deep ?? context.read<SettingsState>().defaultDeep;

  ProductQuery _withFilters(ProductQuery q) {
    q.newOnly = _newOnly;
    q.officialOnly = _officialOnly;
    q.minBudget = _minBudget;
    q.maxBudget = _maxBudget;
    return q;
  }

  void _go(ProductQuery q) {
    FocusScope.of(context).unfocus();
    final settings = context.read<SettingsState>();
    context.read<SearchState>().start(
          _withFilters(q),
          deep: deep,
          settings: settings,
          registry: context.read<SiteRegistry>(),
          history: context.read<HistoryState>(),
        );
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ResultsScreen()));
  }

  Future<void> _searchText(String raw) async {
    final text = raw.trim();
    if (text.isEmpty) {
      toast(context, context.trr('empty_query'));
      return;
    }
    final url = TextUtils.firstUrlIn(text);
    final settings = context.read<SettingsState>();
    if (url != null && TextUtils.looksLikeImageUrl(url) && settings.hasSerper) {
      // ছবির লিংক: Google Lens দিয়ে পণ্যের নাম বের করা
      final net = settings.makeNet();
      final web = settings.makeWeb(net);
      try {
        final title = await web?.lensTitle(url);
        if (!mounted) return;
        if (title != null && title.isNotEmpty) {
          _ctrl.text = title;
          _go(ProductQuery(inputType: 'photo', rawText: title));
          return;
        }
      } catch (_) {}
    }
    if (!mounted) return;
    if (url != null) {
      _go(ProductQuery(inputType: 'link', sourceUrl: url));
    } else {
      _go(ProductQuery(inputType: 'text', rawText: text));
    }
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final t = data?.text?.trim() ?? '';
    if (t.isEmpty) {
      toast(context, context.trr('clipboard_empty'));
      return;
    }
    _ctrl.text = t;
    await _searchText(t);
  }

  void _needAiDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(L.tr('need_ai_key', context.read<SettingsState>().bangla)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.tr('cancel', context.read<SettingsState>().bangla))),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
            },
            child: Text(L.tr('open_settings', context.read<SettingsState>().bangla)),
          ),
        ],
      ),
    );
  }

  Future<void> _photo() async {
    final settings = context.read<SettingsState>();
    if (!settings.hasAi) {
      _needAiDialog();
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera),
            title: Text(L.tr('camera', settings.bangla)),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: Text(L.tr('gallery', settings.bangla)),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ]),
      ),
    );
    if (source == null) return;
    XFile? file;
    try {
      file = await ImagePicker().pickImage(source: source, maxWidth: 1024, imageQuality: 80);
    } catch (e) {
      if (mounted) toast(context, '${L.tr('error', settings.bangla)}: $e');
      return;
    }
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    final lower = file.path.toLowerCase();
    final mime = lower.endsWith('.png')
        ? 'image/png'
        : lower.endsWith('.webp')
            ? 'image/webp'
            : 'image/jpeg';
    if (!mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(children: [
          const CircularProgressIndicator(),
          const SizedBox(width: 16),
          Expanded(child: Text(L.tr('identifying', settings.bangla))),
        ]),
      ),
    );
    Map<String, dynamic>? r;
    String? err;
    try {
      final ai = settings.makeAiTasks(settings.makeNet());
      r = await ai!.identifyImage(bytes, mime);
    } catch (e) {
      err = e.toString();
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    if (r == null || AiJson.str(r['product_name']) == null) {
      toast(context, '${L.tr('error', settings.bangla)}: ${err ?? ''}');
      return;
    }
    final result = r;
    final nameCtrl = TextEditingController(text: AiJson.str(result['product_name']));
    final conf = (result['confidence'] as num?)?.toDouble();
    final confirmed = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L.tr('confirm_product', settings.bangla)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(bytes, height: 140, fit: BoxFit.cover)),
          const SizedBox(height: 12),
          TextField(controller: nameCtrl, maxLines: 2, decoration: InputDecoration(helperText: L.tr('confirm_hint', settings.bangla))),
          if (conf != null) ...[
            const SizedBox(height: 8),
            Text('${L.tr('confidence', settings.bangla)}: ${(conf * 100).round()}%'),
          ],
          if (AiJson.str(result['notes_bn']) != null) ...[
            const SizedBox(height: 4),
            Text(AiJson.str(result['notes_bn'])!, style: const TextStyle(fontSize: 12.5)),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.tr('cancel', settings.bangla))),
          FilledButton(onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim()), child: Text(L.tr('search', settings.bangla))),
        ],
      ),
    );
    if (confirmed == null || confirmed.isEmpty || !mounted) return;
    _ctrl.text = confirmed;
    final edited = confirmed != AiJson.str(result['product_name']);
    final cat = AiJson.str(result['category']);
    _go(ProductQuery(
      inputType: 'photo',
      rawText: confirmed,
      brand: AiJson.str(result['brand']),
      model: AiJson.str(result['model']),
      variant: AiJson.str(result['variant']),
      category: (cat != null && kCategories.contains(cat)) ? cat : null,
      searchQueries: edited ? [] : AiJson.strList(result['search_queries']).take(4).toList(),
      aiUsed: true,
      prepared: !edited,
    ));
  }

  Future<void> _refineSheet() async {
    final b = context.read<SettingsState>().bangla;
    final minCtrl = TextEditingController(text: _minBudget?.round().toString() ?? '');
    final maxCtrl = TextEditingController(text: _maxBudget?.round().toString() ?? '');
    var newOnly = _newOnly;
    var official = _officialOnly;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SwitchListTile(value: newOnly, onChanged: (v) => setS(() => newOnly = v), title: Text(L.tr('new_only', b))),
            SwitchListTile(value: official, onChanged: (v) => setS(() => official = v), title: Text(L.tr('official_only', b))),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: minCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: L.tr('min_budget', b)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: maxCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: L.tr('max_budget', b)),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  setState(() {
                    _newOnly = newOnly;
                    _officialOnly = official;
                    _minBudget = double.tryParse(TextUtils.bnToEnDigits(minCtrl.text.trim()));
                    _maxBudget = double.tryParse(TextUtils.bnToEnDigits(maxCtrl.text.trim()));
                  });
                  Navigator.pop(ctx);
                },
                child: Text(L.tr('apply', b)),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsState>();
    final history = context.watch<HistoryState>();
    final cs = Theme.of(context).colorScheme;
    final filtersOn = !_newOnly || _officialOnly || _minBudget != null || _maxBudget != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('app_name'), style: const TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: context.tr('watchlist'),
            icon: const Icon(Icons.star_outline),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WatchlistScreen())),
          ),
          IconButton(
            tooltip: context.tr('history'),
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
          ),
          IconButton(
            tooltip: context.tr('settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(colors: [AppColors.seed, AppColors.seed.withValues(alpha: 0.8)]),
              ),
              child: Row(children: [
                const Icon(Icons.local_offer, color: AppColors.saffron, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(context.tr('tagline'),
                      style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _ctrl,
              minLines: 1,
              maxLines: 3,
              textInputAction: TextInputAction.search,
              onSubmitted: _searchText,
              style: const TextStyle(fontSize: 16.5),
              decoration: InputDecoration(
                hintText: context.tr('search_hint'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () => _ctrl.clear(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                  onPressed: () => _searchText(_ctrl.text),
                  icon: const Icon(Icons.search),
                  label: Text(context.tr('search'), style: const TextStyle(fontSize: 16)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                  onPressed: _photo,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(context.tr('photo')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                  onPressed: _paste,
                  icon: const Icon(Icons.content_paste),
                  label: Text(context.tr('paste')),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(context.tr('quick')), icon: const Icon(Icons.bolt)),
                    ButtonSegment(value: true, label: Text(context.tr('deep')), icon: const Icon(Icons.travel_explore)),
                  ],
                  selected: {deep},
                  onSelectionChanged: (s) => setState(() => _deep = s.first),
                ),
              ),
              const SizedBox(width: 8),
              Badge(
                isLabelVisible: filtersOn,
                child: IconButton.filledTonal(
                  tooltip: context.tr('refine'),
                  onPressed: _refineSheet,
                  icon: const Icon(Icons.tune),
                ),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text(context.tr(deep ? 'deep_desc' : 'quick_desc'),
                  style: TextStyle(fontSize: 12.5, color: cs.outline)),
            ),
            if (!settings.hasAi)
              Card(
                margin: const EdgeInsets.only(top: 14),
                child: ListTile(
                  leading: const Icon(Icons.auto_awesome, color: Color(0xFF6A1B9A)),
                  title: Text(context.tr('need_ai_key'), style: const TextStyle(fontSize: 13.5)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                ),
              ),
            if (history.recentQueries.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(context.tr('recent'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final q in history.recentQueries)
                  ActionChip(
                    avatar: const Icon(Icons.history, size: 16),
                    label: Text(q.length > 30 ? '${q.substring(0, 30)}…' : q),
                    onPressed: () {
                      _ctrl.text = q;
                      _searchText(q);
                    },
                  ),
              ]),
            ],
            const SizedBox(height: 18),
            Text(context.tr('coming_soon'), style: TextStyle(fontWeight: FontWeight.bold, color: cs.outline)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, children: [
              Chip(avatar: const Icon(Icons.qr_code_scanner, size: 16), label: Text(context.tr('barcode'))),
              Chip(avatar: const Icon(Icons.mic_none, size: 16), label: Text(context.tr('voice'))),
              Chip(avatar: const Icon(Icons.share, size: 16), label: Text(context.tr('share_in'))),
            ]),
          ],
        ),
      ),
    );
  }
}
