import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/web_setup.dart';
import 'core/auth/auth_providers.dart';
import 'core/config/env.dart';
import 'core/settings/display_prefs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configureForWeb();
  // List the bundled font's licence with the other open-source licences.
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Mukta Vaani'], text);
  });
  final openedAt = kIsWeb ? Uri.base : null;
  final displayPrefs = await DisplayPrefs.load();
  final env = AppEnv.fromDefines();

  if (!env.isConfigured) {
    runApp(const ConfigMissingApp());
    return;
  }

  await Supabase.initialize(
    url: env.supabaseUrl,
    publishableKey: env.supabasePublishableKey,
  );
  runApp(
    ProviderScope(
      overrides: [
        openedAtProvider.overrideWithValue(openedAt),
        savedDisplayPrefsProvider.overrideWithValue(displayPrefs),
      ],
      child: const LoyaBhagatApp(),
    ),
  );
}
