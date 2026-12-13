import 'package:material_ui/material_ui.dart';
import 'bili_motion.dart';

/// Desktop colors and typography shared by the shell, feeds and player.
class BiliTheme {
  BiliTheme._();

  // Official Brand & Semantic Color Tokens
  static const Color biliPink = Color(0xFFFF6699); // --Pi5 / --brand_pink
  // Text on tinted buttons needs more contrast than the brand mark.
  static const Color lightPinkText = Color(0xFFB92D60);
  static const Color darkPinkText = Color(0xFFFF9ABA);
  static const Color biliPinkHover = Color(0xFFE84B85); // --Pi6
  static const Color biliPinkSoft = Color(0xFFFFECF1); // --Pi1
  static const Color biliPinkDark = Color(0xFFFF6699);
  static const Color biliBlue = Color(0xFF00AEEC); // --Lb5 / --brand_blue
  static const Color biliBlueDark = Color(0xFF3CC4FF); // WCAG AA on dark surface
  static const Color biliBlueHover = Color(0xFF008AC5); // --Lb6
  static const Color biliBlueSoft = Color(0xFFDFF6FD); // --Lb1
  static const Color rcmdOrange = Color(0xFFFF661A); // --Or5
  static const Color rcmdOrangeBg = Color(0xFFFFEDE2); // --Or1
  static const Color biliGold = Color(0xFFFFB027); // --Ye5

  // Official Light Grayscale (--Wh0, --Ga0..--Ga10)
  static const Color lightCanvas = Color(0xFFFFFFFF); // --bg1 / --Wh0
  static const Color lightBg = Color(0xFFF6F7F8); // --bg2 / --Ga0 (sidebar dock)
  static const Color lightFill = Color(0xFFF1F2F3); // --bg3 / --Ga1 (inputs/chips)
  static const Color lightDivider = Color(0xFFE3E5E7); // --line_regular / --Ga2
  static const Color lightBorderBold = Color(0xFFC9CCD0); // --Ga3
  static const Color lightTextPrimary = Color(0xFF18191C); // --text1 / --Ga10
  static const Color lightTextSecondary = Color(0xFF61666D); // --text2 / --Ga7
  static const Color lightTextMuted = Color(0xFF686E75); // WCAG AA >= 5.1:1 on white

  // Official Dark Mode Neutrals (zero M3 purple tint)
  static const Color darkCanvas = Color(0xFF17181A);
  static const Color darkSidebar = Color(0xFF1C1E21);
  static const Color darkSurface = Color(0xFF1E2023);
  static const Color darkCard = Color(0xFF232529);
  static const Color darkFill = Color(0xFF2B2D32);
  static const Color darkDivider = Color(0xFF2E3036);
  static const Color darkTextPrimary = Color(0xFFE7E9EB);
  static const Color darkTextSecondary = Color(0xFFA2A7AE);
  static const Color darkTextMuted = Color(0xFF90969F); // WCAG AA >= 5.4:1 on dark

  // Unified 4-step Desktop Border Radius Scale
  static const double rXs = 4.0; // Micro tags & badges
  static const double rSm = 6.0; // Covers, buttons, chips
  static const double rMd = 8.0; // Cards, inputs, panels
  static const double rLg = 12.0; // Dialogs, floating popovers

  static const String fontFamily = 'Microsoft YaHei UI';
  static const List<String> fontFallback = [
    'Noto Sans SC',
    'Microsoft YaHei',
    'PingFang SC',
    'HarmonyOS Sans SC',
    'Segoe UI',
    'Segoe UI Emoji',
    'sans-serif',
  ];

  /// Helper that guarantees `Microsoft YaHei UI`, Windows CJK fallback, and
  /// `TextLeadingDistribution.even` on standalone `TextStyle`s (`ButtonStyle`,
  /// `AnimatedDefaultTextStyle`, `TextPainter`, `TextSpan`).
  static TextStyle textStyle({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
    List<FontFeature>? fontFeatures,
    TextDecoration? decoration,
    Color? decorationColor,
    List<Shadow>? shadows,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      leadingDistribution: TextLeadingDistribution.even,
      fontFeatures: fontFeatures,
      decoration: decoration,
      decorationColor: decorationColor,
      shadows: shadows,
    );
  }

  static Color linkColorFor(Brightness brightness) =>
      brightness == Brightness.dark ? biliBlueDark : biliBlueHover;

  static ThemeData light() => build(isDark: false);

  static ThemeData dark() => build(isDark: true);

  static ThemeData build({required bool isDark}) {
    const primary = biliPink;
    const onPrimary = Colors.white;
    final accentText = isDark ? darkPinkText : lightPinkText;
    const secondary = biliBlue;

    final colorScheme = isDark
        ? ColorScheme.dark(
            primary: primary,
            onPrimary: onPrimary,
            secondary: secondary,
            onSecondary: Colors.white,
            surface: darkSurface,
            onSurface: darkTextPrimary,
            onSurfaceVariant: darkTextSecondary,
            surfaceContainerLowest: darkCanvas,
            surfaceContainerLow: darkSidebar,
            surfaceContainer: darkSurface,
            surfaceContainerHigh: darkCard,
            surfaceContainerHighest: darkFill,
            outline: darkDivider,
            outlineVariant: darkDivider,
            error: const Color(0xFFF85A54),
          )
        : ColorScheme.light(
            primary: primary,
            onPrimary: onPrimary,
            secondary: secondary,
            onSecondary: Colors.white,
            surface: lightCanvas,
            onSurface: lightTextPrimary,
            onSurfaceVariant: lightTextSecondary,
            surfaceContainerLowest: lightCanvas,
            surfaceContainerLow: lightBg,
            surfaceContainer: lightBg,
            surfaceContainerHigh: lightFill,
            surfaceContainerHighest: lightFill,
            outline: lightDivider,
            outlineVariant: lightDivider,
            error: const Color(0xFFE23D3D),
          );

    final textColor = isDark ? darkTextPrimary : lightTextPrimary;
    final subColor = isDark ? darkTextSecondary : lightTextSecondary;
    final fillCol = isDark ? darkFill : lightFill;
    final divCol = isDark ? darkDivider : lightDivider;

    // Typography hierarchy tuned for Windows `Microsoft YaHei UI` (real w400/w700 faces).
    // Global scaling is applied uniformly via `MediaQuery.textScaler` in `app.dart`.
    final baseTextTheme = TextTheme(
      headlineSmall: textStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: textColor,
        height: 1.35,
        letterSpacing: -0.2,
      ),
      titleLarge: textStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: textColor,
        height: 1.38,
        letterSpacing: -0.15,
      ),
      titleMedium: textStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: textColor,
        height: 1.38,
      ),
      // Official Bilibili PC card title: crisp 14px / 20px Regular
      titleSmall: textStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: textColor,
        height: 20 / 14,
      ),
      bodyLarge: textStyle(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        color: textColor,
        height: 1.5,
      ),
      bodyMedium: textStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: textColor,
        height: 1.5,
      ),
      bodySmall: textStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: subColor,
        height: 16 / 12,
      ),
      labelLarge: textStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: textColor,
        height: 1.3,
      ),
      labelMedium: textStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: subColor,
        height: 1.25,
      ),
      labelSmall: textStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: subColor,
        height: 1.2,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: isDark ? darkCanvas : lightCanvas,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accentText,
        selectionColor: primary.withValues(alpha: isDark ? 0.32 : 0.20),
        selectionHandleColor: primary,
      ),
      splashFactory: NoSplash.splashFactory,
      hoverColor: isDark
          ? Colors.white.withValues(alpha: 0.05)
          : Colors.black.withValues(alpha: 0.035),
      highlightColor: Colors.transparent,
      focusColor: primary.withValues(alpha: 0.14),
      textTheme: baseTextTheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.windows: _BiliPageTransitionsBuilder(),
          TargetPlatform.linux: _BiliPageTransitionsBuilder(),
          TargetPlatform.macOS: _BiliPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? darkSurface : lightCanvas,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        foregroundColor: textColor,
        titleTextStyle: textStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
      cardTheme: CardThemeData(
        color: isDark ? darkCard : lightCanvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rMd),
          side: BorderSide(color: divCol.withValues(alpha: 0.78)),
        ),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: DividerThemeData(
        color: divCol,
        thickness: 1,
        space: 1,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: textColor,
        unselectedLabelColor: subColor,
        indicatorColor: primary,
        indicatorSize: TabBarIndicatorSize.label,
        indicator: _BiliShortUnderlineIndicator(color: primary),
        labelStyle: textStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: textStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
        dividerColor: Colors.transparent,
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return primary.withValues(alpha: 0.14);
          }
          if (states.contains(WidgetState.hovered)) {
            return primary.withValues(alpha: 0.06);
          }
          return Colors.transparent;
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? darkFill : lightBg,
        selectedColor: isDark
            ? primary.withValues(alpha: 0.22)
            : primary.withValues(alpha: 0.12),
        checkmarkColor: primary,
        showCheckmark: false,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rSm)),
        labelStyle: textStyle(
          fontSize: 12.5,
          color: subColor,
          fontWeight: FontWeight.w400,
        ),
        secondaryLabelStyle: textStyle(
          fontSize: 12.5,
          color: accentText,
          fontWeight: FontWeight.w700,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rSm)),
          textStyle: textStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textColor,
          side: BorderSide(color: divCol),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rSm)),
          textStyle: textStyle(
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accentText,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rSm)),
          textStyle: textStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: isDark ? darkCard : lightCanvas,
          foregroundColor: textColor,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          side: BorderSide(color: divCol),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rSm)),
          textStyle: textStyle(
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(rSm)),
          ),
          side: WidgetStatePropertyAll(BorderSide(color: divCol)),
          textStyle: WidgetStatePropertyAll(
            textStyle(fontSize: 12.5, fontWeight: FontWeight.w400),
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return primary.withValues(alpha: isDark ? 0.24 : 0.14);
            }
            if (states.contains(WidgetState.hovered)) {
              return isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.04);
            }
            return Colors.transparent;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return accentText;
            return textColor;
          }),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return isDark ? const Color(0xFFB0B5BD) : Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primary;
          return isDark ? const Color(0xFF3A3E46) : const Color(0xFFD0D4DA);
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primary;
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(onPrimary),
        side: BorderSide(color: isDark ? darkTextMuted : lightBorderBold, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rXs)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? darkSurface : lightCanvas,
        surfaceTintColor: Colors.transparent,
        elevation: 16,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rLg),
          side: BorderSide(
            color: isDark ? darkDivider : lightDivider.withValues(alpha: 0.8),
          ),
        ),
        titleTextStyle: textStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
        contentTextStyle: textStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: subColor,
          height: 1.5,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? darkCard : lightCanvas,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.48 : 0.14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rMd),
          side: BorderSide(color: divCol),
        ),
        textStyle: textStyle(
          fontSize: 13,
          color: textColor,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 520),
        exitDuration: const Duration(milliseconds: 80),
        showDuration: const Duration(seconds: 2),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        verticalOffset: 10,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xF02B2E35) : const Color(0xEB18191C),
          borderRadius: BorderRadius.circular(rSm),
          border: Border.all(
            color: Colors.white.withValues(alpha: isDark ? 0.12 : 0.08),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.22),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        textStyle: textStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w400,
          color: Colors.white,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 10,
        width: 380,
        backgroundColor: isDark ? const Color(0xF2282B31) : const Color(0xF018191C),
        contentTextStyle: textStyle(
          fontSize: 13,
          color: Colors.white,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rMd),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(4),
        thickness: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return 7.0;
          }
          return 5.0;
        }),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return isDark ? Colors.white38 : Colors.black38;
          }
          return isDark ? Colors.white24 : Colors.black26;
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fillCol,
        isDense: true,
        hintStyle: textStyle(
          fontSize: 13,
          color: isDark ? darkTextMuted : lightTextMuted,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: BorderSide(color: Colors.transparent),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: BorderSide(
            color: primary.withValues(alpha: 0.72),
            width: 1.3,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      ),
    );
  }
}

/// Fast-out-slow-in desktop fallback route transition for any unnamed/Material route.
class _BiliPageTransitionsBuilder extends PageTransitionsBuilder {
  const _BiliPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final reduce = BiliMotion.reduceMotion(context);
    final curved = animation.drive(
      CurveTween(curve: BiliMotion.easeOutExpo),
    );
    if (reduce) {
      return FadeTransition(opacity: curved, child: child);
    }
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: animation.drive(
          Tween<Offset>(begin: const Offset(0.018, 0), end: Offset.zero)
              .chain(CurveTween(curve: BiliMotion.easeOutExpo)),
        ),
        child: child,
      ),
    );
  }
}

/// Official Bilibili short centered rounded pink underline (20px x 3px).
class _BiliShortUnderlineIndicator extends Decoration {
  final Color color;

  const _BiliShortUnderlineIndicator({required this.color});

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) {
    return _BiliShortUnderlinePainter(color: color);
  }
}

class _BiliShortUnderlinePainter extends BoxPainter {
  final Color color;

  _BiliShortUnderlinePainter({required this.color});

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    const width = 20.0;
    const height = 3.0;
    final dx = offset.dx + (size.width - width) / 2;
    final dy = offset.dy + size.height - height - 4;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(dx, dy, width, height),
      const Radius.circular(1.5),
    );
    canvas.drawRRect(rrect, Paint()..color = color);
  }
}
