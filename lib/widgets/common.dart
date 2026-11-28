import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../models/offer.dart';
import '../services/price_parser.dart';

/// দাম দেখানোর হেল্পার।
String bdt(BuildContext context, double? v) => PriceParser.formatBdt(v, bangla: context.bangla);

Future<void> openLink(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  final errText = context.trr('error');
  try {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(errText)));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(errText)));
  }
}

Future<void> copyText(BuildContext context, String text) async {
  final messenger = ScaffoldMessenger.of(context);
  final msg = context.trr('copied');
  await Clipboard.setData(ClipboardData(text: text));
  messenger.showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 1)));
}

Future<void> shareWhatsApp(BuildContext context, Offer o) {
  final text = '${o.title}\n${PriceParser.formatBdt(o.price)} — ${o.siteName}\n${o.url}\n(সস্তা কই? অ্যাপ থেকে)';
  return openLink(context, 'https://wa.me/?text=${Uri.encodeComponent(text)}');
}

void toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

/// সাইটের নামের প্রথম অক্ষর দিয়ে ছোট লোগো।
class SiteAvatar extends StatelessWidget {
  final String name;
  final double size;
  const SiteAvatar(this.name, {super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final palette = [
      const Color(0xFF1B5E20), const Color(0xFF0D47A1), const Color(0xFF6A1B9A), const Color(0xFFAD1457),
      const Color(0xFFE65100), const Color(0xFF00695C), const Color(0xFF4E342E), const Color(0xFF283593),
    ];
    final c = palette[name.codeUnits.fold<int>(0, (a, b) => a + b) % palette.length];
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(size / 3.5)),
      child: Text(letter, style: TextStyle(color: c, fontWeight: FontWeight.bold, fontSize: size * 0.45)),
    );
  }
}

class SmallChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  const SmallChip(this.label, {super.key, required this.color, this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 3)],
          Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
        ]),
      );
}

class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
      );
}

/// নেটওয়ার্ক ছবি — লোড না হলে আইকন।
class NetImage extends StatelessWidget {
  final String? url;
  final double size;
  const NetImage(this.url, {super.key, this.size = 56});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(Icons.shopping_bag_outlined, color: Theme.of(context).colorScheme.outline),
    );
    final u = url;
    if (u == null || u.isEmpty || !u.startsWith('http')) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        u,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }
}
