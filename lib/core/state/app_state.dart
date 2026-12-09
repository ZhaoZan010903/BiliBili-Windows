import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/user_models.dart';
import '../api/auth_api.dart';
import '../api/message_api.dart';
import '../theme/bili_skins.dart';

class DanmakuSettings {
  final bool enabled;
  final double opacity;
  final double fontSizeScale;
  final double speed; // seconds across screen (smaller = faster)
  final double displayArea; // 0.25, 0.5, 0.75, 1.0
  final bool showTop;
  final bool showBottom;
  final bool showScroll;
  final bool blockColorful;
  final bool preventSubtitleOverlap;
  final List<String> blockedKeywords;

  const DanmakuSettings({
    this.enabled = true,
    this.opacity = 0.85,
    this.fontSizeScale = 1.0,
    this.speed = 8.0,
    this.displayArea = 0.75,
    this.showTop = true,
    this.showBottom = true,
    this.showScroll = true,
    this.blockColorful = false,
    this.preventSubtitleOverlap = true,
    this.blockedKeywords = const [],
  });

  DanmakuSettings copyWith({
    bool? enabled,
    double? opacity,
    double? fontSizeScale,
    double? speed,
    double? displayArea,
    bool? showTop,
    bool? showBottom,
    bool? showScroll,
    bool? blockColorful,
    bool? preventSubtitleOverlap,
    List<String>? blockedKeywords,
  }) {
    return DanmakuSettings(
      enabled: enabled ?? this.enabled,
      opacity: opacity ?? this.opacity,
      fontSizeScale: fontSizeScale ?? this.fontSizeScale,
      speed: speed ?? this.speed,
      displayArea: displayArea ?? this.displayArea,
      showTop: showTop ?? this.showTop,
      showBottom: showBottom ?? this.showBottom,
      showScroll: showScroll ?? this.showScroll,
      blockColorful: blockColorful ?? this.blockColorful,
      preventSubtitleOverlap:
          preventSubtitleOverlap ?? this.preventSubtitleOverlap,
      blockedKeywords: blockedKeywords ?? this.blockedKeywords,
    );
  }
}

class UnreadSummary {
  final int at;
  final int reply;
  final int like;
  final int whisper;

  const UnreadSummary({
    this.at = 0,
    this.reply = 0,
    this.like = 0,
    this.whisper = 0,
  });

  int get total => at + reply + like + whisper;
}

class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  SharedPreferences? _prefs;
  BiliUser? _currentUser;
  String _skinId = BiliSkins.cleanWhite.id;
  bool _coloredHeader = false;
  double _fontScale = 1.0;
  int _defaultQuality = 80;
  String _preferredCodec = 'AUTO';
  bool _autoNextPart = true;
  DanmakuSettings _danmakuSettings = const DanmakuSettings();
  List<String> _searchHistory = [];
  UnreadSummary _unread = const UnreadSummary();

  BiliUser? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;
  BiliSkin get skin => BiliSkins.byId(_skinId);
  String get skinId => _skinId;
  bool get coloredHeader => _coloredHeader && !skin.isDark;
  double get fontScale => _fontScale;
  int get defaultQuality => _defaultQuality;
  String get preferredCodec => _preferredCodec;
  bool get autoNextPart => _autoNextPart;
  DanmakuSettings get danmakuSettings => _danmakuSettings;
  List<String> get searchHistory => List.unmodifiable(_searchHistory);
  UnreadSummary get unread => _unread;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _skinId = _prefs?.getString('skin_id') ?? BiliSkins.cleanWhite.id;
    _coloredHeader =
        _prefs?.getBool('colored_header') ?? skin.defaultColoredHeader;
    _fontScale = (_prefs?.getDouble('font_scale') ?? 1.0).clamp(0.9, 1.15);
    _defaultQuality = _prefs?.getInt('default_quality') ?? 80;
    _preferredCodec = _prefs?.getString('player_codec') ?? 'AUTO';
    _autoNextPart = _prefs?.getBool('player_auto_next') ?? true;
    _searchHistory = _prefs?.getStringList('search_history') ?? [];

    _danmakuSettings = DanmakuSettings(
      enabled: _prefs?.getBool('dm_enabled') ?? true,
      opacity: _prefs?.getDouble('dm_opacity') ?? 0.85,
      fontSizeScale: _prefs?.getDouble('dm_font_scale') ?? 1.0,
      speed: _prefs?.getDouble('dm_speed') ?? 8.0,
      displayArea: _prefs?.getDouble('dm_area') ?? 0.75,
      showTop: _prefs?.getBool('dm_top') ?? true,
      showBottom: _prefs?.getBool('dm_bottom') ?? true,
      showScroll: _prefs?.getBool('dm_scroll') ?? true,
      blockColorful: _prefs?.getBool('dm_block_color') ?? false,
      preventSubtitleOverlap: _prefs?.getBool('dm_prevent_sub') ?? true,
      blockedKeywords: _prefs?.getStringList('dm_blocked_kw') ?? const [],
    );

    await refreshUser();
  }

  Future<void> refreshUser() async {
    _currentUser = await AuthApi.fetchCurrentUser();
    notifyListeners();
    if (_currentUser != null) {
      await refreshUnread();
    } else {
      _unread = const UnreadSummary();
      notifyListeners();
    }
  }

  Future<void> refreshUnread() async {
    if (_currentUser == null) return;
    try {
      _unread = await MessageApi.fetchUnreadSummary();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> logout() async {
    await AuthApi.logout();
    _currentUser = null;
    _unread = const UnreadSummary();
    notifyListeners();
  }

  Future<void> setSkin(BiliSkin nextSkin) async {
    _skinId = nextSkin.id;
    _coloredHeader = nextSkin.defaultColoredHeader;
    await _prefs?.setString('skin_id', _skinId);
    await _prefs?.setBool('colored_header', _coloredHeader);
    notifyListeners();
  }

  Future<void> setColoredHeader(bool value) async {
    _coloredHeader = value;
    await _prefs?.setBool('colored_header', value);
    notifyListeners();
  }

  Future<void> toggleDarkLightQuick() async {
    if (skin.isDark) {
      await setSkin(BiliSkins.cleanWhite);
    } else {
      await setSkin(BiliSkins.nightBlack);
    }
  }

  Future<void> setFontScale(double scale) async {
    _fontScale = scale.clamp(0.9, 1.15);
    await _prefs?.setDouble('font_scale', _fontScale);
    notifyListeners();
  }

  Future<void> setDefaultQuality(int qn) async {
    _defaultQuality = qn;
    await _prefs?.setInt('default_quality', qn);
    notifyListeners();
  }

  Future<void> setPreferredCodec(String codec) async {
    _preferredCodec = codec;
    await _prefs?.setString('player_codec', codec);
    notifyListeners();
  }

  Future<void> setAutoNextPart(bool value) async {
    _autoNextPart = value;
    await _prefs?.setBool('player_auto_next', value);
    notifyListeners();
  }

  Future<void> updateDanmakuSettings(DanmakuSettings next) async {
    _danmakuSettings = next;
    await _prefs?.setBool('dm_enabled', next.enabled);
    await _prefs?.setDouble('dm_opacity', next.opacity);
    await _prefs?.setDouble('dm_font_scale', next.fontSizeScale);
    await _prefs?.setDouble('dm_speed', next.speed);
    await _prefs?.setDouble('dm_area', next.displayArea);
    await _prefs?.setBool('dm_top', next.showTop);
    await _prefs?.setBool('dm_bottom', next.showBottom);
    await _prefs?.setBool('dm_scroll', next.showScroll);
    await _prefs?.setBool('dm_block_color', next.blockColorful);
    await _prefs?.setBool('dm_prevent_sub', next.preventSubtitleOverlap);
    await _prefs?.setStringList('dm_blocked_kw', next.blockedKeywords);
    notifyListeners();
  }

  Future<void> addSearchHistory(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    _searchHistory.remove(trimmed);
    _searchHistory.insert(0, trimmed);
    if (_searchHistory.length > 20) {
      _searchHistory = _searchHistory.sublist(0, 20);
    }
    await _prefs?.setStringList('search_history', _searchHistory);
    notifyListeners();
  }

  Future<void> removeSearchHistory(String keyword) async {
    _searchHistory.remove(keyword);
    await _prefs?.setStringList('search_history', _searchHistory);
    notifyListeners();
  }

  Future<void> clearSearchHistory() async {
    _searchHistory.clear();
    await _prefs?.setStringList('search_history', _searchHistory);
    notifyListeners();
  }
}
