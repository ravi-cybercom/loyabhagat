import 'package:material_ui/material_ui.dart';

/// Loya Bhagat's design tokens and Material theme.
///
/// Direction: every screen reads like a page of the sansthan's register.
/// Names come first with the register number beside them; surfaces are a
/// near-grey with a faint sandalwood warmth (OKLCH hue 70, chroma 0.002 to
/// 0.008), so the content brings the colour; saffron is the one accent and
/// marks only the primary action, the selection or the number that matters.
/// One family (Mukta Vaani) sets English and Gujarati; five sizes.
abstract final class AppTheme {
  static ThemeData light() => _build(AppColors.light);

  static ThemeData dark() => _build(AppColors.dark);

  /// The same looks with the sizes of a computer screen.
  static final desktopLight = _build(AppColors.light, desktop: true);
  static final desktopDark = _build(AppColors.dark, desktop: true);

  static ThemeData _build(AppColors c, {bool desktop = false}) {
    final scheme = ColorScheme(
      brightness: c.brightness,
      primary: c.accent,
      onPrimary: c.onAccent,
      primaryContainer: c.accentContainer,
      onPrimaryContainer: c.onAccentContainer,
      secondary: c.text2,
      onSecondary: c.card,
      secondaryContainer: c.raised,
      onSecondaryContainer: c.text,
      tertiary: c.success,
      onTertiary: c.card,
      error: c.error,
      onError: c.onError,
      errorContainer: c.errorContainer,
      onErrorContainer: c.onErrorContainer,
      surface: c.page,
      onSurface: c.text,
      onSurfaceVariant: c.text2,
      surfaceDim: c.page,
      surfaceBright: c.card,
      surfaceContainerLowest: c.card,
      surfaceContainerLow: c.card,
      surfaceContainer: c.card,
      surfaceContainerHigh: c.raised,
      surfaceContainerHighest: c.raised,
      outline: c.muted,
      outlineVariant: c.hairline,
      shadow: c.shadow,
      scrim: const Color(0x66000000),
      inverseSurface: c.text,
      onInverseSurface: c.page,
      inversePrimary: c.accentContainer,
      surfaceTint: Colors.transparent,
    );
    final text = _textTheme(c);
    const control = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.control)),
    );
    // Main actions are pills, the one shape that says "tap me"; utility
    // actions (text buttons, menus) keep the quieter rounded rectangle.
    final OutlinedBorder pill = desktop ? control : const StadiumBorder();
    final buttonSize = Size(64, desktop ? 44 : 52);
    final buttonPadding = EdgeInsets.symmetric(
      horizontal: desktop ? 20 : AppSpace.lg,
    );
    final buttonText = desktop
        ? text.labelLarge!.copyWith(fontSize: 15)
        : text.labelLarge;

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: AppType.family,
      textTheme: text,
      primaryTextTheme: text,
      scaffoldBackgroundColor: c.page,
      canvasColor: c.page,
      dividerColor: c.hairline,
      hoverColor: c.accent.withValues(alpha: 0.06),
      // Pages on a computer fade; sliding a whole screen is a phone's habit.
      pageTransitionsTheme: desktop
          ? PageTransitionsTheme(
              builders: {
                for (final p in TargetPlatform.values)
                  p: const _FadePageTransition(),
              },
            )
          : null,
      splashFactory: InkSparkle.constantTurbulenceSeedSplashFactory,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      iconTheme: IconThemeData(color: c.text2, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: c.page,
        foregroundColor: c.text,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleSpacing: AppSpace.page,
        titleTextStyle: text.titleLarge,
        iconTheme: IconThemeData(color: c.text, size: 24),
        actionsIconTheme: IconThemeData(color: c.text2, size: 24),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: c.accentContainer,
        indicatorShape: const StadiumBorder(),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => text.labelSmall!.copyWith(
            color: s.contains(WidgetState.selected) ? c.text : c.muted,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            size: 24,
            color: s.contains(WidgetState.selected)
                ? c.onAccentContainer
                : c.muted,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: c.card,
        indicatorColor: c.raised,
        selectedIconTheme: IconThemeData(color: c.accent),
        unselectedIconTheme: IconThemeData(color: c.muted),
      ),
      cardTheme: CardThemeData(
        color: c.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        // One depth cue per surface: a hairline, no shadow.
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.card)),
          side: BorderSide(color: c.hairline),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: c.muted,
        textColor: c.text,
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodyMedium!.copyWith(color: c.text2),
        leadingAndTrailingTextStyle: text.bodyMedium!.copyWith(
          color: c.text2,
          fontFeatures: AppType.figures,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
        minLeadingWidth: 24,
        horizontalTitleGap: AppSpace.field,
        minVerticalPadding: AppSpace.md,
        selectedColor: c.text,
        selectedTileColor: c.raised,
        shape: const RoundedRectangleBorder(),
      ),
      dividerTheme: DividerThemeData(color: c.hairline, thickness: 1, space: 1),
      // Fields sit on the card colour with a hairline edge, so each one reads
      // as its own box even when two are stacked, and get a taller tap area.
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: c.card,
        isDense: false,
        contentPadding: EdgeInsets.symmetric(
          horizontal: AppSpace.field,
          vertical: desktop ? 14 : AppSpace.field,
        ),
        labelStyle: text.bodyLarge!.copyWith(color: c.text2),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (s) => text.bodyMedium!.copyWith(
            color: s.contains(WidgetState.error)
                ? c.error
                : s.contains(WidgetState.focused)
                ? c.accentText
                : c.text2,
          ),
        ),
        hintStyle: text.bodyLarge!.copyWith(color: c.muted),
        helperStyle: text.bodySmall,
        helperMaxLines: 3,
        errorStyle: text.bodySmall!.copyWith(color: c.error),
        errorMaxLines: 3,
        prefixIconColor: c.muted,
        suffixIconColor: c.muted,
        border: _field(c.hairlineStrong),
        enabledBorder: _field(c.hairlineStrong),
        disabledBorder: _field(c.hairline),
        focusedBorder: _field(c.accent, 2),
        errorBorder: _field(c.error),
        focusedErrorBorder: _field(c.error, 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: pill,
          textStyle: buttonText,
          elevation: 0,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: pill,
          textStyle: buttonText,
          backgroundColor: c.raised,
          foregroundColor: c.text,
          elevation: 0,
          shadowColor: Colors.transparent,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: pill,
          textStyle: buttonText,
          foregroundColor: c.text,
          side: BorderSide(color: c.hairlineStrong),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
          shape: control,
          textStyle: text.labelLarge,
          foregroundColor: c.accentText,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: Size.square(desktop ? 40 : 48),
          foregroundColor: c.text2,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        elevation: 1,
        focusElevation: 1,
        hoverElevation: 2,
        highlightElevation: 1,
        extendedTextStyle: text.labelLarge,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.card)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.card,
        selectedColor: c.accentContainer,
        disabledColor: c.raised,
        checkmarkColor: c.onAccentContainer,
        labelStyle: text.bodyMedium!.copyWith(color: c.text),
        secondaryLabelStyle: text.bodyMedium!.copyWith(
          color: c.onAccentContainer,
        ),
        side: BorderSide(color: c.hairlineStrong),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.sm - 2,
        ),
        labelPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
        iconTheme: IconThemeData(color: c.text2, size: 18),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          textStyle: WidgetStatePropertyAll(text.labelLarge),
          shape: const WidgetStatePropertyAll(control),
          side: WidgetStatePropertyAll(BorderSide(color: c.hairlineStrong)),
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) =>
                s.contains(WidgetState.selected) ? c.accentContainer : c.card,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? c.onAccentContainer
                : c.text2,
          ),
          iconColor: WidgetStatePropertyAll(c.onAccentContainer),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.onAccent : c.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.accent : c.raised,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? Colors.transparent
              : c.hairlineStrong,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(4)),
        ),
        side: BorderSide(color: c.muted, width: 1.5),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accent,
        linearTrackColor: c.raised,
        circularTrackColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.card,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.panel)),
        ),
        constraints: const BoxConstraints(minWidth: 400, maxWidth: 560),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyLarge!.copyWith(color: c.text2),
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.lg,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.lg,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: c.hairlineStrong,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.panel),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.card,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        textStyle: text.bodyLarge,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(AppRadius.control),
          ),
          side: BorderSide(color: c.hairline),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(c.card),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: const BorderRadius.all(
                Radius.circular(AppRadius.control),
              ),
              side: BorderSide(color: c.hairline),
            ),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.text,
        contentTextStyle: text.bodyLarge!.copyWith(color: c.page),
        actionTextColor: c.accentOnInverse,
        elevation: 2,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.control)),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: c.text,
          borderRadius: const BorderRadius.all(
            Radius.circular(AppRadius.small),
          ),
        ),
        textStyle: text.bodyMedium!.copyWith(color: c.page),
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: c.accent,
        textColor: c.onAccent,
        textStyle: text.labelSmall!.copyWith(fontFeatures: AppType.figures),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: c.text,
        unselectedLabelColor: c.muted,
        indicatorColor: c.accent,
        dividerColor: c.hairline,
        labelStyle: text.labelLarge,
        unselectedLabelStyle: text.labelLarge,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: c.card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.panel)),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: WidgetStatePropertyAll(c.card),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        side: WidgetStatePropertyAll(BorderSide(color: c.hairlineStrong)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: AppSpace.field),
        ),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        iconColor: c.muted,
        collapsedIconColor: c.muted,
        textColor: c.text,
        collapsedTextColor: c.text,
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
        childrenPadding: const EdgeInsets.only(bottom: AppSpace.sm),
      ),
      extensions: [c],
    );
  }

  /// A group's heading: body size, medium weight, primary text. Hierarchy
  /// comes from size and space, so headings carry no accent.
  static TextStyle? sectionStyle(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium;

  static OutlineInputBorder _field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: const BorderRadius.all(
          Radius.circular(AppRadius.control),
        ),
        borderSide: color == Colors.transparent
            ? BorderSide.none
            : BorderSide(color: color, width: width),
      );

  /// Five sizes: 12 labels, 14 secondary, 16 body, 20 titles, 28 figures.
  static TextTheme _textTheme(AppColors c) {
    TextStyle s(double size, double line, FontWeight w, Color color) =>
        TextStyle(
          fontFamily: AppType.family,
          fontSize: size,
          height: line / size,
          fontWeight: w,
          color: color,
          // Tighter tracking at heading sizes; none on body text.
          letterSpacing: size >= 28
              ? -0.4
              : size >= 20
              ? -0.2
              : 0,
          leadingDistribution: TextLeadingDistribution.even,
        );
    const r = FontWeight.w400;
    const m = FontWeight.w500;
    const b = FontWeight.w600;
    return TextTheme(
      displayLarge: s(28, 34, b, c.text),
      displayMedium: s(28, 34, b, c.text),
      displaySmall: s(28, 34, b, c.text),
      headlineLarge: s(28, 34, b, c.text),
      headlineMedium: s(28, 34, b, c.text),
      headlineSmall: s(20, 28, b, c.text),
      titleLarge: s(20, 28, b, c.text),
      titleMedium: s(16, 24, b, c.text),
      titleSmall: s(14, 20, m, c.text),
      bodyLarge: s(16, 24, r, c.text),
      bodyMedium: s(14, 20, r, c.text),
      bodySmall: s(14, 20, r, c.text2),
      labelLarge: s(16, 24, m, c.text),
      labelMedium: s(14, 20, m, c.text),
      labelSmall: s(12, 16, r, c.text2),
    );
  }
}

class _FadePageTransition extends PageTransitionsBuilder {
  const _FadePageTransition();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  );
}

/// Radius by size; inner radius = outer − border − padding.
abstract final class AppRadius {
  static const small = 8.0;
  static const control = 12.0;
  static const card = 18.0;
  static const panel = 24.0;
}

/// The spacing scale, on an 8-point grid. Use these instead of raw numbers
/// so every page keeps the same rhythm.
abstract final class AppSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;

  /// Between two stacked form fields, and around a card's content.
  static const field = 16.0;

  /// A page's left and right margin.
  static const page = 16.0;
  static const lg = 24.0;

  /// Above a new group of fields.
  static const section = 32.0;
  static const xl = 48.0;
}

abstract final class AppType {
  static const family = 'Mukta Vaani';

  /// Tabular figures for numbers that line up or change.
  static const figures = [FontFeature.tabularFigures()];
}

/// The colour ramp, built in OKLCH (hue 70) and kept on the theme so
/// widgets can reach roles Material has no slot for.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.brightness,
    required this.page,
    required this.card,
    required this.raised,
    required this.text,
    required this.text2,
    required this.muted,
    required this.hairline,
    required this.hairlineStrong,
    required this.accent,
    required this.onAccent,
    required this.accentText,
    required this.accentContainer,
    required this.onAccentContainer,
    required this.accentOnInverse,
    required this.success,
    required this.warning,
    required this.error,
    required this.onError,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.shadow,
  });

  /// Chart colours, told apart by colour-blind readers too. A chart of one
  /// measure uses only the first.
  Color get series1 => brightness == Brightness.dark
      ? const Color(0xFFD97320)
      : const Color(0xFFB64E00);
  Color get series2 => brightness == Brightness.dark
      ? const Color(0xFF3987C5)
      : const Color(0xFF1F78BE);

  static const light = AppColors(
    brightness: Brightness.light,
    page: Color(0xFFF8F6F4),
    card: Color(0xFFFEFDFC),
    raised: Color(0xFFEFECE9),
    text: Color(0xFF1E1A15),
    text2: Color(0xFF57514C),
    muted: Color(0xFF6D6863),
    hairline: Color(0x141E1A15),
    hairlineStrong: Color(0x241E1A15),
    accent: Color(0xFFB64E00),
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFFA34500),
    accentContainer: Color(0xFFFBE7D8),
    onAccentContainer: Color(0xFF8B3900),
    accentOnInverse: Color(0xFFF28E42),
    success: Color(0xFF137738),
    warning: Color(0xFF895800),
    error: Color(0xFFA83634),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFFE4E1),
    onErrorContainer: Color(0xFF862726),
    shadow: Color(0xFF1E1A15),
  );

  static const dark = AppColors(
    brightness: Brightness.dark,
    page: Color(0xFF161310),
    card: Color(0xFF1C1916),
    raised: Color(0xFF25221F),
    text: Color(0xFFEFEAE5),
    text2: Color(0xFFA9A49E),
    muted: Color(0xFF928D87),
    hairline: Color(0x14EFEAE5),
    hairlineStrong: Color(0x24EFEAE5),
    accent: Color(0xFFF28E42),
    onAccent: Color(0xFF1D140D),
    accentText: Color(0xFFF28E42),
    accentContainer: Color(0xFF4A2A12),
    onAccentContainer: Color(0xFFF5C299),
    accentOnInverse: Color(0xFFB64E00),
    success: Color(0xFF6FC082),
    warning: Color(0xFFD2A249),
    error: Color(0xFFED8C80),
    onError: Color(0xFF1D140D),
    errorContainer: Color(0xFF512320),
    onErrorContainer: Color(0xFFF6C2BD),
    shadow: Color(0xFF000000),
  );

  final Brightness brightness;
  final Color page;
  final Color card;
  final Color raised;
  final Color text;
  final Color text2;
  final Color muted;
  final Color hairline;
  final Color hairlineStrong;
  final Color accent;
  final Color onAccent;

  /// The accent set as text on the page (4.5:1 or more).
  final Color accentText;
  final Color accentContainer;
  final Color onAccentContainer;
  final Color accentOnInverse;
  final Color success;
  final Color warning;
  final Color error;
  final Color onError;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color shadow;

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>() ?? light;

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) =>
      other == null || t < 0.5 ? this : other;
}
