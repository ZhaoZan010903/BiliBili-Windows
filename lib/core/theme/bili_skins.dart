import 'package:material_ui/material_ui.dart';

/// Authentic Bilibili Theme Skins aligned to official CSS palette tokens
/// (Pi5 #FF6699, Lb5 #00AEEC, Gr5 #2AC864, Ye5 #FFB027, Pu5 #AC6DFF, Re5 #F85A54).
class BiliSkin {
  final String id;
  final String name;
  final String subtitle;
  final Color primary;
  final Color secondary;
  final Brightness brightness;
  final bool defaultColoredHeader;
  final List<Color> bannerGradient;

  const BiliSkin({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.primary,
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
    bannerGradient: [Color(0xFFFF6699), Color(0xFFFF8CB0)],
  );

  static const BiliSkin sakuraPink = BiliSkin(
    id: 'sakura_pink',
    name: '少女粉',
    subtitle: '手机 B 站经典粉色顶栏',
    primary: Color(0xFFFF6699),
    secondary: Color(0xFF00AEEC),
    brightness: Brightness.light,
    defaultColoredHeader: true,
    bannerGradient: [Color(0xFFFF6699), Color(0xFFFF8CB0)],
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
    bannerGradient: [Color(0xFF00AEEC), Color(0xFF40C5F1)],
  );

  static const BiliSkin sanaeGreen = BiliSkin(
    id: 'sanae_green',
    name: '早苗绿',
    subtitle: '官方翠绿 · 护眼森系',
    primary: Color(0xFF2AC864),
    secondary: Color(0xFF00AEEC),
    brightness: Brightness.light,
    defaultColoredHeader: true,
    bannerGradient: [Color(0xFF0EB350), Color(0xFF5FD689)],
  );

  static const BiliSkin eggYellow = BiliSkin(
    id: 'egg_yellow',
    name: '咸蛋黄',
    subtitle: '元气暖黄 · 活力明快',
    primary: Color(0xFFFA9600),
    secondary: Color(0xFFFF6699),
    brightness: Brightness.light,
    defaultColoredHeader: true,
    bannerGradient: [Color(0xFFFA9600), Color(0xFFFFC65D)],
  );

  static const BiliSkin grapePurple = BiliSkin(
    id: 'grape_purple',
    name: '基佬紫',
    subtitle: '官方星紫 · 优雅梦幻',
    primary: Color(0xFF8F56E4),
    secondary: Color(0xFF00AEEC),
    brightness: Brightness.light,
    defaultColoredHeader: true,
    bannerGradient: [Color(0xFF8F56E4), Color(0xFFAC6DFF)],
  );

  static const BiliSkin crimsonRed = BiliSkin(
    id: 'crimson_red',
    name: '姨妈红',
    subtitle: '官方绯红 · 经典配色',
    primary: Color(0xFFF85A54),
    secondary: Color(0xFFFFB027),
    brightness: Brightness.light,
    defaultColoredHeader: true,
    bannerGradient: [Color(0xFFE23D3D), Color(0xFFFA857F)],
  );

  static const BiliSkin obsidianGold = BiliSkin(
    id: 'obsidian_gold',
    name: '黑金尊享',
    subtitle: '暗夜曜黑 · 流光古铜金',
    primary: Color(0xFFD4A76A),
    secondary: Color(0xFF00AEEC),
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
