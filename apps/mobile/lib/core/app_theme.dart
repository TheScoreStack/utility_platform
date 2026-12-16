import 'package:flutter/material.dart';

/// Design tokens from docs/design.md ("plain native"). Read them through
/// `context.colors` so light and dark both work:
///
///     Text('Paid by', style: TextStyle(color: context.colors.text2))
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Brightness brightness;

  /// Page background.
  final Color bg;

  /// Grouped sections, cards, sheets.
  final Color surface;

  /// Inputs, chips, segmented-control track, pressed rows.
  final Color surface2;

  /// Hairlines between rows.
  final Color separator;

  /// Primary text.
  final Color text;

  /// Secondary text and section headers.
  final Color text2;

  /// Placeholders and disabled.
  final Color text3;

  /// Links, primary buttons, selection.
  final Color accent;

  /// "You're owed", success.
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

  /// Labels on accent / green / red fills: white in both modes.
  Color get onAccent => Colors.white;

  /// Selected segment of a segmented control.
  Color get segmentSelected =>
      isDark ? const Color(0xFF636366) : const Color(0xFFFFFFFF);

  static const light = AppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF2F2F7),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFE9E9EE),
    separator: Color(0x2E3C3C43),
    text: Color(0xFF000000),
    text2: Color(0x993C3C43),
    text3: Color(0x4D3C3C43),
    accent: Color(0xFF007AFF),
    green: Color(0xFF248A3D),
    orange: Color(0xFFC93400),
    red: Color(0xFFD70015),
  );

  static const dark = AppPalette(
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

/// Section header above a grouped list ("Paid by", "Split between"):
/// 13/600 secondary text, sentence case. Pass [color] for a semantic tint.
TextStyle sectionHeaderStyle(BuildContext context, [Color? color]) => TextStyle(
  fontSize: 13,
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

  static ThemeData _build(AppPalette p) {
    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: p.accent,
      onPrimary: Colors.white,
      primaryContainer: p.surface2,
      onPrimaryContainer: p.text,
      secondary: p.accent,
      onSecondary: Colors.white,
      secondaryContainer: p.surface2,
      onSecondaryContainer: p.text,
      tertiary: p.green,
      onTertiary: Colors.white,
      error: p.red,
      onError: Colors.white,
      errorContainer: p.red.withValues(alpha: 0.12),
      onErrorContainer: p.red,
      surface: p.surface,
      onSurface: p.text,
      onSurfaceVariant: p.text2,
      surfaceDim: p.bg,
      surfaceBright: p.surface,
      surfaceContainerLowest: p.surface,
      surfaceContainerLow: p.surface,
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
      inversePrimary: p.isDark
          ? AppPalette.light.accent
          : AppPalette.dark.accent,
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
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
    );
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
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(
          fontSize: 32,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontSize: 28,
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
        iconTheme: IconThemeData(color: p.accent),
        actionsIconTheme: IconThemeData(color: p.accent),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.text2,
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
        minVerticalPadding: 10,
      ),
      dividerTheme: DividerThemeData(
        color: p.separator,
        thickness: 0.5,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.isDark ? p.surface : p.bg,
        modalBackgroundColor: p.isDark ? p.surface : p.bg,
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
        backgroundColor: p.isDark ? p.surface2 : p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.isDark ? p.surface2 : p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: TextStyle(fontFamily: family, fontSize: 17, color: p.text),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.isDark ? p.surface2 : p.surface,
        hintStyle: TextStyle(fontFamily: family, color: p.text3),
        labelStyle: TextStyle(fontFamily: family, color: p.text2),
        floatingLabelStyle: TextStyle(fontFamily: family, color: p.text2),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.red),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.red, width: 1.5),
        ),
        prefixIconColor: p.text2,
        suffixIconColor: p.text2,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(64, 44)),
          shape: WidgetStatePropertyAll(buttonShape),
          textStyle: WidgetStatePropertyAll(buttonText),
          elevation: const WidgetStatePropertyAll(0),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? p.surface2 : p.accent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? p.text3 : Colors.white,
          ),
          overlayColor: WidgetStatePropertyAll(
            Colors.white.withValues(alpha: 0.12),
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
                states.contains(WidgetState.disabled) ? p.text3 : p.accent,
          ),
          backgroundColor: WidgetStatePropertyAll(p.surface2),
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
                states.contains(WidgetState.disabled) ? p.text3 : p.accent,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? p.text3 : p.accent,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.accent,
        foregroundColor: Colors.white,
        elevation: 2,
        focusElevation: 2,
        hoverElevation: 3,
        highlightElevation: 2,
        shape: const StadiumBorder(),
        extendedTextStyle: buttonText,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          ),
          side: WidgetStatePropertyAll(BorderSide(color: p.surface2, width: 2)),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? p.segmentSelected
                : p.surface2,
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
        backgroundColor: p.isDark ? p.surface2 : p.surface,
        selectedColor: p.accent.withValues(alpha: p.isDark ? 0.3 : 0.14),
        disabledColor: p.surface2,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        showCheckmark: false,
        labelStyle: TextStyle(fontFamily: family, fontSize: 15, color: p.text),
        secondaryLabelStyle: TextStyle(
          fontFamily: family,
          fontSize: 15,
          color: p.accent,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.text,
        unselectedLabelColor: p.text2,
        indicatorColor: p.accent,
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
              ? p.accent
              : Colors.transparent,
        ),
        side: BorderSide(color: p.text3, width: 1.5),
        shape: const CircleBorder(),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.accent,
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
