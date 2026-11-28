import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../l10n/strings.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('about'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Center(child: Icon(Icons.local_offer, size: 64, color: AppColors.saffron)),
        const SizedBox(height: 8),
        Center(
          child: Text(context.tr('app_name'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        ),
        Center(child: Text('${context.tr('version')} 1.0.0')),
        const SizedBox(height: 20),
        Text(context.tr('about_text'), style: const TextStyle(height: 1.5)),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text('⚠️ ${context.tr('disclaimer')}', style: const TextStyle(height: 1.5)),
          ),
        ),
        const SizedBox(height: 12),
        Text('🔒 ${context.tr('key_privacy')}'),
        const SizedBox(height: 24),
        Center(child: Text(context.tr('made_by'), style: TextStyle(color: Theme.of(context).colorScheme.outline))),
      ]),
    );
  }
}
