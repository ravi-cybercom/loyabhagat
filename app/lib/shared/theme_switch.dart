import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/settings/display_prefs.dart';
import '../l10n/generated/app_localizations.dart';

/// One tap between the light and the dark theme.
class ThemeButton extends ConsumerWidget {
  const ThemeButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      key: const Key('theme-button'),
      tooltip: dark ? l10n.themeSwitchToLight : l10n.themeSwitchToDark,
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, animation) => RotationTransition(
          turns: Tween(begin: 0.75, end: 1.0).animate(animation),
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: Icon(
          dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          key: ValueKey(dark),
        ),
      ),
      onPressed: () => ref
          .read(displayPrefsProvider.notifier)
          .setTheme(dark ? ThemeMode.light : ThemeMode.dark),
    );
  }
}

/// Light, dark, or whatever the device uses.
class ThemePicker extends ConsumerWidget {
  const ThemePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return SegmentedButton<ThemeMode>(
      key: const Key('theme-picker'),
      showSelectedIcon: false,
      segments: [
        for (final (mode, label) in [
          (ThemeMode.light, l10n.themeLight),
          (ThemeMode.dark, l10n.themeDark),
          (ThemeMode.system, l10n.themeSystem),
        ])
          ButtonSegment(value: mode, label: Text(label)),
      ],
      selected: {ref.watch(displayPrefsProvider.select((p) => p.themeMode))},
      onSelectionChanged: (s) =>
          ref.read(displayPrefsProvider.notifier).setTheme(s.first),
    );
  }
}
