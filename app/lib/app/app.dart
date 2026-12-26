import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/settings/display_prefs.dart';
import '../l10n/generated/app_localizations.dart';
import '../shared/layout.dart';
import 'router.dart';
import 'theme.dart';

class LoyaBhagatApp extends ConsumerWidget {
  const LoyaBhagatApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(displayPrefsProvider.select((p) => p.themeMode)),
      // A mouse needs smaller targets than a finger.
      builder: (context, child) => isWide(context)
          ? Theme(
              data: Theme.of(context).brightness == Brightness.dark
                  ? AppTheme.desktopDark
                  : AppTheme.desktopLight,
              child: child!,
            )
          : child!,
      routerConfig: ref.watch(routerProvider),
      scrollBehavior: const _AppScrollBehavior(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}

/// Lets a mouse drag lists as a finger does. Without it, rows that scroll
/// sideways and pull-to-refresh cannot be reached with a mouse.
class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
  };
}

/// Shown when the build has no backend settings.
class ConfigMissingApp extends StatelessWidget {
  const ConfigMissingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.light(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) {
          final l10n = AppLocalizations.of(context);
          return Scaffold(
            appBar: AppBar(title: Text(l10n.configMissingTitle)),
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(l10n.configMissingBody),
            ),
          );
        },
      ),
    );
  }
}
