import 'package:material_ui/material_ui.dart';
import 'bili_skins.dart';

/// Official Bilibili Web & PC Client Design System Tokens.
/// Uses `TextLeadingDistribution.even` across all CJK styles so Chinese text
/// sits optically dead-center inside Windows buttons, tabs, pills, and badges.
class BiliTheme {
  BiliTheme._();

  // Official Brand & Semantic Color Tokens
  static const Color biliPink = Color(0xFFFF6699); // --Pi5 / --brand_pink
  static const Color biliPinkHover = Color(0xFFE84B85); // --Pi6
  static const Color biliPinkSoft = Color(0xFFFFECF1); // --Pi1
  static const Color biliPinkDark = Color(0xFFFF6699);
  static const Color biliBlue = Color(0xFF00AEEC); // --Lb5 / --brand_blue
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

  // Official Dark Mode Neutrals
  static const Color darkCanvas = Color(0xFF17181A);
  static const Color darkSidebar = Color(0xFF1C1E21);
  static const Color darkSurface = Color(0xFF1E2023);
  static const Color darkCard = Color(0xFF232529);
  static const Color darkFill = Color(0xFF2B2D32);
  static const Color darkDivider = Color(0xFF2E3036);
  static const Color darkTextPrimary = Color(0xFFE7E9EB);
  static const Color darkTextSecondary = Color(0xFFA2A7AE);
  static const Color darkTextMuted = Color(0xFF90969F); // WCAG AA >= 5.4:1 on dark

  static const String fontFamily = 'Microsoft YaHei UI';
  static const List<String> fontFallback = [
    'PingFang SC',
    'HarmonyOS Sans SC',
    'Microsoft YaHei',
    'Segoe UI',
    'sans-serif',
  ];

  static ThemeData buildForSkin(BiliSkin skin, {double fontScale = 1.0}) {
    final isDark = skin.isDark;
    final primary = skin.primary;
    final secondary = skin.secondary;

    final colorScheme = isDark
        ? ColorScheme.dark(
            primary: primary,
            onPrimary: Colors.white,
            secondary: secondary,
            onSecondary: Colors.white,
            surface: darkSurface,
            onSurface: darkTextPrimary,
            onSurfaceVariant: darkTextSecondary,
            surfaceContainerHighest: darkFill,
            outline: darkDivider,
            outlineVariant: darkDivider,
            error: const Color(0xFFF85A54),
          )
        : ColorScheme.light(
            primary: primary,
            onPrimary: Colors.white,
            secondary: secondary,
            onSecondary: Colors.white,
            surface: lightCanvas,
            onSurface: lightTextPrimary,
            onSurfaceVariant: lightTextSecondary,
            surfaceContainerHighest: lightFill,
            outline: lightDivider,
            outlineVariant: lightDivider,
            error: const Color(0xFFE23D3D),
          );

    final textColor = isDark ? darkTextPrimary : lightTextPrimary;
    final subColor = isDark ? darkTextSecondary : lightTextSecondary;
    final fillCol = isDark ? darkFill : lightFill;
    final divCol = isDark ? darkDivider : lightDivider;

    return ThemeData(
      useMaterial3: true,
      brightness: skin.brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: isDark ? darkCanvas : lightCanvas,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      splashFactory: NoSplash.splashFactory,
      textTheme: TextTheme(
        titleLarge: TextStyle(
          fontSize: 19 * fontScale,
          fontWeight: FontWeight.w600,
          color: textColor,
          height: 1.4,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        titleMedium: TextStyle(
          fontSize: 15.5 * fontScale,
          fontWeight: FontWeight.w600,
          color: textColor,
          height: 1.38,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        // Bilibili PC Desktop card title: crisp 14px / 20px
        titleSmall: TextStyle(
          fontSize: 14 * fontScale,
          fontWeight: FontWeight.w500,
          color: textColor,
          height: 20 / 14,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        bodyMedium: TextStyle(
          fontSize: 13.5 * fontScale,
          fontWeight: FontWeight.w400,
          color: textColor,
          height: 1.5,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        bodySmall: TextStyle(
          fontSize: 12 * fontScale,
          fontWeight: FontWeight.w400,
          color: subColor,
          height: 16 / 12,
          leadingDistribution: TextLeadingDistribution.even,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? darkSurface : lightCanvas,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        foregroundColor: textColor,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: 15 * fontScale,
          fontWeight: FontWeight.w600,
          color: textColor,
          leadingDistribution: TextLeadingDistribution.even,
        ),
      ),
      cardTheme: CardThemeData(
        color: isDark ? darkCard : lightCanvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: divCol.withValues(alpha: 0.75)),
        ),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: DividerThemeData(
        color: divCol,
        thickness: 1,
        space: 1,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: primary,
        unselectedLabelColor: subColor,
        indicatorColor: primary,
        indicatorSize: TabBarIndicatorSize.label,
        indicator: _BiliShortUnderlineIndicator(color: primary),
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: 15 * fontScale,
          fontWeight: FontWeight.w600,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: 15 * fontScale,
          fontWeight: FontWeight.w400,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        dividerColor: Colors.transparent,
        overlayColor: WidgetStateProperty.resolveWith((states) {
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        labelStyle: TextStyle(
          fontSize: 12.5 * fontScale,
          color: subColor,
          fontWeight: FontWeight.w400,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 12.5 * fontScale,
          color: primary,
          fontWeight: FontWeight.w600,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
            fontSize: 13 * fontScale,
            fontWeight: FontWeight.w500,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textColor,
          side: BorderSide(color: divCol),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
            fontSize: 13 * fontScale,
            fontWeight: FontWeight.w500,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? darkSurface : lightCanvas,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(4),
        thickness: WidgetStateProperty.all(5),
        thumbColor: WidgetStateProperty.all(
          isDark ? Colors.white24 : Colors.black26,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fillCol,
        isDense: true,
        hintStyle: TextStyle(
          fontSize: 13 * fontScale,
          color: isDark ? darkTextMuted : lightTextMuted,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: divCol, width: 1.2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      ),
    );
  }
}

/// Official Bilibili short centered rounded pink underline (22px x 3px).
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
