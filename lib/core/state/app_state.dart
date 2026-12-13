import 'dart:async';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/user_models.dart';
import '../api/auth_api.dart';
import '../api/message_api.dart';

class ThemePreference {
  final bool isDark;
  final double fontScale;
  final bool reduceMotion;

  const ThemePreference({
    required this.isDark,
    required this.fontScale,
    this.reduceMotion = false,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ThemePreference &&
          isDark == other.isDark &&
          fontScale == other.fontScale &&
          reduceMotion == other.reduceMotion;

  @override
  int get hashCode => Object.hash(isDark, fontScale, reduceMotion);
}

enum DanmakuFont {
  recommended('推荐', 'Noto Sans SC'),
  system('微软雅黑', 'Microsoft YaHei'),
  hei('黑体', 'SimHei');

  const DanmakuFont(this.label, this.family);
  final String label;
  final String family;

  static DanmakuFont fromName(String? name) =>
      values.where((font) => font.name == name).firstOrNull ?? recommended;
}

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

  /// 1:1 Bilibili settings additions:
  /// - [densityLevel]: 0 (show all) .. 10 (strict shield / low density), default 3
  /// - [blockAdvanced]: filter special/reverse/JSON modes 6/7/8/9
  /// - [strokeStyle]: 0 = 描边, 1 = 重墨, 2 = 45°投影
  /// - [boldFont]: crisp bold danmaku typeface
  /// - [mergeDuplicate]: collapse identical burst danmaku within 3s window
  final int densityLevel;
  final bool blockAdvanced;
  final int strokeStyle;
  final bool boldFont;
  final DanmakuFont font;
  final bool mergeDuplicate;
  final bool showHighEnergyBar;
  final bool showMiniProgressBar;
  final bool blockGuest;
  final bool enableRegexBlock;
  final bool followScreenScale;
  final List<String> blockedMidHashes;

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
    this.densityLevel = 3,
    this.blockAdvanced = true,
    this.strokeStyle = 0,
    this.boldFont = true,
    this.font = DanmakuFont.recommended,
    this.mergeDuplicate = true,
    this.showHighEnergyBar = true,
    this.showMiniProgressBar = true,
    this.blockGuest = false,
    this.enableRegexBlock = false,
    this.followScreenScale = false,
    this.blockedMidHashes = const [],
  });

  static const DanmakuSettings defaults = DanmakuSettings();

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
    int? densityLevel,
    bool? blockAdvanced,
    int? strokeStyle,
    bool? boldFont,
    DanmakuFont? font,
    bool? mergeDuplicate,
    bool? showHighEnergyBar,
    bool? showMiniProgressBar,
    bool? blockGuest,
    bool? enableRegexBlock,
    bool? followScreenScale,
    List<String>? blockedMidHashes,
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
      densityLevel: densityLevel ?? this.densityLevel,
      blockAdvanced: blockAdvanced ?? this.blockAdvanced,
      strokeStyle: strokeStyle ?? this.strokeStyle,
      boldFont: boldFont ?? this.boldFont,
      font: font ?? this.font,
      mergeDuplicate: mergeDuplicate ?? this.mergeDuplicate,
      showHighEnergyBar: showHighEnergyBar ?? this.showHighEnergyBar,
      showMiniProgressBar: showMiniProgressBar ?? this.showMiniProgressBar,
      blockGuest: blockGuest ?? this.blockGuest,
      enableRegexBlock: enableRegexBlock ?? this.enableRegexBlock,
      followScreenScale: followScreenScale ?? this.followScreenScale,
      blockedMidHashes: blockedMidHashes ?? this.blockedMidHashes,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DanmakuSettings &&
          enabled == other.enabled &&
          opacity == other.opacity &&
          fontSizeScale == other.fontSizeScale &&
          speed == other.speed &&
          displayArea == other.displayArea &&
          showTop == other.showTop &&
          showBottom == other.showBottom &&
          showScroll == other.showScroll &&
          blockColorful == other.blockColorful &&
          preventSubtitleOverlap == other.preventSubtitleOverlap &&
          densityLevel == other.densityLevel &&
          blockAdvanced == other.blockAdvanced &&
          strokeStyle == other.strokeStyle &&
          boldFont == other.boldFont &&
          font == other.font &&
          mergeDuplicate == other.mergeDuplicate &&
          showHighEnergyBar == other.showHighEnergyBar &&
          showMiniProgressBar == other.showMiniProgressBar &&
          blockGuest == other.blockGuest &&
          enableRegexBlock == other.enableRegexBlock &&
          followScreenScale == other.followScreenScale &&
          listEquals(blockedKeywords, other.blockedKeywords) &&
          listEquals(blockedMidHashes, other.blockedMidHashes);

  @override
  int get hashCode => Object.hashAll([
        enabled,
        opacity,
        fontSizeScale,
        speed,
        displayArea,
        showTop,
        showBottom,
        showScroll,
        blockColorful,
        preventSubtitleOverlap,
        densityLevel,
        blockAdvanced,
        strokeStyle,
        boldFont,
        font,
        mergeDuplicate,
        showHighEnergyBar,
        showMiniProgressBar,
        blockGuest,
        enableRegexBlock,
        followScreenScale,
        Object.hashAll(blockedKeywords),
        Object.hashAll(blockedMidHashes),
      ]);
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

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UnreadSummary &&
          at == other.at &&
          reply == other.reply &&
          like == other.like &&
          whisper == other.whisper;

  @override
  int get hashCode => Object.hash(at, reply, like, whisper);
}

class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  SharedPreferences? _prefs;
  BiliUser? _currentUser;
  bool _isDark = false;
  double _fontScale = 1.0;
  bool _reduceMotion = false;
  bool _smoothWheel = true;
  int _defaultQuality = 80;
  String _preferredCodec = 'AUTO';
  int? _preferredAudioId;
  bool _autoNextPart = true;
  bool _loudnessNorm = false;
  double _subtitleFontSize = 18.0;
  double _subtitleBgOpacity = 0.62;
  double _subtitleBottomMargin = 26.0;
  double _playerVolume = 85.0;
  double _playerSpeed = 1.0;
  DanmakuSettings _danmakuSettings = DanmakuSettings.defaults;
  List<String> _searchHistory = [];
  UnreadSummary _unread = const UnreadSummary();

  Timer? _danmakuSaveTimer;
  Timer? _playerPrefsSaveTimer;
  Timer? _unreadPollTimer;
  int _authEpoch = 0;
  bool _logoutInFlight = false;

  /// Scoped ValueNotifiers prevent unrelated mutations (danmaku slider drag,
  /// unread polling, search history) from rebuilding the root MaterialApp or
  /// triggering auth listeners!
  final ValueNotifier<ThemePreference> themeNotifier = ValueNotifier(
    const ThemePreference(
      isDark: false,
      fontScale: 1.0,
    ),
  );
  final ValueNotifier<DanmakuSettings> danmakuNotifier = ValueNotifier(
    DanmakuSettings.defaults,
  );
  final ValueNotifier<UnreadSummary> unreadNotifier = ValueNotifier(
    const UnreadSummary(),
  );
  final ValueNotifier<BiliUser?> authNotifier = ValueNotifier(null);

  BiliUser? get currentUser => _currentUser;
  int get currentMid => _currentUser?.mid ?? 0;
  bool get isLoggedIn => _currentUser != null;
  bool get isDark => _isDark;
  double get fontScale => _fontScale;
  bool get reduceMotion => _reduceMotion;
  bool get smoothWheel => _smoothWheel;
  int get defaultQuality => _defaultQuality;
  String get preferredCodec => _preferredCodec;
  int? get preferredAudioId => _preferredAudioId;
  bool get autoNextPart => _autoNextPart;
  bool get loudnessNorm => _loudnessNorm;
  double get subtitleFontSize => _subtitleFontSize;
  double get subtitleBgOpacity => _subtitleBgOpacity;
  double get subtitleBottomMargin => _subtitleBottomMargin;
  double get playerVolume => _playerVolume;
  double get playerSpeed => _playerSpeed;
  DanmakuSettings get danmakuSettings => _danmakuSettings;
  List<String> get searchHistory => List.unmodifiable(_searchHistory);
  UnreadSummary get unread => _unread;

  /// Fast local-only initialization (safe to await before window.show / runApp).
  Future<void> initLocal() async {
    _prefs = await SharedPreferences.getInstance();
    final savedDark = _prefs?.getBool('is_dark');
    if (savedDark != null) {
      _isDark = savedDark;
    } else {
      // Seamless one-time migration from legacy skin preference
      final legacySkin = _prefs?.getString('skin_id');
      _isDark = legacySkin == 'night_black' || legacySkin == 'obsidian_gold';
    }
    _fontScale = (_prefs?.getDouble('font_scale') ?? 1.0).clamp(0.9, 1.15);
    _smoothWheel = _prefs?.getBool('smooth_wheel') ?? true;
    _reduceMotion = _prefs?.getBool('reduce_motion') ?? false;
    _defaultQuality = _prefs?.getInt('default_quality') ?? 80;
    _preferredCodec = _prefs?.getString('player_codec') ?? 'AUTO';
    final savedAudio = _prefs?.getInt('player_audio_id');
    _preferredAudioId = (savedAudio != null && savedAudio > 0) ? savedAudio : null;
    _autoNextPart = _prefs?.getBool('player_auto_next') ?? true;
    _loudnessNorm = _prefs?.getBool('player_loudness_norm') ?? false;
    _subtitleFontSize =
        (_prefs?.getDouble('sub_font_size') ?? 18.0).clamp(12.0, 32.0);
    _subtitleBgOpacity =
        (_prefs?.getDouble('sub_bg_opacity') ?? 0.62).clamp(0.0, 0.95);
    _subtitleBottomMargin =
        (_prefs?.getDouble('sub_bottom_margin') ?? 26.0).clamp(12.0, 120.0);
    _playerVolume =
        (_prefs?.getDouble('player_volume') ?? 85.0).clamp(0.0, 100.0);
    _playerSpeed =
        (_prefs?.getDouble('player_speed') ?? 1.0).clamp(0.5, 3.0);
    _searchHistory = _prefs?.getStringList('search_history') ?? [];

    _danmakuSettings = DanmakuSettings(
      enabled: _prefs?.getBool('dm_enabled') ?? true,
      opacity: (_prefs?.getDouble('dm_opacity') ?? 0.85).clamp(0.2, 1.0),
      fontSizeScale:
          (_prefs?.getDouble('dm_font_scale') ?? 1.0).clamp(0.65, 1.5),
      speed: (_prefs?.getDouble('dm_speed') ?? 8.0).clamp(4.0, 13.0),
      displayArea: (_prefs?.getDouble('dm_area') ?? 0.75).clamp(0.25, 1.0),
      showTop: _prefs?.getBool('dm_top') ?? true,
      showBottom: _prefs?.getBool('dm_bottom') ?? true,
      showScroll: _prefs?.getBool('dm_scroll') ?? true,
      blockColorful: _prefs?.getBool('dm_block_color') ?? false,
      preventSubtitleOverlap: _prefs?.getBool('dm_prevent_sub') ?? true,
      blockedKeywords: _prefs?.getStringList('dm_blocked_kw') ?? const [],
      densityLevel: (_prefs?.getInt('dm_density') ?? 3).clamp(0, 10),
      blockAdvanced: _prefs?.getBool('dm_block_adv') ?? true,
      strokeStyle: (_prefs?.getInt('dm_stroke') ?? 0).clamp(0, 2),
      boldFont: _prefs?.getBool('dm_bold') ?? true,
      font: DanmakuFont.fromName(_prefs?.getString('dm_font_family')),
      mergeDuplicate: _prefs?.getBool('dm_merge_dup') ?? true,
      showHighEnergyBar: _prefs?.getBool('player_show_pbp') ?? true,
      showMiniProgressBar: _prefs?.getBool('player_show_mini_bar') ?? true,
      blockGuest: _prefs?.getBool('dm_block_guest') ?? false,
      enableRegexBlock: _prefs?.getBool('dm_regex_block') ?? false,
      followScreenScale: _prefs?.getBool('dm_follow_scale') ?? false,
      blockedMidHashes: _prefs?.getStringList('dm_blocked_mid_hashes') ?? const [],
    );

    _syncThemeNotifier();
    danmakuNotifier.value = _danmakuSettings;
  }

  /// Backward-compatible full init (local + remote user refresh).
  Future<void> init() async {
    await initLocal();
    await refreshUser();
  }

  void _syncThemeNotifier() {
    themeNotifier.value = ThemePreference(
      isDark: _isDark,
      fontScale: _fontScale,
      reduceMotion: _reduceMotion,
    );
  }

  void _syncUnreadPollTimer() {
    if (_currentUser != null) {
      _unreadPollTimer ??= Timer.periodic(
        const Duration(seconds: 75),
        (_) => unawaited(refreshUnread()),
      );
    } else {
      _unreadPollTimer?.cancel();
      _unreadPollTimer = null;
    }
  }

  Future<void> refreshUser() async {
    final epoch = ++_authEpoch;
    BiliUser? fetched;
    try {
      fetched = await AuthApi.fetchCurrentUser();
    } catch (_) {
      // Transient network failure: preserve existing session instead of falsely logging out.
      return;
    }
    if (epoch != _authEpoch) return;
    final changed = _currentUser != fetched;
    _currentUser = fetched;
    if (authNotifier.value != _currentUser) {
      authNotifier.value = _currentUser;
    }
    _syncUnreadPollTimer();
    if (changed) notifyListeners();
    if (_currentUser != null) {
      await refreshUnread();
    } else if (_unread.total != 0) {
      _unread = const UnreadSummary();
      unreadNotifier.value = _unread;
      notifyListeners();
    }
  }

  Future<void> refreshUnread() async {
    if (_currentUser == null) return;
    final epoch = _authEpoch;
    try {
      final next = await MessageApi.fetchUnreadSummary();
      if (epoch != _authEpoch || _currentUser == null) return;
      if (next != _unread) {
        _unread = next;
        unreadNotifier.value = next;
        // Do NOT touch authNotifier or themeNotifier!
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> logout() async {
    if (_logoutInFlight) return;
    _logoutInFlight = true;
    _authEpoch++;
    _unreadPollTimer?.cancel();
    _unreadPollTimer = null;
    try {
      await AuthApi.logout();
      _currentUser = null;
      _unread = const UnreadSummary();
      authNotifier.value = null;
      unreadNotifier.value = _unread;
      notifyListeners();
    } finally {
      _logoutInFlight = false;
    }
  }

  /// Flushes any debounced player/danmaku settings immediately (call before window close).
  Future<void> flushPendingSaves() async {
    final p = _prefs;
    if (p == null) return;
    final hadPlayerPending = _playerPrefsSaveTimer?.isActive ?? false;
    final hadDmPending = _danmakuSaveTimer?.isActive ?? false;
    _playerPrefsSaveTimer?.cancel();
    _danmakuSaveTimer?.cancel();
    if (hadPlayerPending) {
      await Future.wait([
        p.setDouble('player_volume', _playerVolume),
        p.setDouble('player_speed', _playerSpeed),
        p.setDouble('sub_font_size', _subtitleFontSize),
        p.setDouble('sub_bg_opacity', _subtitleBgOpacity),
        p.setDouble('sub_bottom_margin', _subtitleBottomMargin),
      ]);
    }
    if (hadDmPending) {
      await _persistDanmakuSettings(_danmakuSettings);
    }
  }

  Future<void> setDarkMode(bool value) async {
    if (_isDark == value) return;
    _isDark = value;
    await _prefs?.setBool('is_dark', _isDark);
    _syncThemeNotifier();
    notifyListeners();
  }

  Future<void> toggleDarkMode() => setDarkMode(!_isDark);

  Future<void> setReduceMotion(bool value) async {
    if (_reduceMotion == value) return;
    _reduceMotion = value;
    _syncThemeNotifier();
    notifyListeners();
    await _prefs?.setBool('reduce_motion', value);
  }

  Future<void> setSmoothWheel(bool value) async {
    if (_smoothWheel == value) return;
    _smoothWheel = value;
    notifyListeners();
    await _prefs?.setBool('smooth_wheel', value);
  }

  Future<void> setFontScale(double scale) async {
    _fontScale = scale.clamp(0.9, 1.15);
    await _prefs?.setDouble('font_scale', _fontScale);
    _syncThemeNotifier();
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

  Future<void> setPreferredAudioId(int? audioId) async {
    _preferredAudioId = audioId;
    if (audioId == null) {
      await _prefs?.remove('player_audio_id');
    } else {
      await _prefs?.setInt('player_audio_id', audioId);
    }
    notifyListeners();
  }

  Future<void> setAutoNextPart(bool value) async {
    _autoNextPart = value;
    await _prefs?.setBool('player_auto_next', value);
    notifyListeners();
  }

  Future<void> setLoudnessNorm(bool value) async {
    _loudnessNorm = value;
    await _prefs?.setBool('player_loudness_norm', value);
    notifyListeners();
  }

  void setSubtitleStyle({
    double? fontSize,
    double? bgOpacity,
    double? bottomMargin,
  }) {
    if (fontSize != null) _subtitleFontSize = fontSize.clamp(12.0, 32.0);
    if (bgOpacity != null) _subtitleBgOpacity = bgOpacity.clamp(0.0, 0.95);
    if (bottomMargin != null) {
      _subtitleBottomMargin = bottomMargin.clamp(12.0, 120.0);
    }
    _schedulePlayerPrefsSave();
  }

  void setPlayerVolume(double vol) {
    final clamped = vol.clamp(0.0, 100.0);
    if ((_playerVolume - clamped).abs() < 0.01) return;
    _playerVolume = clamped;
    _schedulePlayerPrefsSave();
  }

  void setPlayerSpeed(double speed) {
    final clamped = speed.clamp(0.5, 3.0);
    if ((_playerSpeed - clamped).abs() < 0.001) return;
    _playerSpeed = clamped;
    _schedulePlayerPrefsSave();
  }

  void _schedulePlayerPrefsSave() {
    _playerPrefsSaveTimer?.cancel();
    _playerPrefsSaveTimer = Timer(const Duration(milliseconds: 350), () {
      _prefs?.setDouble('player_volume', _playerVolume);
      _prefs?.setDouble('player_speed', _playerSpeed);
      _prefs?.setDouble('sub_font_size', _subtitleFontSize);
      _prefs?.setDouble('sub_bg_opacity', _subtitleBgOpacity);
      _prefs?.setDouble('sub_bottom_margin', _subtitleBottomMargin);
    });
  }

  /// Updates danmaku settings immediately on [danmakuNotifier] for silky 60fps
  /// live preview WITHOUT rebuilding root MaterialApp, and debounces disk writes.
  Future<void> updateDanmakuSettings(DanmakuSettings next) async {
    if (next == _danmakuSettings) return;
    _danmakuSettings = next;
    danmakuNotifier.value = next;
    _danmakuSaveTimer?.cancel();
    _danmakuSaveTimer = Timer(const Duration(milliseconds: 280), () {
      _persistDanmakuSettings(_danmakuSettings);
    });
  }

  Future<void> resetDanmakuSettings() async {
    await updateDanmakuSettings(DanmakuSettings.defaults);
  }

  Future<void> _persistDanmakuSettings(DanmakuSettings s) async {
    final p = _prefs;
    if (p == null) return;
    await Future.wait([
      p.setBool('dm_enabled', s.enabled),
      p.setDouble('dm_opacity', s.opacity),
      p.setDouble('dm_font_scale', s.fontSizeScale),
      p.setDouble('dm_speed', s.speed),
      p.setDouble('dm_area', s.displayArea),
      p.setBool('dm_top', s.showTop),
      p.setBool('dm_bottom', s.showBottom),
      p.setBool('dm_scroll', s.showScroll),
      p.setBool('dm_block_color', s.blockColorful),
      p.setBool('dm_prevent_sub', s.preventSubtitleOverlap),
      p.setStringList('dm_blocked_kw', s.blockedKeywords),
      p.setInt('dm_density', s.densityLevel),
      p.setBool('dm_block_adv', s.blockAdvanced),
      p.setInt('dm_stroke', s.strokeStyle),
      p.setBool('dm_bold', s.boldFont),
      p.setString('dm_font_family', s.font.name),
      p.setBool('dm_merge_dup', s.mergeDuplicate),
      p.setBool('player_show_pbp', s.showHighEnergyBar),
      p.setBool('player_show_mini_bar', s.showMiniProgressBar),
      p.setBool('dm_block_guest', s.blockGuest),
      p.setBool('dm_regex_block', s.enableRegexBlock),
      p.setBool('dm_follow_scale', s.followScreenScale),
      p.setStringList('dm_blocked_mid_hashes', s.blockedMidHashes),
    ]);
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
