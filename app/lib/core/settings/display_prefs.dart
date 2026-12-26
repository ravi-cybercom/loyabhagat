import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

/// How the app looks on this device. Kept on the device, not in the user's
/// account, so a shared computer and a phone can differ.
class DisplayPrefs {
  const DisplayPrefs({
    this.themeMode = ThemeMode.system,
    this.menuFolded = false,
  });

  final ThemeMode themeMode;

  /// The side menu shows only icons.
  final bool menuFolded;

  static const _theme = 'display.theme';
  static const _folded = 'display.menuFolded';

  /// Reads what was saved. A device that blocks storage gets the defaults.
  static Future<DisplayPrefs> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final theme = p.getString(_theme);
      return DisplayPrefs(
        themeMode: ThemeMode.values.firstWhere(
          (m) => m.name == theme,
          orElse: () => ThemeMode.system,
        ),
        menuFolded: p.getBool(_folded) ?? false,
      );
    } on Object {
      return const DisplayPrefs();
    }
  }

  Future<void> save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_theme, themeMode.name);
      await p.setBool(_folded, menuFolded);
    } on Object {
      // The choice still holds until the app is closed.
    }
  }
}

/// What was saved, read before the app starts so the first frame already has
/// the right theme.
final savedDisplayPrefsProvider = Provider<DisplayPrefs>(
  (ref) => const DisplayPrefs(),
);

class DisplayPrefsNotifier extends Notifier<DisplayPrefs> {
  @override
  DisplayPrefs build() => ref.watch(savedDisplayPrefsProvider);

  Future<void> setTheme(ThemeMode mode) =>
      _set(DisplayPrefs(themeMode: mode, menuFolded: state.menuFolded));

  Future<void> setMenuFolded(bool folded) =>
      _set(DisplayPrefs(themeMode: state.themeMode, menuFolded: folded));

  Future<void> _set(DisplayPrefs next) {
    state = next;
    return next.save();
  }
}

final displayPrefsProvider =
    NotifierProvider<DisplayPrefsNotifier, DisplayPrefs>(
      DisplayPrefsNotifier.new,
    );
