import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/offer.dart';
import '../services/site_registry.dart';
import '../services/text_utils.dart';
import '../state/watchlist_state.dart';
import '../widgets/common.dart';
import 'add_site_screen.dart';

class OfferDetailScreen extends StatelessWidget {
  final Offer offer;
  const OfferDetailScreen({super.key, required this.offer});

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final cs = Theme.of(context).colorScheme;
    final registry = context.watch<SiteRegistry>();
    final host = TextUtils.hostOf(o.url);
    final unknownSite = (o.source == 'web' || o.source == 'shopping' || o.source == 'ai_deep') &&
        registry.byHost(host) == null &&
        !host.contains('google.');

    Widget row(String k, String v, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 110, child: Text(k, style: TextStyle(color: cs.outline))),
            Expanded(child: Text(v, style: TextStyle(fontWeight: FontWeight.w600, color: color))),
          ]),
        );

    final sourceLabel = switch (o.source) {
      'web' => 'Google search',
      'shopping' => 'Google Shopping',
      'ai_deep' => 'AI Deep Search',
      'reference' => context.tr('reference'),
      _ => o.siteName,
    };

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('offer_detail'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (o.imageUrl != null) Center(child: NetImage(o.imageUrl, size: 180)),
        const SizedBox(height: 12),
        Text(o.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              row(context.tr('site'), o.siteName),
              row(context.tr('price'), o.hasPrice ? bdt(context, o.price) : '—', color: const Color(0xFFB45309)),
              if (o.oldPrice != null) row(context.tr('old_price'), bdt(context, o.oldPrice)),
              if (o.discountPercent != null) row(context.tr('discount'), '${o.discountPercent}%'),
              if (o.isRange) row(context.tr('price_range'), '✓'),
              row(context.tr('stock'), context.tr(o.inStock ? 'in_stock' : 'out_of_stock'),
                  color: o.inStock ? cs.primary : cs.error),
              row(context.tr('match'), '${(o.matchScore * 100).round()}%'),
              row(context.tr('source'), sourceLabel),
              if (o.aiReason != null && o.aiReason!.isNotEmpty) row(context.tr('ai_reason'), o.aiReason!),
              if (o.suspicious) row('⚠️', context.tr('suspicious'), color: cs.error),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        SelectableText(o.url, style: TextStyle(fontSize: 12, color: cs.outline)),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () => openLink(context, o.url),
          icon: const Icon(Icons.open_in_new),
          label: Text(context.tr('open_shop')),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => copyText(context, o.url),
              icon: const Icon(Icons.copy),
              label: Text(context.tr('copy_link')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => shareWhatsApp(context, o),
              icon: const Icon(Icons.share),
              label: Text(context.tr('share_whatsapp')),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            final msg = context.trr('added_watch');
            await context.read<WatchlistState>().add(query: o.title, title: o.title, current: o);
            if (context.mounted) toast(context, msg);
          },
          icon: const Icon(Icons.star_outline),
          label: Text(context.tr('add_watch')),
        ),
        if (unknownSite) ...[
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.add_business_outlined),
              title: Text(context.tr('add_site_found')),
              subtitle: Text(host),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => AddSiteScreen(prefillUrl: 'https://$host', prefillName: o.siteName)),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}
