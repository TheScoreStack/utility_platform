import 'package:flutter/material.dart';

/// Design tokens from docs/design.md ("plain native", round 2). Read them
/// through `context.colors` so light and dark both work:
///
///     Text('Paid by', style: TextStyle(color: context.colors.text2))
///
/// Round 2: the ground is plain white / black, lists are plain rows on it,
/// controls are ink (black in light, white in dark) or the secondary [fill].
/// Color is reserved for meaning: [owed] green and [owe] orange.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Brightness brightness;

  /// Page background ("ground"): #FFFFFF light, #000000 dark.
  final Color bg;

  /// Secondary fill: secondary buttons, inputs, tool tiles, the settle card.
  /// (Was the white card color in round 1; [fill] is the preferred name.)
  final Color surface;

  /// A step above [surface]: chips, pressed rows, dark-mode dialogs.
  final Color surface2;

  /// Hairlines between rows.
  final Color separator;

  /// Primary text ("ink").
  final Color text;

  /// Secondary text.
  final Color text2;

  /// Placeholders and disabled.
  final Color text3;

  /// Legacy blue accent. Only Atlas (forced dark, not redesigned) uses it;
  /// round-2 flows use [ink] instead.
  final Color accent;

  /// "You're owed", money coming back to you.
  final Color green;

  /// "You owe", needs attention.
  final Color orange;

  /// Errors, destructive.
  final Color red;

  const AppPalette({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.separator,
    required this.text,
    required this.text2,
    required this.text3,
    required this.accent,
    required this.green,
    required this.orange,
    required this.red,
  });

  bool get isDark => brightness == Brightness.dark;

  /// Secondary fill (buttons, inputs, tiles, cards).
  Color get fill => surface;

  /// Primary button fill and links: black in light, white in dark.
  Color get ink => text;

  /// Label on an [ink] fill.
  Color get onInk => bg;

  /// Money owed to you.
  Color get owed => green;

  /// Money you owe.
  Color get owe => orange;

  /// Labels on accent / green / red fills: white in both modes.
  Color get onAccent => Colors.white;

  /// Selected segment of a segmented control (sits on a [fill] track).
  Color get segmentSelected =>
      isDark ? const Color(0xFF636366) : const Color(0xFFFFFFFF);

  static const light = AppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFF2F2F5),
    surface2: Color(0xFFE5E5EA),
    separator: Color(0x293C3C43),
    text: Color(0xFF000000),
    text2: Color(0xFF6C6C72),
    text3: Color(0x4D3C3C43),
    accent: Color(0xFF007AFF),
    green: Color(0xFF1A7F42),
    orange: Color(0xFFB4530A),
    red: Color(0xFFD70015),
  );

  static const dark = AppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF000000),
    surface: Color(0xFF1C1C1E),
    surface2: Color(0xFF2C2C2E),
    separator: Color(0x6B787880),
    text: Color(0xFFFFFFFF),
    text2: Color(0xFF9A9AA1),
    text3: Color(0x4DEBEBF5),
    accent: Color(0xFF0A84FF),
    green: Color(0xFF30D158),
    orange: Color(0xFFFF9F0A),
    red: Color(0xFFFF453A),
  );

  /// Round-1 dark palette, kept for Atlas (forced dark; not redesigned).
  static const atlas = AppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF000000),
    surface: Color(0xFF1C1C1E),
    surface2: Color(0xFF2C2C2E),
    separator: Color(0xA6545458),
    text: Color(0xFFFFFFFF),
    text2: Color(0x99EBEBF5),
    text3: Color(0x4DEBEBF5),
    accent: Color(0xFF0A84FF),
    green: Color(0xFF30D158),
    orange: Color(0xFFFF9F0A),
    red: Color(0xFFFF453A),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(AppPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      bg: mix(bg, other.bg),
      surface: mix(surface, other.surface),
      surface2: mix(surface2, other.surface2),
      separator: mix(separator, other.separator),
      text: mix(text, other.text),
      text2: mix(text2, other.text2),
      text3: mix(text3, other.text3),
      accent: mix(accent, other.accent),
      green: mix(green, other.green),
      orange: mix(orange, other.orange),
      red: mix(red, other.red),
    );
  }
}

extension AppPaletteContext on BuildContext {
  /// The current light/dark palette.
  AppPalette get colors =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.dark;
}

/// Tabular figures so money amounts don't jiggle while animating.
const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];

/// Family for money: SF Pro Rounded. iOS doesn't publish the rounded system
/// design under a public family name, so this asks for the private name and
/// falls back to the regular system font (still tabular, same weight) when
/// CoreText can't resolve it.
const String kMoneyFontFamily = '.SF Pro Rounded';
const List<String> kMoneyFontFallback = [
  'SF Pro Rounded',
  'CupertinoSystemDisplay',
  '.SF Pro Display',
];

/// Money amounts: rounded SF with tabular figures. Weight also goes in as a
/// variation so variable builds of the font honor it.
TextStyle moneyStyle({
  required double size,
  FontWeight weight = FontWeight.w600,
  Color? color,
  double? height,
  double? letterSpacing,
}) => TextStyle(
  fontFamily: kMoneyFontFamily,
  fontFamilyFallback: kMoneyFontFallback,
  fontSize: size,
  fontWeight: weight,
  fontVariations: [FontVariation.weight(weight.value.toDouble())],
  fontFeatures: kTabularFigures,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
);

/// Large page title: 34/41 bold.
TextStyle largeTitleStyle(BuildContext context) => TextStyle(
  fontSize: 34,
  height: 41 / 34,
  fontWeight: FontWeight.w700,
  letterSpacing: -0.4,
  color: context.colors.text,
);

/// Section heading on a plain page ("Balances", "Expenses"): 22/28 bold,
/// sentence case — like Apple Music, not small grey caps.
TextStyle sectionHeadingStyle(BuildContext context) => TextStyle(
  fontSize: 22,
  height: 28 / 22,
  fontWeight: FontWeight.w700,
  letterSpacing: -0.2,
  color: context.colors.text,
);

/// Small form label ("Paid by", "Split"): 15/600 secondary text, sentence
/// case. Pass [color] for a semantic tint.
TextStyle sectionHeaderStyle(BuildContext context, [Color? color]) => TextStyle(
  fontSize: 15,
  height: 20 / 15,
  fontWeight: FontWeight.w600,
  color: color ?? context.colors.text2,
);

/// Floating toast for results. Neutral dark pill in both modes; the icon
/// carries success/error.
void showAppSnackBar(
  BuildContext context,
  String message, {
  bool success = false,
  bool error = false,
}) {
  final palette = context.colors;
  final iconColor = error
      ? AppPalette.dark.red
      : success
      ? AppPalette.dark.green
      : Colors.white70;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Row(
        children: [
          Icon(
            error
                ? Icons.error_outline_rounded
                : success
                ? Icons.check_circle_rounded
                : Icons.info_outline_rounded,
            size: 18,
            color: iconColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
      backgroundColor: palette.isDark
          ? const Color(0xFF3A3A3C)
          : const Color(0xFF1C1C1E),
    ),
  );
}

/// The app's themes. Live here (not inline in main.dart) so screenshot and
/// widget tests render screens exactly as the app does.
abstract final class AppTheme {
  static ThemeData light() => _build(AppPalette.light);

  static ThemeData dark() => _build(AppPalette.dark);

  /// Atlas keeps the round-1 dark look (blue accent controls) until it gets
  /// its own pass.
  static ThemeData atlas() => _build(AppPalette.atlas, legacyAccent: true);

  static ThemeData _build(AppPalette p, {bool legacyAccent = false}) {
    // Round 2: controls are ink (black/white) — no blue.
    final control = legacyAccent ? p.accent : p.ink;
    final onControl = legacyAccent ? Colors.white : p.onInk;
    final sheetBg = legacyAccent ? p.surface : p.bg;
    final inputFill = legacyAccent ? p.surface2 : p.surface;
    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: control,
      onPrimary: onControl,
      primaryContainer: p.surface2,
      onPrimaryContainer: p.text,
      secondary: control,
      onSecondary: onControl,
      secondaryContainer: p.surface,
      onSecondaryContainer: p.text,
      tertiary: p.green,
      onTertiary: Colors.white,
      error: p.red,
      onError: Colors.white,
      errorContainer: p.red.withValues(alpha: 0.12),
      onErrorContainer: p.red,
      surface: legacyAccent ? p.surface : p.bg,
      onSurface: p.text,
      onSurfaceVariant: p.text2,
      surfaceDim: p.bg,
      surfaceBright: p.bg,
      surfaceContainerLowest: p.bg,
      surfaceContainerLow: legacyAccent ? p.surface : p.bg,
      surfaceContainer: p.surface,
      surfaceContainerHigh: p.isDark ? p.surface2 : p.surface,
      surfaceContainerHighest: p.surface2,
      outline: p.separator,
      outlineVariant: p.separator,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: p.isDark
          ? const Color(0xFFF2F2F7)
          : const Color(0xFF1C1C1E),
      onInverseSurface: p.isDark ? Colors.black : Colors.white,
      inversePrimary: p.isDark ? Colors.black : Colors.white,
      surfaceTint: Colors.transparent,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: p.brightness,
    );
    final text = base.textTheme.apply(bodyColor: p.text, displayColor: p.text);
    // Component text styles replace (not merge with) the text theme, so
    // they carry the platform family explicitly.
    final family = text.bodyMedium?.fontFamily;
    final OutlinedBorder buttonShape = legacyAccent
        ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))
        : const StadiumBorder();
    final buttonText = TextStyle(
      fontFamily: family,
      fontSize: 17,
      fontWeight: FontWeight.w600,
    );

    return base.copyWith(
      extensions: [p],
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.bg,
      dividerColor: p.separator,
      splashFactory: NoSplash.splashFactory,
      highlightColor: p.text.withValues(alpha: 0.06),
      hoverColor: p.text.withValues(alpha: 0.04),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: control,
        selectionColor: control.withValues(alpha: 0.2),
        selectionHandleColor: control,
      ),
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(
          fontSize: 34,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
        // Navigation bar titles (small app bars use titleLarge).
        titleLarge: text.titleLarge?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: text.titleMedium?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        titleSmall: text.titleSmall?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: text.bodyLarge?.copyWith(fontSize: 17),
        bodyMedium: text.bodyMedium?.copyWith(fontSize: 15),
        bodySmall: text.bodySmall?.copyWith(fontSize: 13, color: p.text2),
        labelLarge: text.labelLarge?.copyWith(fontSize: 15),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: control),
        actionsIconTheme: IconThemeData(color: control),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: legacyAccent ? p.text2 : p.text,
        textColor: p.text,
        titleTextStyle: TextStyle(
          fontFamily: family,
          fontSize: 17,
          color: p.text,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: family,
          fontSize: 15,
          color: p.text2,
        ),
        contentPadding: legacyAccent
            ? null
            : const EdgeInsets.symmetric(horizontal: 20),
        minVerticalPadding: 10,
      ),
      dividerTheme: DividerThemeData(
        color: p.separator,
        thickness: 0.5,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: sheetBg,
        modalBackgroundColor: sheetBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        dragHandleColor: p.text3,
        dragHandleSize: const Size(36, 5),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.isDark ? p.surface2 : p.bg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.isDark ? p.surface2 : p.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: TextStyle(fontFamily: family, fontSize: 17, color: p.text),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFill,
        hintStyle: TextStyle(
          fontFamily: family,
          color: legacyAccent ? p.text3 : p.text2,
        ),
        labelStyle: TextStyle(fontFamily: family, color: p.text2),
        floatingLabelStyle: TextStyle(fontFamily: family, color: p.text2),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: legacyAccent
              ? BorderSide(color: p.accent, width: 1.5)
              : BorderSide.none,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.red),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.red, width: 1.5),
        ),
        prefixIconColor: p.text2,
        suffixIconColor: p.text2,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(64, legacyAccent ? 44 : 50)),
          shape: WidgetStatePropertyAll(buttonShape),
          textStyle: WidgetStatePropertyAll(buttonText),
          elevation: const WidgetStatePropertyAll(0),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? p.surface : control,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? p.text3 : onControl,
          ),
          overlayColor: WidgetStatePropertyAll(
            onControl.withValues(alpha: 0.12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(64, 44)),
          shape: WidgetStatePropertyAll(buttonShape),
          textStyle: WidgetStatePropertyAll(buttonText),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? p.text3 : control,
          ),
          backgroundColor: WidgetStatePropertyAll(inputFill),
          side: const WidgetStatePropertyAll(BorderSide.none),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
          shape: WidgetStatePropertyAll(buttonShape),
          textStyle: WidgetStatePropertyAll(
            TextStyle(
              fontFamily: family,
              fontSize: 17,
              fontWeight: FontWeight.w400,
            ),
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? p.text3 : control,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? p.text3 : control,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: control,
        foregroundColor: onControl,
        elevation: legacyAccent ? 2 : 0,
        focusElevation: legacyAccent ? 2 : 0,
        hoverElevation: legacyAccent ? 3 : 0,
        highlightElevation: legacyAccent ? 2 : 0,
        shape: const StadiumBorder(),
        extendedTextStyle: buttonText,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          ),
          side: WidgetStatePropertyAll(BorderSide(color: inputFill, width: 2)),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? p.segmentSelected
                : inputFill,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? p.text3 : p.text,
          ),
          textStyle: WidgetStatePropertyAll(
            TextStyle(
              fontFamily: family,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: inputFill,
        selectedColor: legacyAccent
            ? p.accent.withValues(alpha: 0.3)
            : p.ink.withValues(alpha: p.isDark ? 0.24 : 0.12),
        disabledColor: p.surface2,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        showCheckmark: false,
        labelStyle: TextStyle(fontFamily: family, fontSize: 15, color: p.text),
        secondaryLabelStyle: TextStyle(
          fontFamily: family,
          fontSize: 15,
          color: legacyAccent ? p.accent : p.text,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.text,
        unselectedLabelColor: p.text2,
        indicatorColor: control,
        dividerColor: p.separator,
        labelStyle: TextStyle(
          fontFamily: family,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: TextStyle(fontFamily: family, fontSize: 15),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? p.green : p.surface2,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? control
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(onControl),
        side: BorderSide(color: p.text3, width: 1.5),
        shape: const CircleBorder(),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: control,
        linearTrackColor: p.surface2,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.isDark
            ? const Color(0xFF3A3A3C)
            : const Color(0xFF1C1C1E),
        contentTextStyle: TextStyle(
          fontFamily: family,
          color: Colors.white,
          fontSize: 15,
        ),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: p.isDark ? p.surface2 : const Color(0xFF1C1C1E),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }
}

extension AppTextContext on BuildContext {
  /// A button label style in the platform font. Use for `styleFrom(textStyle:)`
  /// overrides, which replace the theme's style rather than merge with it.
  TextStyle buttonLabel(double size, [FontWeight weight = FontWeight.w400]) =>
      TextStyle(
        fontFamily: Theme.of(this).textTheme.bodyMedium?.fontFamily,
        fontSize: size,
        fontWeight: weight,
      );
}
