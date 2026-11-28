import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../l10n/strings.dart';
import '../models/offer.dart';
import '../models/search_progress.dart';
import 'common.dart';

/// রেজাল্ট লিস্টের একটি অফার।
class OfferTile extends StatelessWidget {
  final Offer offer;
  final bool isCheapest;
  final VoidCallback onTap;
  const OfferTile({super.key, required this.offer, required this.onTap, this.isCheapest = false});

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      shape: isCheapest
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.saffron, width: 2))
          : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            o.imageUrl != null ? NetImage(o.imageUrl, size: 56) : SiteAvatar(o.siteName, size: 56),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(o.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(o.siteName, style: TextStyle(color: cs.primary, fontSize: 12.5)),
                const SizedBox(height: 4),
                Wrap(spacing: 4, runSpacing: 4, children: [
                  SmallChip('${context.tr('match')} ${(o.matchScore * 100).round()}%',
                      color: o.group == MatchGroup.exact ? cs.primary : cs.outline),
                  if (!o.inStock) SmallChip(context.tr('out_of_stock'), color: AppColors.danger),
                  if (o.aiVerified) SmallChip('AI', color: const Color(0xFF6A1B9A), icon: Icons.auto_awesome),
                  if (o.source == 'reference') SmallChip(context.tr('reference'), color: const Color(0xFF0D47A1)),
                  if (o.source == 'web' || o.source == 'shopping')
                    SmallChip('Web', color: const Color(0xFF00695C), icon: Icons.public),
                  if (o.suspicious) SmallChip(context.tr('suspicious'), color: AppColors.danger),
                ]),
              ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(o.hasPrice ? bdt(context, o.price) : '—',
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: isCheapest ? AppColors.saffronDark : cs.onSurface)),
              if (o.oldPrice != null)
                Text(bdt(context, o.oldPrice),
                    style: TextStyle(
                        fontSize: 11.5, color: cs.outline, decoration: TextDecoration.lineThrough)),
              if (o.discountPercent != null)
                Text('-${o.discountPercent}%', style: const TextStyle(fontSize: 11.5, color: AppColors.saffronDark)),
              if (o.isRange) Text(context.tr('price_range'), style: TextStyle(fontSize: 10.5, color: cs.outline)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// উপরের বড় "সবচেয়ে কম দাম" কার্ড।
class CheapestCard extends StatelessWidget {
  final SearchProgress p;
  final double? referencePrice;
  final VoidCallback onDetails;
  const CheapestCard({super.key, required this.p, required this.onDetails, this.referencePrice});

  @override
  Widget build(BuildContext context) {
    final c = p.cheapest!;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final savings = <String>[];
    final second = p.secondCheapest;
    if (second != null && second.price! > c.price!) {
      savings.add('${bdt(context, second.price! - c.price!)} ${context.tr('cheaper_than_second')} (${second.siteName})');
    }
    if (p.median != null && p.median! > c.price!) {
      savings.add('${bdt(context, p.median! - c.price!)} ${context.tr('vs_median')}');
    }
    if (referencePrice != null && referencePrice! > c.price!) {
      savings.add('${bdt(context, referencePrice! - c.price!)} ${context.tr('vs_reference')}');
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: dark
              ? [const Color(0xFF3A2A05), const Color(0xFF1F2A1F)]
              : [const Color(0xFFFFF4DC), const Color(0xFFFFE2A8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: AppColors.saffron, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.emoji_events, color: AppColors.saffronDark),
            const SizedBox(width: 6),
            Text(context.tr('cheapest'),
                style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.saffronDark, fontSize: 15)),
            const Spacer(),
            if (c.aiVerified) SmallChip(context.tr('ai_used'), color: const Color(0xFF6A1B9A), icon: Icons.auto_awesome),
          ]),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            c.imageUrl != null ? NetImage(c.imageUrl, size: 64) : SiteAvatar(c.siteName, size: 64),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(bdt(context, c.price), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                if (c.oldPrice != null)
                  Text('${bdt(context, c.oldPrice)}  -${c.discountPercent ?? 0}%',
                      style: const TextStyle(decoration: TextDecoration.lineThrough, fontSize: 12.5)),
                Text(c.siteName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
              ]),
            ),
          ]),
          if (savings.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final s in savings)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(children: [
                  const Icon(Icons.savings_outlined, size: 16, color: Color(0xFF1B5E20)),
                  const SizedBox(width: 6),
                  Expanded(child: Text(s, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                ]),
              ),
          ],
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.seed),
                onPressed: () => openLink(context, c.url),
                icon: const Icon(Icons.open_in_new),
                label: Text(context.tr('open_shop')),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(onPressed: () => copyText(context, c.url), icon: const Icon(Icons.copy)),
            IconButton.outlined(onPressed: onDetails, icon: const Icon(Icons.info_outline)),
          ]),
          const SizedBox(height: 6),
          Text(context.tr('verify_note'), style: const TextStyle(fontSize: 11)),
        ]),
      ),
    );
  }
}

/// দামের ইতিহাসের ছোট লাইন চার্ট (কোনো প্যাকেজ ছাড়া)।
class Sparkline extends StatelessWidget {
  final List<double> values;
  final double height;
  const Sparkline(this.values, {super.key, this.height = 80});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _SparkPainter(values, Theme.of(context).colorScheme.primary)),
      );
}

class _SparkPainter extends CustomPainter {
  final List<double> v;
  final Color color;
  _SparkPainter(this.v, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (v.isEmpty) return;
    final minV = v.reduce((a, b) => a < b ? a : b);
    final maxV = v.reduce((a, b) => a > b ? a : b);
    final range = (maxV - minV).abs() < 1 ? 1.0 : (maxV - minV);
    Offset pt(int i) {
      final x = v.length == 1 ? size.width / 2 : i * size.width / (v.length - 1);
      final y = size.height - 8 - ((v[i] - minV) / range) * (size.height - 16);
      return Offset(x, y);
    }

    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < v.length; i++) {
      path.lineTo(pt(i).dx, pt(i).dy);
    }
    final fill = Path.from(path)
      ..lineTo(pt(v.length - 1).dx, size.height)
      ..lineTo(pt(0).dx, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.12));
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round);
    for (var i = 0; i < v.length; i++) {
      canvas.drawCircle(pt(i), 3.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _SparkPainter old) => old.v != v || old.color != color;
}
