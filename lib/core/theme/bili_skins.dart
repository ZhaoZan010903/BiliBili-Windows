import 'package:material_ui/material_ui.dart';

/// Authentic Bilibili Theme Skins aligned to official CSS palette tokens
/// (Pi5 #FF6699, Lb5 #00AEEC, Gr5 #2AC864, Ye5 #FFB027, Pu5 #AC6DFF, Re5 #F85A54),
/// tuned for WCAG AA legibility on Windows desktop surfaces and colored titlebars.
class BiliSkin {
  final String id;
  final String name;
  final String subtitle;
  final Color primary;
  final Color onPrimary;
  final Color secondary;
  final Brightness brightness;
  final bool defaultColoredHeader;
  final List<Color> bannerGradient;

  const BiliSkin({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.primary,
    this.onPrimary = Colors.white,
    required this.secondary,
    required this.brightness,
    required this.defaultColoredHeader,
    required this.bannerGradient,
  });

  bool get isDark => brightness == Brightness.dark;
}

class BiliSkins {
  BiliSkins._();

  static const BiliSkin cleanWhite = BiliSkin(
    id: 'clean_white',
    name: '简洁白',
    subtitle: '官方纯净白 · 少女粉点缀',
    primary: Color(0xFFFF6699),
    secondary: Color(0xFF00AEEC),
    brightness: Brightness.light,
    defaultColoredHeader: false,
    bannerGradient: [Color(0xFFE85086), Color(0xFFFF6699)],
  );

  static const BiliSkin sakuraPink = BiliSkin(
    id: 'sakura_pink',
    name: '少女粉',
    subtitle: '手机 B 站经典粉色顶栏',
    primary: Color(0xFFFF6699),
    secondary: Color(0xFF00AEEC),
    brightness: Brightness.light,
    defaultColoredHeader: true,
    bannerGradient: [Color(0xFFE84F84), Color(0xFFFF6E9E)],
  );

  static const BiliSkin nightBlack = BiliSkin(
    id: 'night_black',
    name: '深邃夜',
    subtitle: '护眼暗黑 · 高能粉点缀',
    primary: Color(0xFFFF6699),
    secondary: Color(0xFF00AEEC),
    brightness: Brightness.dark,
    defaultColoredHeader: false,
    bannerGradient: [Color(0xFF232529), Color(0xFF17181A)],
  );

  static const BiliSkin biliBlue = BiliSkin(
    id: 'bili_blue',
    name: '哔哩蓝',
    subtitle: '官方主题蓝 · 清爽通透',
    primary: Color(0xFF00AEEC),
    secondary: Color(0xFFFF6699),
    brightness: Brightness.light,
    defaultColoredHeader: true,
    bannerGradient: [Color(0xFF008EC9), Color(0xFF00A8E8)],
  );

  static const BiliSkin sanaeGreen = BiliSkin(
    id: 'sanae_green',
    name: '早苗绿',
    subtitle: '官方翠绿 · 护眼森系',
    primary: Color(0xFF1FA855),
    secondary: Color(0xFF00AEEC),
    brightness: Brightness.light,
    defaultColoredHeader: true,
    bannerGradient: [Color(0xFF128540), Color(0xFF1FA855)],
  );

  static const BiliSkin eggYellow = BiliSkin(
    id: 'egg_yellow',
    name: '咸蛋黄',
    subtitle: '元气暖黄 · 活力明快',
    primary: Color(0xFFE07B00),
    secondary: Color(0xFFFF6699),
    brightness: Brightness.light,
    defaultColoredHeader: true,
    bannerGradient: [Color(0xFFC96A00), Color(0xFFE68600)],
  );

  static const BiliSkin grapePurple = BiliSkin(
    id: 'grape_purple',
    name: '基佬紫',
    subtitle: '官方星紫 · 优雅梦幻',
    primary: Color(0xFF834CE0),
    secondary: Color(0xFF00AEEC),
    brightness: Brightness.light,
    defaultColoredHeader: true,
    bannerGradient: [Color(0xFF703AD4), Color(0xFF8F56E4)],
  );

  static const BiliSkin crimsonRed = BiliSkin(
    id: 'crimson_red',
    name: '姨妈红',
    subtitle: '官方绯红 · 经典配色',
    primary: Color(0xFFE64843),
    secondary: Color(0xFFFFB027),
    brightness: Brightness.light,
    defaultColoredHeader: true,
    bannerGradient: [Color(0xFFC93232), Color(0xFFE6534E)],
  );

  static const BiliSkin obsidianGold = BiliSkin(
    id: 'obsidian_gold',
    name: '黑金尊享',
    subtitle: '暗夜曜黑 · 流光古铜金',
    primary: Color(0xFFD4A76A),
    onPrimary: Color(0xFF18191C),
    secondary: Color(0xFF3CC4FF),
    brightness: Brightness.dark,
    defaultColoredHeader: false,
    bannerGradient: [Color(0xFF2B261E), Color(0xFF17181A)],
  );

  static const List<BiliSkin> all = [
    cleanWhite,
    sakuraPink,
    nightBlack,
    biliBlue,
    sanaeGreen,
    eggYellow,
    grapePurple,
    crimsonRed,
    obsidianGold,
  ];

  static BiliSkin byId(String id) {
    for (final s in all) {
      if (s.id == id) return s;
    }
    return cleanWhite;
  }
}
