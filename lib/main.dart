import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'services/net.dart';
import 'services/site_registry.dart';
import 'services/storage.dart';
import 'state/history_state.dart';
import 'state/search_state.dart';
import 'state/settings_state.dart';
import 'state/watchlist_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.init();

  final settings = SettingsState()..load();
  final registry = SiteRegistry();
  await registry.load();
  final history = HistoryState()..load();
  final watchlist = WatchlistState()..load();

  // রিমোট sites.json থাকলে ব্যাকগ্রাউন্ডে আপডেট
  if (settings.remoteRegistryUrl.trim().isNotEmpty) {
    registry.refreshRemote(settings.remoteRegistryUrl, Net());
  }

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: registry),
      ChangeNotifierProvider.value(value: history),
      ChangeNotifierProvider.value(value: watchlist),
      ChangeNotifierProvider(create: (_) => SearchState()),
    ],
    child: const SostaKoiApp(),
  ));
}
