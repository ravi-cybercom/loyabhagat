import 'package:material_ui/material_ui.dart';

/// Material 3 theme. Saffron seed colour; large touch targets for users of
/// all ages. Fonts and the full design system come in Phase 3 (UI/UX).
abstract final class AppTheme {
  static const _seed = Color(0xFFE65100); // saffron

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        centerTitle: false,
      ),
    );
  }
}
