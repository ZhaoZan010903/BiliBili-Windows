import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';
import '../../app.dart';
import '../../core/api/video_api.dart';
import '../../core/constants/bili_constants.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_scroll.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../core/utils/video_link.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_icons.dart';
import 'bili_progress_bar.dart';
import 'danmaku_overlay.dart';
import 'playback_timer.dart';

enum _PlayerPopover {
  none,
  quality,
  speed,
  danmaku,
  settings,
  subtitle,
  chapters,
  episodes,
  danmakuSendStyle,
  liveLine,
}

enum _AspectMode { auto, r16x9, r4x3, cover }

class BiliVideoPlayer extends StatefulWidget {
  /// Logical media identity (e.g. `'$bvid-$cid'`).
  /// Position is ONLY preserved across stream URL reloads when [mediaKey] stays identical.
  final String? mediaKey;
  final String title;
  final String? videoUrl;
  final List<String> videoBackupUrls;
  final String? audioUrl;
  final List<String> audioBackupUrls;
  final Duration initialPosition;
  final bool isLive;
  final bool loadingStream;
  final String? streamError;
  final List<VideoQualityOption> qualities;
  final int currentQuality;
  final ValueChanged<int>? onQualityChanged;
  final List<String> availableCodecs;
  final String currentCodec;
  final String? activeCodecDetail;
  final int? activeVideoBitrate;
  final String? activeVideoFps;
  final ValueChanged<String>? onCodecChanged;
  final List<DashMediaStream> audioOptions;
  final int? currentAudioId;
  final ValueChanged<int>? onAudioChanged;
  final VoidCallback? onRetry;
  final List<DanmakuItem> danmakus;
  final DanmakuController? danmakuController;
  final int danmakuCount;
  final VideoShotData? videoShot;
  final List<VideoChapterPoint> chapters;
  final List<double> highEnergyCurve;
  final List<SubtitleTrackInfo> subtitleTracks;
  final String onlineTotal;
  final int resumeTimeMs;
  final String? shareUrl;
  final bool hasPrevEpisode;
  final bool hasNextEpisode;
  final VoidCallback? onPrevEpisode;
  final VoidCallback? onNextEpisode;
  final List<({String title, String subtitle})> episodes;
  final int currentEpisodeIndex;
  final ValueChanged<int>? onSelectEpisode;
  final Future<void> Function(String text, int color, int mode)? onSendDanmaku;
  final VoidCallback? onTripleShortcutStart;
  final VoidCallback? onTripleShortcutEnd;
  final ValueChanged<Duration>? onPositionTick;
  final VoidCallback? onVideoCompleted;
  final VoidCallback? onPreventAutoNext;
  final bool isWidescreen;
  final ValueChanged<bool>? onToggleWidescreen;
  final bool isWebFullscreen;
  final ValueChanged<bool>? onToggleWebFullscreen;
  final bool isFullscreen;
  final ValueChanged<bool>? onToggleFullscreen;

  // Plan A — Official Bilibili Desktop/Web Player Parity Contract
  final List<VideoItem> relatedVideos;
  final String? nextEpisodeTitle;
  final ValueChanged<VideoItem>? onSelectRelatedVideo;
  final bool isPipMode;
  final VoidCallback? onTogglePip;
  final bool lightsOff;
  final VoidCallback? onToggleLightsOff;
  final ValueChanged<VideoQualityOption>? onQualityBlocked;
  final Future<void> Function(DanmakuItem item)? onLikeDanmaku;
  final Set<int> likedDanmakuIds;
  final ValueChanged<String>? onBlockDanmakuSender;
  final ValueNotifier<double>? tripleHoldProgressNotifier;
  final int? danmakuSendColor;
  final int? danmakuSendMode;
  final int? danmakuSendFontSize;
  final void Function(int color, int mode, int fontSize)?
      onDanmakuSendStyleChanged;
  final Future<void> Function(String text, int color, int mode, int fontSize)?
      onSendDanmakuEx;
  final List<String> liveLineLabels;
  final int currentLiveLineIndex;
  final ValueChanged<int>? onSelectLiveLine;
  final bool skipOpEdEnabled;
  final ValueChanged<bool>? onToggleSkipOpEd;

  const BiliVideoPlayer({
    super.key,
    this.mediaKey,
    required this.title,
    this.videoUrl,
    this.videoBackupUrls = const [],
    this.audioUrl,
    this.audioBackupUrls = const [],
    this.initialPosition = Duration.zero,
    this.isLive = false,
    this.loadingStream = false,
    this.streamError,
    this.qualities = const [],
    this.currentQuality = 80,
    this.onQualityChanged,
    this.availableCodecs = const [],
    this.currentCodec = 'AUTO',
    this.activeCodecDetail,
    this.activeVideoBitrate,
    this.activeVideoFps,
    this.onCodecChanged,
    this.audioOptions = const [],
    this.currentAudioId,
    this.onAudioChanged,
    this.onRetry,
    this.danmakus = const [],
    this.danmakuController,
    this.danmakuCount = 0,
    this.videoShot,
    this.chapters = const [],
    this.highEnergyCurve = const [],
    this.subtitleTracks = const [],
    this.onlineTotal = '',
    this.resumeTimeMs = 0,
    this.shareUrl,
    this.hasPrevEpisode = false,
    this.hasNextEpisode = false,
    this.onPrevEpisode,
    this.onNextEpisode,
    this.episodes = const [],
    this.currentEpisodeIndex = 0,
    this.onSelectEpisode,
    this.onSendDanmaku,
    this.onTripleShortcutStart,
    this.onTripleShortcutEnd,
    this.onPositionTick,
    this.onVideoCompleted,
    this.onPreventAutoNext,
    this.isWidescreen = false,
    this.onToggleWidescreen,
    this.isWebFullscreen = false,
    this.onToggleWebFullscreen,
    this.isFullscreen = false,
    this.onToggleFullscreen,
    this.relatedVideos = const [],
    this.nextEpisodeTitle,
    this.onSelectRelatedVideo,
    this.isPipMode = false,
    this.onTogglePip,
    this.lightsOff = false,
    this.onToggleLightsOff,
    this.onQualityBlocked,
    this.onLikeDanmaku,
    this.likedDanmakuIds = const {},
    this.onBlockDanmakuSender,
    this.tripleHoldProgressNotifier,
    this.danmakuSendColor,
    this.danmakuSendMode,
    this.danmakuSendFontSize,
    this.onDanmakuSendStyleChanged,
    this.onSendDanmakuEx,
    this.liveLineLabels = const [],
    this.currentLiveLineIndex = 0,
    this.onSelectLiveLine,
    this.skipOpEdEnabled = false,
    this.onToggleSkipOpEd,
  });

  @override
  State<BiliVideoPlayer> createState() => BiliVideoPlayerState();
}

/// Reserve the actual controls first. The input and chapter title share
/// the remainder, including on small web-fullscreen windows.
class PlayerBarLayout {
  final bool compact;
  final bool narrow;
  final bool showInput;
  final double chapterWidth;
  final double qualityWidth;
  final double timeWidth;
  final double buttonWidth;
  final double speedWidth;

  const PlayerBarLayout._({
    required this.compact,
    required this.narrow,
    required this.showInput,
    required this.chapterWidth,
    required this.qualityWidth,
    required this.timeWidth,
    required this.buttonWidth,
    required this.speedWidth,
  });

  factory PlayerBarLayout(BiliVideoPlayer player, double width) {
    final vod = !player.isLive;
    final full = player.isFullscreen;
    final episodes =
        vod && player.episodes.length > 1 && player.onSelectEpisode != null;
    // Always present: play, volume, settings and fullscreen.
    final icons = 4 +
        (vod || player.danmakuController != null ? 2 : 0) +
        (vod && player.hasNextEpisode ? 1 : 0) +
        (!full && player.onTogglePip != null ? 1 : 0) +
        (vod && player.hasPrevEpisode ? 1 : 0) +
        (vod && player.subtitleTracks.isNotEmpty ? 1 : 0) +
        (!full && player.onToggleWidescreen != null ? 1 : 0) +
        (!full && player.onToggleWebFullscreen != null ? 1 : 0);
    final fixed = 24 +
        icons * 34 +
        (vod ? 156 + 56 : 0) +
        (episodes ? 48 : 0) +
        (vod && player.chapters.isNotEmpty ? 48 : 0) +
        (player.qualities.isNotEmpty ? 100 : 0) +
        (!vod && player.liveLineLabels.length > 1 ? 100 : 0);
    final spare = width - fixed;
    final compact = spare < 0;
    final narrow = compact && width < 570;
    final input = vod &&
        (player.onSendDanmakuEx != null || player.onSendDanmaku != null) &&
        (full || player.isWebFullscreen || width >= 960) &&
        spare >= 222;
    return PlayerBarLayout._(
      compact: compact,
      narrow: narrow,
      showInput: input,
      chapterWidth: (spare - (input ? 240 : 0)).clamp(0.0, 168.0),
      qualityWidth: narrow
          ? 60
          : compact
              ? 70
              : 100,
      timeWidth: narrow
          ? 64
          : compact
              ? 122
              : 156,
      buttonWidth: narrow
          ? 42
          : compact
              ? 44
              : 48,
      speedWidth: narrow
          ? 50
          : compact
              ? 54
              : 56,
    );
  }
}

class BiliVideoPlayerState extends State<BiliVideoPlayer>
    with RouteAware, TickerProviderStateMixin {
  static const List<int> _biliDmColors = [
    0xFFFFFF,
    0xFE0302,
    0xFF7204,
    0xFFFF00,
    0x00CD00,
    0x00AEEC,
    0x39C5BB,
    0xCC0273,
    0xFF6699,
    0x9B9B9B,
  ];

  static const Map<int, String> _biliDmColorNames = {
    0xFFFFFF: '白色',
    0xFE0302: '红色',
    0xFF7204: '橙色',
    0xFFFF00: '纯黄色',
    0x00CD00: '绿色',
    0x00AEEC: 'B站蓝',
    0x39C5BB: '初音绿',
    0xCC0273: '洋红色',
    0xFF6699: 'B站粉',
    0x9B9B9B: '灰色',
  };

  static const List<double> _speedOptions = [
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    2.0,
    3.0,
  ];

  late final Player _player;
  late final VideoController _videoController;
  final FocusNode _focusNode = FocusNode();
  final FocusNode _blockKeywordFocusNode = FocusNode();
  final FocusNode _danmakuInputFocusNode = FocusNode();
  final TextEditingController _blockKeywordInput = TextEditingController();
  final TextEditingController _danmakuInput = TextEditingController();
  final ScrollController _postRollScrollCtrl = BiliScrollController();

  // Anchor for hover volume popover + DanmakuOverlay hit-testing
  final GlobalKey _playerStackKey = GlobalKey();
  final GlobalKey<DanmakuOverlayState> _danmakuOverlayKey = GlobalKey();
  final LayerLink _volumeLayerLink = LayerLink();
  final GlobalKey _episodesBtnKey = GlobalKey();
  final GlobalKey _chaptersBtnKey = GlobalKey();
  final GlobalKey _subtitleBtnKey = GlobalKey();
  final GlobalKey _dmStyleBtnKey = GlobalKey();
  final GlobalKey _dmSettingsBtnKey = GlobalKey();
  final GlobalKey _qualityBtnKey = GlobalKey();
  final GlobalKey _speedBtnKey = GlobalKey();
  final GlobalKey _settingsBtnKey = GlobalKey();
  final GlobalKey _liveLineBtnKey = GlobalKey();
  final Map<_PlayerPopover, ({double left, Alignment origin})>
      _cachedPopoverAnchors = {};

  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> _duration = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> _buffered = ValueNotifier(Duration.zero);
  final ValueNotifier<bool> _playing = ValueNotifier(false);
  final ValueNotifier<bool> _buffering = ValueNotifier(false);
  final ValueNotifier<bool> _showBufferingIndicator = ValueNotifier(false);

  // Cached merged listenables (never created inline inside build())
  late final Listenable _bufferPosListenable;
  late final Listenable _miniProgressListenable;
  late final Listenable _playerSettingsListenable;

  // Center play/pause ripple, controls chrome sync, HUD & post-roll controllers
  late final AnimationController _rippleCtrl;
  late final AnimationController _postRollCountdownCtrl;
  late final AnimationController _controlsAnimCtrl;
  late final CurvedAnimation _controlsCurve;
  late final AnimationController _hudCtrl;
  late final CurvedAnimation _hudCurve;
  bool _rippleShowsPlay = true;

  double _volume = 85;
  double _lastNonZeroVolume = 85;
  double _speed = 1.0;
  bool _showRemainingTime = false;
  double _lastPlayerWidth = 800.0;
  double _lastPlayerHeight = 450.0;

  // Embedded danmaku bar state (synced with optional parent contract)
  int _dmSendColor = 0xFFFFFF;
  int _dmSendMode = 1; // 1=scroll, 5=top, 4=bottom
  int _dmSendFontSize = 25; // 18=small, 25=standard
  bool _sendingDanmaku = false;

  // Zero-lag single-click pause with instant double-click fullscreen rollback
  DateTime? _lastCanvasTapAt;
  Offset? _lastCanvasTapPos;
  bool _toggledPlayOnLastTap = false;

  // Hold-to-fast-forward (long-press + hold Right Arrow)
  bool _fastForwardActive = false;
  double _fastForwardRate = 2.0;
  DateTime? _rightArrowDownAt;

  // Pro Player Modes & Popovers
  _PlayerPopover _activePopover = _PlayerPopover.none;
  bool _volumeHovering = false;
  Timer? _volumeCloseTimer;
  _AspectMode _aspectMode = _AspectMode.auto;
  bool _mirrored = false;
  bool _singleLoop = false;
  bool _alwaysOnTop = false;
  bool _enteredOsFullscreen = false;
  bool _showStatsOverlay = false;

  // A-B Loop state
  Duration? _abPointA;
  Duration? _abPointB;
  DateTime? _lastAbLoopSeekAt;

  // Live libmpv Nerd Stats properties
  String _mpvHwdecCurrent = '--';
  String _mpvEstimatedFps = '--';
  String _mpvFrameDrops = '0';
  String _mpvAvSync = '--';
  bool _pollingStats = false;

  // Ending / Post-Roll Overlay (`播完后界面`)
  bool _showPostRoll = false;
  int _autoNextCountdown = 0;
  Timer? _autoNextTimer;
  late final PlaybackTimer _sleepTimer;
  bool _pausedByTimer = false;
  bool get preventsAutoNext => _sleepTimer.atEnd || _pausedByTimer;
  double _lastTripleHudProgress = 0.0;

  // Native WindowManager listener for OS fullscreen resync & blur cleanup
  Window? _listenedWindow;
  ListenerId? _windowListenerId;

  // RouteAware lifecycle (PageRoute only; guards against background audio bleed)
  PageRoute<dynamic>? _subscribedRoute;
  bool _isRouteCovered = false;
  bool _wasPlayingBeforeCover = false;

  // Subtitles state (primary + bilingual secondary + race guards + bounded cache)
  static const int _maxSubtitleCacheEntries = 12;
  SubtitleTrackInfo? _activeSubtitleTrack;
  SubtitleTrackInfo? _secondarySubtitleTrack;
  List<SubtitleCue> _subtitleCues = const [];
  List<SubtitleCue> _secondarySubtitleCues = const [];
  bool _loadingSubtitle = false;
  bool _loadingSecondarySubtitle = false;
  int _primarySubSeq = 0;
  int _secondarySubSeq = 0;
  final Map<String, List<SubtitleCue>> _subtitleCache = {};
  double _subFontSize = 18.0;
  double _subBgOpacity = 0.62;
  double _subBottomMargin = 26.0;

  // Resume playback & screenshot toasts
  bool _resumeDismissed = false;
  Timer? _resumeHideTimer;
  String? _screenshotSavedPath;
  String? _lastScreenshotPath;
  Timer? _screenshotToastTimer;

  // Controls visibility, buffering debounce & HUD (with cached message for smooth fade-out)
  bool _showControls = true;
  bool _scrubbing = false;
  String? _hudMessage;
  String _lastHudMessage = '';
  bool _hudInstantEnter = false;
  Timer? _hideControlsTimer;
  final Stopwatch _controlsIdle = Stopwatch();
  Timer? _hudTimer;
  Timer? _bufferingDebounceTimer;
  Timer? _statsTimer;

  // Stream loading, media identity, sequence guard & CDN failover
  String? _loadedMediaKey;
  String? _loadedStreamKey;
  Duration _pendingSeekPosition = Duration.zero;
  int _openSeq = 0;
  int _videoMirrorIndex = 0;
  int _audioMirrorIndex = 0;
  bool _failoverInProgress = false;
  String? _internalError;

  final List<StreamSubscription> _subs = [];

  Duration get currentPosition => _position.value;
  bool get isPlaying => _playing.value;

  bool get _canSendDanmaku =>
      widget.onSendDanmakuEx != null || widget.onSendDanmaku != null;

  bool get _danmakuAvailable =>
      !widget.isLive || widget.danmakuController != null;

  void seekTo(Duration target) {
    if (widget.isLive) return;
    _dismissPostRoll();
    _danmakuOverlayKey.currentState?.dismissInspection();
    _player.seek(target);
    _revealControls();
  }

  bool _topControlsFocused = false;
  bool _bottomControlsFocused = false;
  bool get _controlsFocused => _topControlsFocused || _bottomControlsFocused;

  bool get _hasPinnedControls =>
      _scrubbing ||
      _controlsFocused ||
      _showPostRoll ||
      _activePopover != _PlayerPopover.none ||
      _volumeHovering ||
      _danmakuInputFocusNode.hasFocus ||
      _blockKeywordFocusNode.hasFocus;

  @override
  void initState() {
    super.initState();
    _volume = AppState.instance.playerVolume;
    _lastNonZeroVolume = _volume > 0 ? _volume : 85.0;
    _speed = widget.isLive ? 1.0 : AppState.instance.playerSpeed;
    _subFontSize = AppState.instance.subtitleFontSize;
    _subBgOpacity = AppState.instance.subtitleBgOpacity;
    _subBottomMargin = AppState.instance.subtitleBottomMargin;
    _dmSendColor = widget.danmakuSendColor ?? 0xFFFFFF;
    _dmSendMode = widget.danmakuSendMode ?? 1;
    _dmSendFontSize = widget.danmakuSendFontSize ?? 25;
    _pendingSeekPosition = widget.initialPosition;
    _sleepTimer = PlaybackTimer(_pauseForTimer);

    _bufferPosListenable = Listenable.merge([_buffered, _position]);
    _miniProgressListenable =
        Listenable.merge([_position, _duration, _buffered]);
    _playerSettingsListenable = Listenable.merge([
      AppState.instance,
      AppState.instance.danmakuNotifier,
    ]);

    _rippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _postRollCountdownCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
    _controlsAnimCtrl = AnimationController(
      vsync: this,
      value: 1.0,
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 140),
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed && !_showControls && mounted) {
          setState(() {});
        }
      });
    _controlsCurve = CurvedAnimation(
      parent: _controlsAnimCtrl,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );
    _hudCtrl = AnimationController(
      vsync: this,
      value: 0.0,
      duration: const Duration(milliseconds: 150),
      reverseDuration: const Duration(milliseconds: 140),
    );
    _hudCurve = CurvedAnimation(
      parent: _hudCtrl,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );

    _player = Player(
      configuration: const PlayerConfiguration(
        bufferSize: 64 * 1024 * 1024,
      ),
    );
    _videoController = VideoController(_player);

    _subs.add(_player.stream.position.listen((d) {
      if (!_scrubbing) _position.value = d;
      widget.onPositionTick?.call(d);
      // Enforce A-B Loop seamlessly if active
      final a = _abPointA;
      final b = _abPointB;
      if (!widget.isLive && a != null && b != null && b > a && !_scrubbing) {
        if (d >= b) {
          final now = DateTime.now();
          if (_lastAbLoopSeekAt == null ||
              now.difference(_lastAbLoopSeekAt!).inMilliseconds > 350) {
            _lastAbLoopSeekAt = now;
            _player.seek(a);
          }
        }
      }
    }));
    _subs.add(_player.stream.duration.listen((d) => _duration.value = d));
    _subs.add(_player.stream.buffer.listen((d) => _buffered.value = d));
    _subs.add(_player.stream.playing.listen((p) {
      if (p && _pausedByTimer) {
        _player.pause();
        return;
      }
      _playing.value = p;
      if (p && _showPostRoll && mounted) {
        _dismissPostRoll();
      }
      if (mounted) _scheduleHideControls();
    }));
    _subs.add(_player.stream.buffering.listen((b) {
      _buffering.value = b;
      _bufferingDebounceTimer?.cancel();
      if (b) {
        _bufferingDebounceTimer = Timer(const Duration(milliseconds: 180), () {
          if (mounted && _buffering.value) {
            _showBufferingIndicator.value = true;
          }
        });
      } else {
        _showBufferingIndicator.value = false;
      }
    }));
    _subs.add(_player.stream.completed.listen((done) {
      if (done && !widget.isLive && !_singleLoop) {
        _handlePlaybackCompleted();
      }
    }));
    _subs.add(_player.stream.error.listen(_onPlayerStreamError));

    _danmakuInputFocusNode.addListener(_onInputFocusChanged);
    _blockKeywordFocusNode.addListener(_onInputFocusChanged);
    _attachNativeWindowListener();

    _player.setVolume(_volume);
    _openIfNeeded(preservePosition: false);
    _scheduleHideControls();
    _armResumePromptIfNeeded();
  }

  void _attachNativeWindowListener() {
    try {
      final win = WindowManager.instance.getCurrent();
      if (win != null) {
        _listenedWindow = win;
        _windowListenerId = win.addListener(_onNativeWindowEvent);
      }
    } catch (_) {}
  }

  void _onNativeWindowEvent(WindowEvent event) {
    if (!mounted) return;
    if (event is WindowExitedFullScreenEvent) {
      if (_isRouteCovered) return;
      _enteredOsFullscreen = false;
      if (widget.isFullscreen) {
        widget.onToggleFullscreen?.call(false);
      }
    } else if (event is WindowEnteredFullScreenEvent) {
      if (_isRouteCovered) return;
      _enteredOsFullscreen = true;
      if (!widget.isFullscreen) {
        widget.onToggleFullscreen?.call(true);
      }
    } else if (event is WindowBlurredEvent) {
      _rightArrowDownAt = null;
      if (_fastForwardActive) {
        _endHoldFastForward();
      }
      widget.onTripleShortcutEnd?.call();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _subscribedRoute) {
      if (_subscribedRoute != null) {
        appRouteObserver.unsubscribe(this);
      }
      appRouteObserver.subscribe(this, route);
      _subscribedRoute = route;
    }
  }

  @override
  void didPushNext() {
    _isRouteCovered = true;
    _wasPlayingBeforeCover = _playing.value;
    if (_playing.value) {
      _player.pause();
    }
    _rightArrowDownAt = null;
    if (_fastForwardActive) {
      _endHoldFastForward();
    }
    widget.onTripleShortcutEnd?.call();
    _dismissPostRoll();
  }

  @override
  void didPopNext() {
    _isRouteCovered = false;
    if (_wasPlayingBeforeCover) {
      _wasPlayingBeforeCover = false;
      if (mounted) {
        _revealControls();
        _showHud('已暂停，按空格继续播放');
      }
    }
  }

  @override
  void didUpdateWidget(covariant BiliVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.danmakuSendColor != null &&
        widget.danmakuSendColor != oldWidget.danmakuSendColor) {
      _dmSendColor = widget.danmakuSendColor!;
    }
    if (widget.danmakuSendMode != null &&
        widget.danmakuSendMode != oldWidget.danmakuSendMode) {
      _dmSendMode = widget.danmakuSendMode!;
    }
    if (widget.danmakuSendFontSize != null &&
        widget.danmakuSendFontSize != oldWidget.danmakuSendFontSize) {
      _dmSendFontSize = widget.danmakuSendFontSize!;
    }

    final mediaKeyChanged = widget.mediaKey != oldWidget.mediaKey;
    final differentFromLoadedMedia = widget.mediaKey != null &&
        _loadedMediaKey != null &&
        widget.mediaKey != _loadedMediaKey;

    if (mediaKeyChanged || differentFromLoadedMedia) {
      if (_sleepTimer.atEnd) _sleepTimer.cancel();
      _pausedByTimer = false;
      _dismissPostRoll(silent: true);
      _scrubbing = false;
      _danmakuOverlayKey.currentState?.dismissInspection();
      _videoMirrorIndex = 0;
      _audioMirrorIndex = 0;
      _internalError = null;
      _resumeDismissed = false;
      _primarySubSeq++;
      _secondarySubSeq++;
      _subtitleCache.clear();
      _activeSubtitleTrack = null;
      _secondarySubtitleTrack = null;
      _subtitleCues = const [];
      _secondarySubtitleCues = const [];
      _loadingSubtitle = false;
      _loadingSecondarySubtitle = false;
      _abPointA = null;
      _abPointB = null;
      _position.value = Duration.zero;
      _duration.value = Duration.zero;
      _buffered.value = Duration.zero;
      _pendingSeekPosition = widget.initialPosition;
      _loadedStreamKey = null;
      _loadedMediaKey = null;
      _armResumePromptIfNeeded();

      // Immediately stop stale audio when switching episodes before new URL resolves.
      if (widget.videoUrl == null || widget.videoUrl!.isEmpty) {
        _openSeq++;
        _player.stop();
      }
    } else if (oldWidget.resumeTimeMs != widget.resumeTimeMs &&
        widget.resumeTimeMs > 5000) {
      _resumeDismissed = false;
      _armResumePromptIfNeeded();
    }

    if (oldWidget.videoUrl != widget.videoUrl ||
        oldWidget.audioUrl != widget.audioUrl ||
        mediaKeyChanged) {
      _internalError = null;

      final vUrl = widget.videoUrl;
      if (vUrl == null || vUrl.isEmpty) {
        if (oldWidget.videoUrl != null && oldWidget.videoUrl!.isNotEmpty) {
          _openSeq++;
          _loadedStreamKey = null;
          _pendingSeekPosition = widget.initialPosition;
          _player.stop();
        }
        return;
      }

      // Preserve current playback position & play/pause state ONLY when reloading
      // the exact same already-loaded media identity (e.g. quality/codec/audio switch).
      final isSameMediaReload = !mediaKeyChanged &&
          !differentFromLoadedMedia &&
          _loadedMediaKey != null &&
          widget.mediaKey != null &&
          widget.mediaKey == _loadedMediaKey &&
          oldWidget.videoUrl != null &&
          oldWidget.videoUrl!.isNotEmpty;

      // Seamless audio-only hot swap without reloading the video stream!
      if (isSameMediaReload &&
          oldWidget.videoUrl == widget.videoUrl &&
          oldWidget.audioUrl != widget.audioUrl) {
        _audioMirrorIndex = 0;
        _loadedStreamKey =
            '${widget.mediaKey ?? ''}|$vUrl|${widget.audioUrl ?? ''}';
        _swapAudioTrackOnly(widget.audioUrl);
        return;
      }

      _videoMirrorIndex = 0;
      _audioMirrorIndex = 0;
      final wasPlayingBeforeReload = isSameMediaReload ? _playing.value : true;
      _pendingSeekPosition =
          isSameMediaReload ? _position.value : widget.initialPosition;
      _openIfNeeded(
        preservePosition: isSameMediaReload,
        playAfterOpen: wasPlayingBeforeReload,
      );
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _sleepTimer.dispose();
    _openSeq++;
    _rightArrowDownAt = null;
    widget.onTripleShortcutEnd?.call();
    _hideControlsTimer?.cancel();
    _hudTimer?.cancel();
    _bufferingDebounceTimer?.cancel();
    _resumeHideTimer?.cancel();
    _screenshotToastTimer?.cancel();
    _statsTimer?.cancel();
    _volumeCloseTimer?.cancel();
    _autoNextTimer?.cancel();
    _danmakuInputFocusNode.removeListener(_onInputFocusChanged);
    _blockKeywordFocusNode.removeListener(_onInputFocusChanged);

    if (_windowListenerId != null) {
      try {
        _listenedWindow?.removeListener(_windowListenerId!);
      } catch (_) {}
      _windowListenerId = null;
    }

    if (widget.isFullscreen || _enteredOsFullscreen) {
      try {
        WindowManager.instance.getCurrent()?.isFullScreen = false;
      } catch (_) {}
    }
    if (_alwaysOnTop) {
      try {
        WindowManager.instance.getCurrent()?.isAlwaysOnTop = false;
      } catch (_) {}
    }

    for (final s in _subs) {
      s.cancel();
    }
    _rippleCtrl.dispose();
    _postRollCountdownCtrl.dispose();
    _controlsCurve.dispose();
    _controlsAnimCtrl.dispose();
    _hudCurve.dispose();
    _hudCtrl.dispose();
    _position.dispose();
    _duration.dispose();
    _buffered.dispose();
    _playing.dispose();
    _buffering.dispose();
    _showBufferingIndicator.dispose();
    _focusNode.dispose();
    _blockKeywordFocusNode.dispose();
    _danmakuInputFocusNode.dispose();
    _blockKeywordInput.dispose();
    _danmakuInput.dispose();
    _postRollScrollCtrl.dispose();
    _player.dispose();
    super.dispose();
  }

  void _onInputFocusChanged() {
    if (!mounted) return;
    setState(() {});
    if (_danmakuInputFocusNode.hasFocus || _blockKeywordFocusNode.hasFocus) {
      _revealControls();
    } else {
      _scheduleHideControls();
    }
  }

  void _armResumePromptIfNeeded() {
    _resumeHideTimer?.cancel();
    if (widget.resumeTimeMs > 5000 && !widget.isLive) {
      _resumeHideTimer = Timer(const Duration(seconds: 10), () {
        if (mounted) setState(() => _resumeDismissed = true);
      });
    }
  }

  // ===========================================================================
  // ENDING / POST-ROLL OVERLAY (`播完后界面`)
  // ===========================================================================

  String _resolveNextUpTitle() {
    if (widget.nextEpisodeTitle != null &&
        widget.nextEpisodeTitle!.trim().isNotEmpty) {
      return widget.nextEpisodeTitle!.trim();
    }
    if (widget.hasNextEpisode &&
        widget.currentEpisodeIndex + 1 < widget.episodes.length) {
      return widget.episodes[widget.currentEpisodeIndex + 1].title;
    }
    if (widget.relatedVideos.isNotEmpty) {
      return widget.relatedVideos.first.title;
    }
    return '下一集';
  }

  void _pauseForTimer(bool atEnd) {
    if (!mounted) return;
    _pausedByTimer = true;
    _wasPlayingBeforeCover = false;
    _cancelPostRollCountdown();
    widget.onPreventAutoNext?.call();
    _player.pause();
    _revealControls();
    _showHud(atEnd ? '本集播放结束，已暂停' : '定时时间已到，已暂停');
  }

  void _armEndPause() {
    widget.onPreventAutoNext?.call();
    if (_singleLoop) _player.setPlaylistMode(PlaylistMode.none);
    setState(() {
      _singleLoop = false;
      _abPointA = null;
      _abPointB = null;
    });
    if (_showPostRoll) _sleepTimer.consumeCompletion();
  }

  void _handlePlaybackCompleted() {
    if (!mounted) return;
    if (_pausedByTimer || _sleepTimer.consumeCompletion()) return;
    _danmakuOverlayKey.currentState?.dismissInspection();
    final canAdvanceNext = widget.hasNextEpisode ||
        (widget.onSelectRelatedVideo != null &&
            widget.relatedVideos.isNotEmpty);
    final showOverlay =
        widget.hasNextEpisode || widget.relatedVideos.isNotEmpty;

    if (!showOverlay) {
      widget.onVideoCompleted?.call();
      return;
    }

    _autoNextTimer?.cancel();
    final shouldCountdown = AppState.instance.autoNextPart && canAdvanceNext;
    setState(() {
      _showPostRoll = true;
      _showControls = true;
      _activePopover = _PlayerPopover.none;
      _autoNextCountdown = shouldCountdown ? 5 : 0;
    });
    _syncControlsAnim(true);

    if (shouldCountdown) {
      _postRollCountdownCtrl.forward(from: 0.0);
      _autoNextTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || !_showPostRoll) {
          timer.cancel();
          return;
        }
        if (_autoNextCountdown <= 1) {
          timer.cancel();
          _playNextFromPostRoll();
        } else {
          setState(() => _autoNextCountdown--);
        }
      });
    }
  }

  void _playNextFromPostRoll() {
    _dismissPostRoll();
    if (widget.hasNextEpisode) {
      if (widget.onNextEpisode != null) {
        widget.onNextEpisode!();
      } else {
        widget.onVideoCompleted?.call();
      }
      return;
    }
    if (widget.relatedVideos.isNotEmpty &&
        widget.onSelectRelatedVideo != null) {
      widget.onSelectRelatedVideo!(widget.relatedVideos.first);
      return;
    }
    widget.onVideoCompleted?.call();
  }

  void _cancelPostRollCountdown() {
    _autoNextTimer?.cancel();
    _postRollCountdownCtrl.stop();
    if (mounted) {
      setState(() => _autoNextCountdown = 0);
    }
  }

  void _replayCurrentVideo() {
    _pausedByTimer = false;
    _dismissPostRoll();
    _player.seek(Duration.zero);
    _player.play();
    _revealControls();
  }

  void _dismissPostRoll({bool silent = false}) {
    _autoNextTimer?.cancel();
    _postRollCountdownCtrl.stop();
    if (!_showPostRoll && _autoNextCountdown == 0) return;
    _showPostRoll = false;
    _autoNextCountdown = 0;
    if (!silent && mounted) {
      setState(() {});
    }
  }

  // ===========================================================================
  // STREAM OPENING, AUDIO HOT-SWAP, CDN FAILOVER & LIBMPV FILTERS
  // ===========================================================================

  List<String> get _allVideoUrls => [
        if (widget.videoUrl != null && widget.videoUrl!.isNotEmpty)
          widget.videoUrl!,
        ...widget.videoBackupUrls.where((u) => u.isNotEmpty),
      ];

  List<String> get _allAudioUrls => [
        if (widget.audioUrl != null && widget.audioUrl!.isNotEmpty)
          widget.audioUrl!,
        ...widget.audioBackupUrls.where((u) => u.isNotEmpty),
      ];

  Map<String, String> get _effectiveMediaHeaders => widget.isLive
      ? const {
          'Referer': 'https://live.bilibili.com/',
          'User-Agent': BiliConstants.userAgent,
        }
      : BiliConstants.mediaHeaders;

  String get _effectiveReferer =>
      widget.isLive ? 'https://live.bilibili.com/' : BiliConstants.referer;

  Future<void> _swapAudioTrackOnly(String? nextAudio) async {
    final seq = _openSeq;
    final wasPlaying = _playing.value;
    try {
      if (nextAudio != null && nextAudio.isNotEmpty) {
        await _player.setAudioTrack(AudioTrack.uri(nextAudio));
      } else {
        await _player.setAudioTrack(AudioTrack.auto());
      }
      if (!mounted || seq != _openSeq) return;
      _showHud('已无缝切换音轨');
    } catch (_) {
      if (!mounted || seq != _openSeq) return;
      final vUrl = widget.videoUrl;
      if (vUrl != null && vUrl.isNotEmpty) {
        await _openMirrorUrl(
          vUrl,
          audioUrlOverride: nextAudio,
          preservePosition: true,
          playAfterOpen: wasPlaying,
        );
      }
    }
  }

  Future<void> _onPlayerStreamError(String err) async {
    if (!mounted || err.trim().isEmpty || _failoverInProgress) return;
    final lower = err.toLowerCase();
    final audioUrls = _allAudioUrls;
    final activeAudioUrl = audioUrls.isNotEmpty
        ? audioUrls[_audioMirrorIndex.clamp(0, audioUrls.length - 1)]
            .toLowerCase()
        : '';
    final activeAudioPath = activeAudioUrl.isNotEmpty
        ? (Uri.tryParse(activeAudioUrl)?.path.toLowerCase() ?? '')
        : '';

    final matchesAudioStream = lower.contains('audio-files') ||
        lower.contains('audio track') ||
        lower.contains('m4a') ||
        lower.contains('30216') ||
        lower.contains('30232') ||
        lower.contains('30280') ||
        lower.contains('30250') ||
        lower.contains('30251') ||
        (activeAudioUrl.isNotEmpty && lower.contains(activeAudioUrl)) ||
        (activeAudioPath.length > 12 && lower.contains(activeAudioPath));

    final isAudioFailure =
        matchesAudioStream && _audioMirrorIndex + 1 < audioUrls.length;

    final isStreamFailure = lower.contains('loading failed') ||
        lower.contains('failed to open') ||
        lower.contains('http') ||
        lower.contains('403') ||
        lower.contains('404');

    if (!isAudioFailure && !isStreamFailure) return;

    final seq = _openSeq;
    _failoverInProgress = true;
    try {
      if (isAudioFailure) {
        _audioMirrorIndex++;
        final nextAudio = audioUrls[_audioMirrorIndex];
        _showHud('音频线路异常，正在切换备用音轨 #${_audioMirrorIndex + 1}...');
        try {
          await _player.setAudioTrack(AudioTrack.uri(nextAudio));
          return;
        } catch (_) {
          if (!mounted || seq != _openSeq) return;
          final vUrls = _allVideoUrls;
          if (vUrls.isNotEmpty) {
            final vIdx = _videoMirrorIndex.clamp(0, vUrls.length - 1);
            await _openMirrorUrl(
              vUrls[vIdx],
              audioUrlOverride: nextAudio,
              preservePosition: _position.value > const Duration(seconds: 2),
              playAfterOpen: _playing.value,
            );
            return;
          }
        }
      }

      if (isStreamFailure) {
        if (!mounted || seq != _openSeq) return;
        final vUrls = _allVideoUrls;
        if (_videoMirrorIndex + 1 < vUrls.length) {
          _videoMirrorIndex++;
          _showHud('线路异常，正在切换备用线路 #${_videoMirrorIndex + 1}...');
          await _openMirrorUrl(
            vUrls[_videoMirrorIndex],
            preservePosition: _position.value > const Duration(seconds: 2),
            playAfterOpen: true,
          );
        } else if (_audioMirrorIndex + 1 < audioUrls.length &&
            vUrls.isNotEmpty) {
          _audioMirrorIndex++;
          _showHud('音轨线路异常，正在切换备用音轨 #${_audioMirrorIndex + 1}...');
          await _openMirrorUrl(
            vUrls[_videoMirrorIndex.clamp(0, vUrls.length - 1)],
            audioUrlOverride: audioUrls[_audioMirrorIndex],
            preservePosition: _position.value > const Duration(seconds: 2),
            playAfterOpen: true,
          );
        } else {
          if (mounted) {
            setState(() => _internalError = '视频流播放异常，请点击重试或切换画质');
          }
        }
      }
    } finally {
      _failoverInProgress = false;
    }
  }

  Future<bool> _safeSetProperty(
    NativePlayer native,
    String key,
    String value,
  ) async {
    try {
      await native.setProperty(key, value);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _openIfNeeded({
    bool preservePosition = false,
    bool playAfterOpen = true,
  }) async {
    final vUrl = widget.videoUrl;
    if (vUrl == null || vUrl.isEmpty) return;
    final key = '${widget.mediaKey ?? ''}|$vUrl|${widget.audioUrl ?? ''}';
    if (key == _loadedStreamKey) return;
    _loadedStreamKey = key;
    await _openMirrorUrl(
      vUrl,
      preservePosition: preservePosition,
      playAfterOpen: playAfterOpen,
    );
  }

  Future<void> _openMirrorUrl(
    String vUrl, {
    String? audioUrlOverride,
    bool preservePosition = false,
    bool playAfterOpen = true,
  }) async {
    final seq = ++_openSeq;
    final resumePos = widget.isLive
        ? Duration.zero
        : (preservePosition ? _position.value : _pendingSeekPosition);

    final audioUrls = _allAudioUrls;
    final audioUrl = audioUrlOverride ??
        (audioUrls.isNotEmpty
            ? audioUrls[_audioMirrorIndex.clamp(0, audioUrls.length - 1)]
            : '');

    try {
      bool nativeAudioConfigured = false;
      if (_player.platform is NativePlayer) {
        final native = _player.platform as NativePlayer;
        await _safeSetProperty(native, 'hwdec', 'auto-safe');
        if (!mounted || seq != _openSeq) return;
        await _safeSetProperty(native, 'hr-seek', 'yes');
        await _safeSetProperty(native, 'demuxer-max-bytes', '48MiB');
        await _safeSetProperty(native, 'demuxer-max-back-bytes', '16MiB');
        await _safeSetProperty(native, 'referrer', _effectiveReferer);
        await _safeSetProperty(native, 'user-agent', BiliConstants.userAgent);
        nativeAudioConfigured =
            await _safeSetProperty(native, 'audio-files', audioUrl);
        await _applyAspectProperty(native);
        await _applyLoudnessNormProperty(native);
      }
      if (!mounted || seq != _openSeq) return;

      final shouldPlayNow = playAfterOpen && !_isRouteCovered && !_pausedByTimer;
      await _player.open(
        Media(
          vUrl,
          httpHeaders: _effectiveMediaHeaders,
          start: resumePos > Duration.zero ? resumePos : null,
        ),
        play: shouldPlayNow,
      );
      if (!mounted || seq != _openSeq || _isRouteCovered) {
        if (_isRouteCovered && playAfterOpen) {
          _wasPlayingBeforeCover = true;
        }
        try {
          await _player.pause();
        } catch (_) {}
        return;
      }

      // Fallback external audio attachment if NativePlayer property wasn't used.
      if (!nativeAudioConfigured && audioUrls.isNotEmpty) {
        await _attachExternalAudioWithFallback(seq, audioUrls);
        if (!mounted || seq != _openSeq || _isRouteCovered) {
          if (_isRouteCovered) {
            try {
              await _player.pause();
            } catch (_) {}
          }
          return;
        }
      }

      _loadedMediaKey = widget.mediaKey;
      _pendingSeekPosition = Duration.zero;

      await _player.setRate(
        widget.isLive ? 1.0 : (_fastForwardActive ? _fastForwardRate : _speed),
      );
      if (!mounted || seq != _openSeq) return;
      await _player.setVolume(_volume);
      if (!mounted || seq != _openSeq) return;
      await _player.setPlaylistMode(
        (!widget.isLive && _singleLoop)
            ? PlaylistMode.single
            : PlaylistMode.none,
      );
    } catch (e) {
      _loadedStreamKey = null;
      if (!mounted || seq != _openSeq) return;
      setState(
        () => _internalError = FormatUtils.friendlyError(e, '播放器打开流失败，请重试'),
      );
    }
  }

  Future<void> _attachExternalAudioWithFallback(
    int seq,
    List<String> audioUrls,
  ) async {
    for (int i = _audioMirrorIndex; i < audioUrls.length; i++) {
      if (!mounted || seq != _openSeq) return;
      try {
        await _player.setAudioTrack(AudioTrack.uri(audioUrls[i]));
        _audioMirrorIndex = i;
        return;
      } catch (_) {
        // Try next backup audio URL.
      }
    }
  }

  Future<void> _applyAspectProperty(NativePlayer native) async {
    final val = switch (_aspectMode) {
      _AspectMode.r16x9 => '16:9',
      _AspectMode.r4x3 => '4:3',
      _AspectMode.auto || _AspectMode.cover => '-1',
    };
    try {
      await native.setProperty('video-aspect-override', val);
    } catch (_) {}
  }

  Future<void> _applyLoudnessNormProperty(NativePlayer native) async {
    try {
      await native.setProperty(
        'af',
        AppState.instance.loudnessNorm ? 'dynaudnorm=f=150:g=15' : '',
      );
    } catch (_) {}
  }

  Future<void> _toggleLoudnessNorm(bool enabled) async {
    await AppState.instance.setLoudnessNorm(enabled);
    if (!mounted) return;
    if (_player.platform is NativePlayer) {
      await _applyLoudnessNormProperty(_player.platform as NativePlayer);
    }
    if (!mounted) return;
    _showHud(enabled ? '音量均衡已开启' : '音量均衡已关闭');
  }

  Future<void> _setAspectMode(_AspectMode mode) async {
    setState(() => _aspectMode = mode);
    if (_player.platform is NativePlayer) {
      await _applyAspectProperty(_player.platform as NativePlayer);
    }
    if (!mounted) return;
    final label = switch (mode) {
      _AspectMode.auto => '自适应',
      _AspectMode.r16x9 => '16:9',
      _AspectMode.r4x3 => '4:3',
      _AspectMode.cover => '铺满屏幕',
    };
    _showHud('画面比例：$label');
  }

  void _toggleMirror() {
    setState(() => _mirrored = !_mirrored);
    _showHud(_mirrored ? '镜像翻转已开启' : '镜像翻转已关闭');
  }

  Future<void> _toggleSingleLoop() async {
    if (widget.isLive) return;
    final next = !_singleLoop;
    if (next && _sleepTimer.atEnd) _sleepTimer.cancel();
    setState(() => _singleLoop = next);
    await _player.setPlaylistMode(
      next ? PlaylistMode.single : PlaylistMode.none,
    );
    if (!mounted) return;
    _showHud(next ? '洗脑循环已开启' : '洗脑循环已关闭');
  }

  void _toggleAlwaysOnTop() {
    final next = !_alwaysOnTop;
    try {
      final win = WindowManager.instance.getCurrent();
      if (win != null) {
        win.isAlwaysOnTop = next;
      }
      setState(() => _alwaysOnTop = next);
      _showHud(next ? '窗口置顶已开启' : '窗口置顶已关闭');
    } catch (_) {
      _showHud('当前环境不支持窗口置顶');
    }
  }

  void _toggleStatsOverlay() {
    final next = !_showStatsOverlay;
    _statsTimer?.cancel();
    setState(() => _showStatsOverlay = next);
    if (next) {
      _pollMpvStats();
      _statsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && _showStatsOverlay) {
          _pollMpvStats();
        }
      });
    }
  }

  Future<void> _pollMpvStats() async {
    if (_pollingStats) return;
    _pollingStats = true;
    try {
      if (_player.platform is NativePlayer) {
        final native = _player.platform as NativePlayer;
        String readOrFallback(String val, String fb) {
          final t = val.trim();
          return t.isEmpty || t.toLowerCase() == 'no' ? fb : t;
        }

        try {
          final results = await Future.wait([
            native.getProperty('hwdec-current').catchError((_) => ''),
            native.getProperty('estimated-vf-fps').catchError((_) => ''),
            native.getProperty('frame-drop-count').catchError((_) => ''),
            native.getProperty('avsync').catchError((_) => ''),
          ]);
          if (!mounted || !_showStatsOverlay) return;
          final fpsNum = double.tryParse(results[1].trim());
          final avNum = double.tryParse(results[3].trim());
          setState(() {
            _mpvHwdecCurrent = readOrFallback(results[0], '软解 (SW)');
            _mpvEstimatedFps = fpsNum != null && fpsNum > 0
                ? '${fpsNum.toStringAsFixed(1)} fps'
                : (widget.activeVideoFps ?? '--');
            _mpvFrameDrops =
                results[2].trim().isNotEmpty ? results[2].trim() : '0';
            _mpvAvSync = avNum != null
                ? '${(avNum * 1000).toStringAsFixed(1)} ms'
                : '--';
          });
          return;
        } catch (_) {}
      }
      if (mounted && _showStatsOverlay) {
        setState(() {});
      }
    } finally {
      _pollingStats = false;
    }
  }

  Future<void> _captureScreenshot() async {
    try {
      final bytes = await _player.screenshot(format: 'image/png');
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        _showHud('截图失败：尚未解码出画面帧');
        return;
      }
      Directory targetDir;
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        targetDir = Directory(
          '$userProfile${Platform.pathSeparator}Pictures${Platform.pathSeparator}BiliBili_Screenshots',
        );
      } else {
        final tmp = await getTemporaryDirectory();
        targetDir = Directory(
            '${tmp.path}${Platform.pathSeparator}BiliBili_Screenshots');
      }
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }
      final now = DateTime.now();
      final stamp =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
          '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
      final file =
          File('${targetDir.path}${Platform.pathSeparator}bili_$stamp.png');
      await file.writeAsBytes(bytes, flush: true);
      await Clipboard.setData(ClipboardData(text: file.path));
      if (!mounted) return;

      _screenshotToastTimer?.cancel();
      setState(() {
        _screenshotSavedPath = file.path;
        _lastScreenshotPath = file.path;
      });
      _screenshotToastTimer = Timer(const Duration(milliseconds: 4500), () {
        if (mounted) setState(() => _screenshotSavedPath = null);
      });
      _showHud('截图已保存并复制路径');
    } catch (e) {
      if (!mounted) return;
      _showHud(FormatUtils.friendlyError(e, '截图失败，请稍后重试'));
    }
  }

  Future<void> _openScreenshotFolder(String filePath) async {
    try {
      if (Platform.isWindows) {
        await Process.run('explorer.exe', ['/select,', filePath]);
      }
    } catch (_) {}
  }

  // ===========================================================================
  // SUBTITLES (PRIMARY + BILINGUAL SECONDARY + PERSISTED STYLE)
  // ===========================================================================

  void _cacheSubtitle(String url, List<SubtitleCue> cues) {
    _subtitleCache.remove(url);
    _subtitleCache[url] = cues;
    while (_subtitleCache.length > _maxSubtitleCacheEntries) {
      _subtitleCache.remove(_subtitleCache.keys.first);
    }
  }

  Future<void> _selectSubtitleTrack(
    SubtitleTrackInfo? track, {
    bool instantHud = false,
  }) async {
    final seq = ++_primarySubSeq;
    final expectedMediaKey = widget.mediaKey;

    if (track == null) {
      _secondarySubSeq++;
      setState(() {
        _activeSubtitleTrack = null;
        _secondarySubtitleTrack = null;
        _subtitleCues = const [];
        _secondarySubtitleCues = const [];
        _loadingSubtitle = false;
        _loadingSecondarySubtitle = false;
      });
      _showHud('字幕已关闭', instant: instantHud);
      return;
    }

    // If selecting the same track currently assigned as secondary, clear secondary.
    if (_secondarySubtitleTrack?.subtitleUrl == track.subtitleUrl) {
      _secondarySubSeq++;
      _secondarySubtitleTrack = null;
      _secondarySubtitleCues = const [];
      _loadingSecondarySubtitle = false;
    }

    final cached = _subtitleCache[track.subtitleUrl];
    if (cached != null) {
      setState(() {
        _activeSubtitleTrack = track;
        _subtitleCues = cached;
        _loadingSubtitle = false;
      });
      _showHud('已切换字幕：${track.lanDoc}', instant: instantHud);
      return;
    }

    setState(() {
      _activeSubtitleTrack = track;
      _loadingSubtitle = true;
    });
    final cues = await VideoApi.fetchSubtitleCues(track.subtitleUrl);
    if (!mounted ||
        seq != _primarySubSeq ||
        widget.mediaKey != expectedMediaKey) {
      return;
    }
    _cacheSubtitle(track.subtitleUrl, cues);
    setState(() {
      _subtitleCues = cues;
      _loadingSubtitle = false;
    });
    _showHud(
      cues.isEmpty ? '字幕加载为空' : '已开启字幕：${track.lanDoc}',
      instant: instantHud,
    );
  }

  Future<void> _selectSecondarySubtitleTrack(SubtitleTrackInfo? track) async {
    final seq = ++_secondarySubSeq;
    final expectedMediaKey = widget.mediaKey;

    if (track == null) {
      setState(() {
        _secondarySubtitleTrack = null;
        _secondarySubtitleCues = const [];
        _loadingSecondarySubtitle = false;
      });
      _showHud('已关闭双语副字幕');
      return;
    }

    final cached = _subtitleCache[track.subtitleUrl];
    if (cached != null) {
      setState(() {
        _secondarySubtitleTrack = track;
        _secondarySubtitleCues = cached;
        _loadingSecondarySubtitle = false;
      });
      _showHud('已开启双语字幕：${track.lanDoc}');
      return;
    }

    setState(() {
      _secondarySubtitleTrack = track;
      _loadingSecondarySubtitle = true;
    });
    final cues = await VideoApi.fetchSubtitleCues(track.subtitleUrl);
    if (!mounted ||
        seq != _secondarySubSeq ||
        widget.mediaKey != expectedMediaKey) {
      return;
    }
    _cacheSubtitle(track.subtitleUrl, cues);
    setState(() {
      _secondarySubtitleCues = cues;
      _loadingSecondarySubtitle = false;
    });
    _showHud(cues.isEmpty ? '副字幕加载为空' : '已开启双语字幕：${track.lanDoc}');
  }

  void _toggleSubtitleShortcut() {
    if (widget.subtitleTracks.isEmpty) {
      _showHud('当前视频无官方字幕', instant: true);
      return;
    }
    if (_activeSubtitleTrack != null) {
      _selectSubtitleTrack(null, instantHud: true);
    } else {
      _selectSubtitleTrack(widget.subtitleTracks.first, instantHud: true);
    }
  }

  String _findCueText(List<SubtitleCue> cues, double sec) {
    if (cues.isEmpty) return '';
    int lo = 0;
    int hi = cues.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final cue = cues[mid];
      if (sec < cue.fromSec) {
        hi = mid - 1;
      } else if (sec > cue.toSec) {
        lo = mid + 1;
      } else {
        return cue.content;
      }
    }
    return '';
  }

  VideoChapterPoint? _findActiveChapter(int sec) {
    for (final ch in widget.chapters) {
      if (sec >= ch.fromSec && (ch.toSec <= 0 || sec < ch.toSec)) {
        return ch;
      }
    }
    return null;
  }

  // ===========================================================================
  // PLAYBACK CONTROLS, RIPPLE & SHORTCUTS
  // ===========================================================================

  void _startHoldFastForward(double targetRate) {
    if (widget.isLive || _fastForwardActive) return;
    _pausedByTimer = false;
    if (!_playing.value) _player.play();
    setState(() {
      _fastForwardActive = true;
      _fastForwardRate = targetRate;
    });
    _player.setRate(targetRate);
  }

  void _endHoldFastForward() {
    if (!_fastForwardActive) return;
    setState(() => _fastForwardActive = false);
    _player.setRate(widget.isLive ? 1.0 : _speed);
  }

  void _syncControlsAnim(bool visible) {
    if (!mounted) return;
    final reduce = BiliMotion.reduceMotion(context);
    if (visible) {
      if (reduce) {
        _controlsAnimCtrl.value = 1.0;
      } else {
        _controlsAnimCtrl.forward();
      }
    } else {
      if (reduce) {
        _controlsAnimCtrl.value = 0.0;
      } else {
        _controlsAnimCtrl.reverse();
      }
    }
  }

  void _setControlsVisible(bool visible) {
    if (_showControls == visible) return;
    setState(() => _showControls = visible);
    _syncControlsAnim(visible);
  }

  void _showHud(String msg, {bool instant = false}) {
    if (!mounted) return;
    _hudTimer?.cancel();
    final reduce = BiliMotion.reduceMotion(context);
    setState(() {
      _hudMessage = msg;
      _lastHudMessage = msg;
      _hudInstantEnter = instant;
    });
    if (instant || reduce) {
      _hudCtrl.value = 1.0;
    } else {
      _hudCtrl.forward();
    }
    _hudTimer = Timer(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      setState(() {
        _hudMessage = null;
        _hudInstantEnter = false;
      });
      if (BiliMotion.reduceMotion(context)) {
        _hudCtrl.value = 0.0;
      } else {
        _hudCtrl.reverse();
      }
    });
  }

  void _scheduleHideControls() {
    // A high-polling mouse can send hundreds of events per second. Keep one
    // pending deadline and only reschedule when it actually expires.
    _controlsIdle
      ..reset()
      ..start();
    _hideControlsTimer ??= Timer(const Duration(seconds: 3), _checkControlsIdle);
  }

  void _checkControlsIdle() {
    _hideControlsTimer = null;
    if (!mounted) return;
    final remaining = const Duration(seconds: 3) - _controlsIdle.elapsed;
    if (remaining > Duration.zero) {
      _hideControlsTimer = Timer(remaining, _checkControlsIdle);
      return;
    }
    _controlsIdle.stop();
    if (_playing.value && !_hasPinnedControls) _setControlsVisible(false);
  }

  void _revealControls() {
    _setControlsVisible(true);
    _scheduleHideControls();
  }

  void _togglePopover(_PlayerPopover target) {
    _danmakuOverlayKey.currentState?.dismissInspection();
    setState(() {
      _activePopover = _activePopover == target ? _PlayerPopover.none : target;
      _showControls = true;
      if (_activePopover != _PlayerPopover.none) {
        _volumeHovering = false;
      }
    });
    _syncControlsAnim(true);
    _scheduleHideControls();
  }

  void _onVolumeHoverEnter() {
    _volumeCloseTimer?.cancel();
    if (!_volumeHovering) {
      setState(() {
        _volumeHovering = true;
        _showControls = true;
      });
      _syncControlsAnim(true);
    }
  }

  void _onVolumeHoverExit() {
    _volumeCloseTimer?.cancel();
    _volumeCloseTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted && _volumeHovering) {
        setState(() => _volumeHovering = false);
        _scheduleHideControls();
      }
    });
  }

  void _triggerPlayPauseRipple(bool willBePlaying) {
    _rippleShowsPlay = willBePlaying;
    if (!BiliMotion.reduceMotion(context)) {
      _rippleCtrl.forward(from: 0.0);
    }
  }

  void _togglePlayPause({bool showHudText = false, bool triggerRipple = true}) {
    _pausedByTimer = false;
    if (_showPostRoll) {
      _replayCurrentVideo();
      return;
    }
    final willPlay = !_playing.value;
    _player.playOrPause();
    if (triggerRipple) {
      _triggerPlayPauseRipple(willPlay);
    }
    if (showHudText) {
      _showHud(willPlay ? '继续播放' : '已暂停');
    }
    _revealControls();
  }

  void _handleCanvasTapUp(TapUpDetails details) {
    _focusNode.requestFocus();
    if (_showPostRoll) return;

    // 1. If a popover is open, dismiss it cleanly first.
    if (_activePopover != _PlayerPopover.none) {
      setState(() => _activePopover = _PlayerPopover.none);
      _lastCanvasTapAt = null;
      _toggledPlayOnLastTap = false;
      return;
    }

    // 2. Interactive Danmaku hit-test: clicking a danmaku freezes it & opens its pill!
    if (_danmakuAvailable &&
        (_danmakuOverlayKey.currentState
                ?.handleCanvasTap(details.localPosition) ??
            false)) {
      _lastCanvasTapAt = null;
      _toggledPlayOnLastTap = false;
      return;
    }

    // 3. Zero-lag single-click Play/Pause with crisp 210ms double-click Fullscreen rollback.
    final now = DateTime.now();
    final pos = details.localPosition;
    final isDoubleClick = _lastCanvasTapAt != null &&
        _lastCanvasTapPos != null &&
        now.difference(_lastCanvasTapAt!).inMilliseconds <= 210 &&
        (pos - _lastCanvasTapPos!).distance <= 24.0;

    if (isDoubleClick) {
      _lastCanvasTapAt = null;
      _lastCanvasTapPos = null;
      if (_toggledPlayOnLastTap) {
        _toggledPlayOnLastTap = false;
        _rippleCtrl.reset();
        _player.playOrPause();
      }
      _toggleFullscreen();
      return;
    }

    _lastCanvasTapAt = now;
    _lastCanvasTapPos = pos;
    _toggledPlayOnLastTap = true;
    _togglePlayPause(showHudText: false, triggerRipple: true);
  }

  void _seekRelative(int seconds, {bool fromKeyboard = false}) {
    if (widget.isLive) return;
    _dismissPostRoll();
    _danmakuOverlayKey.currentState?.dismissInspection();
    final target = _position.value + Duration(seconds: seconds);
    final maxDur = _duration.value;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (maxDur > Duration.zero && target > maxDur ? maxDur : target);
    _player.seek(clamped);
    _showHud(
      '${seconds > 0 ? '+' : ''}${seconds}s (${FormatUtils.formatDurationObj(clamped)})',
      instant: fromKeyboard,
    );
    _revealControls();
  }

  void _seekToPercent(int digit, {bool fromKeyboard = false}) {
    if (widget.isLive || _duration.value <= Duration.zero) return;
    _dismissPostRoll();
    _danmakuOverlayKey.currentState?.dismissInspection();
    final pct = digit * 10;
    final targetMs = (_duration.value.inMilliseconds * (pct / 100.0)).round();
    final target = Duration(milliseconds: targetMs);
    _player.seek(target);
    _showHud(
      '跳转至 $pct% (${FormatUtils.formatDurationObj(target)})',
      instant: fromKeyboard,
    );
    _revealControls();
  }

  Future<void> _frameStep(int direction, {bool fromKeyboard = false}) async {
    if (widget.isLive) return;
    _dismissPostRoll();
    if (_playing.value) await _player.pause();
    if (!mounted) return;
    if (_player.platform is NativePlayer) {
      try {
        final native = _player.platform as NativePlayer;
        await native
            .command([direction > 0 ? 'frame-step' : 'frame-back-step']);
        if (!mounted) return;
        _showHud(direction > 0 ? '下一帧 →' : '← 上一帧', instant: fromKeyboard);
        return;
      } catch (_) {}
    }
    final delta = Duration(milliseconds: direction > 0 ? 40 : -40);
    final target = _position.value + delta;
    final clamped = target < Duration.zero ? Duration.zero : target;
    await _player.seek(clamped);
    if (!mounted) return;
    _showHud(direction > 0 ? '下一帧 →' : '← 上一帧', instant: fromKeyboard);
  }

  void _setVolume(
    double value, {
    bool showHud = true,
    bool instantHud = false,
  }) {
    final next = value.clamp(0.0, 100.0);
    setState(() {
      _volume = next;
      if (next > 0) _lastNonZeroVolume = next;
    });
    _player.setVolume(next);
    AppState.instance.setPlayerVolume(next);
    if (showHud) {
      _showHud(
        next == 0 ? '已静音' : '音量 ${next.round()}%',
        instant: instantHud,
      );
    }
  }

  void _adjustVolume(double delta, {bool fromKeyboard = false}) {
    _setVolume(_volume + delta, instantHud: fromKeyboard);
  }

  void _toggleMute({bool fromKeyboard = false}) {
    if (_volume > 0) {
      _lastNonZeroVolume = _volume;
      _setVolume(0, instantHud: fromKeyboard);
    } else {
      _setVolume(
        _lastNonZeroVolume > 0 ? _lastNonZeroVolume : 80,
        instantHud: fromKeyboard,
      );
    }
  }

  void _setSpeed(double rate) {
    if (widget.isLive) return;
    setState(() => _speed = rate);
    _player.setRate(rate);
    AppState.instance.setPlayerSpeed(rate);
    _showHud('倍速 ${rate}x');
  }

  void _toggleFullscreen() {
    final next = !widget.isFullscreen;
    _enteredOsFullscreen = next;
    try {
      final win = WindowManager.instance.getCurrent();
      if (win != null) {
        win.isFullScreen = next;
      }
    } catch (_) {}
    widget.onToggleFullscreen?.call(next);
  }

  void _toggleWebFullscreen() {
    if (widget.isFullscreen) {
      _toggleFullscreen();
    }
    widget.onToggleWebFullscreen?.call(!widget.isWebFullscreen);
  }

  void _toggleWidescreen() {
    if (widget.isFullscreen) {
      _toggleFullscreen();
    }
    if (widget.isWebFullscreen) {
      widget.onToggleWebFullscreen?.call(false);
    }
    widget.onToggleWidescreen?.call(!widget.isWidescreen);
  }

  void _notifyDanmakuSendStyleChanged() {
    widget.onDanmakuSendStyleChanged?.call(
      _dmSendColor,
      _dmSendMode,
      _dmSendFontSize,
    );
  }

  Future<void> _submitEmbeddedDanmaku() async {
    if (!_canSendDanmaku || _sendingDanmaku) return;
    final text = _danmakuInput.text.trim();
    if (text.isEmpty) return;
    final mediaKey = widget.mediaKey;
    setState(() => _sendingDanmaku = true);
    try {
      if (widget.onSendDanmakuEx != null) {
        await widget.onSendDanmakuEx!(
          text,
          _dmSendColor,
          _dmSendMode,
          _dmSendFontSize,
        );
      } else if (widget.onSendDanmaku != null) {
        await widget.onSendDanmaku!(text, _dmSendColor, _dmSendMode);
      }
      if (!mounted || mediaKey != widget.mediaKey) return;
      if (_danmakuInput.text.trim() == text) {
        _danmakuInput.clear();
        _danmakuInputFocusNode.unfocus();
        _focusNode.requestFocus();
      }
      _showHud('弹幕发送成功');
    } catch (e) {
      if (!mounted || mediaKey != widget.mediaKey) return;
      _showHud(FormatUtils.friendlyError(e, '弹幕发送失败'));
    } finally {
      if (mounted) {
        setState(() => _sendingDanmaku = false);
      }
    }
  }

  void _copyAirborneTimestampLink() {
    final base = widget.shareUrl;
    if (base == null || base.isEmpty) return;
    final url = VideoCue.atTime(base, _position.value);
    Clipboard.setData(ClipboardData(text: url));
    _showHud('已复制空降坐标 (${FormatUtils.formatDurationObj(_position.value)})');
  }

  void _showShortcutsDialog() {
    const shortcuts = <(String, String)>[
      ('Space', '播放 / 暂停'),
      ('← / →', '快退 5 秒 / 快进 5 秒（长按 → 2x 倍速）'),
      ('↑ / ↓', '音量 +5% / -5%'),
      ('0 ~ 9', '跳转至视频 0% ~ 90% 进度'),
      ('F', '进入 / 退出系统全屏'),
      ('W', '进入 / 退出网页全屏'),
      ('T', '切换宽屏模式'),
      ('M', '静音 / 取消静音'),
      ('D', '开启 / 关闭弹幕'),
      ('C', '开启 / 关闭官方字幕'),
      ('Q (长按)', '一键三连（点赞 + 投币 + 收藏）'),
      ('[ / ]', '上一集 / 下一集'),
      (', / .', '逐帧后退 / 逐帧前进'),
      ('S', '截取当前视频画面 (PNG)'),
      ('?', '打开本快捷键说明'),
      ('Esc', '关闭弹窗 / 退出全屏'),
    ];

    showBiliDialog<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460, maxHeight: 540),
            child: Material(
              color: isDark ? const Color(0xFF1F2126) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '播放器快捷键说明',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: '关闭',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: _ShortcutsListView(shortcuts: shortcuts),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showContextMenu(Offset globalPos) async {
    final playing = _playing.value;
    final hasShare = widget.shareUrl != null && widget.shareUrl!.isNotEmpty;
    final selected = await showBiliOriginMenu<String>(
      context: context,
      anchor: globalPos,
      minWidth: 184,
      maxWidth: 244,
      maxHeight: 420,
      items: [
        BiliOriginMenuItem(
          value: 'play',
          icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
          label: playing ? '暂停播放 (Space)' : '继续播放 (Space)',
        ),
        if (_lastPlayerWidth >= 460 && !widget.isPipMode)
          BiliOriginMenuItem(
            value: 'sleep',
            icon: Icons.bedtime_outlined,
            label: _sleepTimer.active ? '调整定时暂停' : '定时暂停',
            selected: _sleepTimer.active,
          ),
        BiliOriginMenuItem(
          value: 'mirror',
          icon: Icons.flip_rounded,
          label: _mirrored ? '关闭镜像翻转' : '开启镜像翻转',
          selected: _mirrored,
          dividerBefore: true,
        ),
        if (!widget.isLive)
          BiliOriginMenuItem(
            value: 'loop',
            icon: Icons.repeat_one_rounded,
            label: _singleLoop ? '关闭洗脑循环' : '开启洗脑循环',
            selected: _singleLoop,
          ),
        if (widget.onToggleLightsOff != null)
          BiliOriginMenuItem(
            value: 'lights',
            icon: widget.lightsOff
                ? Icons.light_mode_rounded
                : Icons.dark_mode_rounded,
            label: widget.lightsOff ? '开灯模式' : '关灯模式',
            selected: widget.lightsOff,
          ),
        const BiliOriginMenuItem(
          value: 'screenshot',
          icon: Icons.camera_alt_outlined,
          label: '截取当前画面 (S)',
          dividerBefore: true,
        ),
        BiliOriginMenuItem(
          value: 'ontop',
          icon: Icons.push_pin_outlined,
          label: _alwaysOnTop ? '取消窗口置顶' : '窗口置顶小窗',
          selected: _alwaysOnTop,
        ),
        BiliOriginMenuItem(
          value: 'stats',
          icon: Icons.analytics_outlined,
          label: _showStatsOverlay ? '关闭视频统计信息' : '视频统计信息',
          selected: _showStatsOverlay,
        ),
        if (hasShare && !widget.isLive)
          const BiliOriginMenuItem(
            value: 'copy_position',
            icon: Icons.content_copy_rounded,
            label: '复制当前时间点',
            dividerBefore: true,
          ),
        if (hasShare && !widget.isLive)
          const BiliOriginMenuItem(
            value: 'copy_t',
            icon: Icons.schedule_rounded,
            label: '复制空降链接',
          ),
        if (hasShare)
          BiliOriginMenuItem(
            value: 'copy',
            icon: Icons.link_rounded,
            label: '复制视频链接',
            dividerBefore: widget.isLive,
          ),
        const BiliOriginMenuItem(
          value: 'shortcuts',
          icon: Icons.keyboard_rounded,
          label: '快捷键说明 (?)',
          dividerBefore: true,
        ),
      ],
    );

    if (!mounted || selected == null) return;
    switch (selected) {
      case 'play':
        _togglePlayPause(showHudText: true);
        break;
      case 'sleep':
        _activePopover = _PlayerPopover.none;
        _togglePopover(_PlayerPopover.settings);
        break;
      case 'mirror':
        _toggleMirror();
        break;
      case 'loop':
        _toggleSingleLoop();
        break;
      case 'lights':
        widget.onToggleLightsOff?.call();
        break;
      case 'screenshot':
        _captureScreenshot();
        break;
      case 'ontop':
        _toggleAlwaysOnTop();
        break;
      case 'stats':
        _toggleStatsOverlay();
        break;
      case 'copy_position':
        final stamp = FormatUtils.formatDurationObj(_position.value);
        await Clipboard.setData(ClipboardData(text: stamp));
        if (mounted) _showHud('已复制当前时间点 $stamp');
        break;
      case 'copy_t':
        _copyAirborneTimestampLink();
        break;
      case 'copy':
        Clipboard.setData(ClipboardData(text: widget.shareUrl!));
        _showHud('已复制视频链接');
        break;
      case 'shortcuts':
        _showShortcutsDialog();
        break;
    }
  }

  bool _isTextInputFocused() {
    if (_blockKeywordFocusNode.hasFocus || _danmakuInputFocusNode.hasFocus) {
      return true;
    }
    final primaryCtx = FocusManager.instance.primaryFocus?.context;
    if (primaryCtx == null) return false;
    if (primaryCtx.widget is EditableText) return true;
    return primaryCtx.findAncestorStateOfType<EditableTextState>() != null;
  }

  int? _digitFromKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
      return 0;
    }
    if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) {
      return 1;
    }
    if (key == LogicalKeyboardKey.digit2 || key == LogicalKeyboardKey.numpad2) {
      return 2;
    }
    if (key == LogicalKeyboardKey.digit3 || key == LogicalKeyboardKey.numpad3) {
      return 3;
    }
    if (key == LogicalKeyboardKey.digit4 || key == LogicalKeyboardKey.numpad4) {
      return 4;
    }
    if (key == LogicalKeyboardKey.digit5 || key == LogicalKeyboardKey.numpad5) {
      return 5;
    }
    if (key == LogicalKeyboardKey.digit6 || key == LogicalKeyboardKey.numpad6) {
      return 6;
    }
    if (key == LogicalKeyboardKey.digit7 || key == LogicalKeyboardKey.numpad7) {
      return 7;
    }
    if (key == LogicalKeyboardKey.digit8 || key == LogicalKeyboardKey.numpad8) {
      return 8;
    }
    if (key == LogicalKeyboardKey.digit9 || key == LogicalKeyboardKey.numpad9) {
      return 9;
    }
    return null;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;

    // 1. Strictly guard against active text inputs so typing/arrows/space never hijack inputs.
    if (_isTextInputFocused()) {
      if (event is KeyDownEvent && key == LogicalKeyboardKey.escape) {
        FocusManager.instance.primaryFocus?.unfocus();
        _focusNode.requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // 2. Ignore Ctrl/Alt/Meta combos so Copy/Paste/SelectAll/OS shortcuts are never hijacked.
    final hw = HardwareKeyboard.instance;
    if (hw.isControlPressed || hw.isAltPressed || hw.isMetaPressed) {
      return KeyEventResult.ignored;
    }

    // 3. `Q` Hold for Bilibili One-Click Triple (一键三连).
    if (key == LogicalKeyboardKey.keyQ) {
      if (widget.onTripleShortcutStart == null &&
          widget.onTripleShortcutEnd == null) {
        return KeyEventResult.ignored;
      }
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      if (event is KeyDownEvent) {
        widget.onTripleShortcutStart?.call();
        return KeyEventResult.handled;
      }
      if (event is KeyUpEvent) {
        widget.onTripleShortcutEnd?.call();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // 4. Right Arrow tap (+5s) vs hold (2.0x fast-forward; 3.0x if already >=2x).
    if (key == LogicalKeyboardKey.arrowRight) {
      if (event is KeyDownEvent) {
        _rightArrowDownAt = DateTime.now();
        return KeyEventResult.handled;
      }
      if (event is KeyRepeatEvent) {
        final downAt = _rightArrowDownAt;
        if (!widget.isLive &&
            downAt != null &&
            DateTime.now().difference(downAt).inMilliseconds >= 240) {
          _startHoldFastForward(_speed >= 2.0 ? 3.0 : 2.0);
        }
        return KeyEventResult.handled;
      }
      if (event is KeyUpEvent) {
        if (_fastForwardActive) {
          _endHoldFastForward();
        } else if (_rightArrowDownAt != null) {
          _seekRelative(5, fromKeyboard: true);
        }
        _rightArrowDownAt = null;
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.space) {
      final primary = FocusManager.instance.primaryFocus;
      if (primary != null && primary != _focusNode && primary.context != null) {
        return KeyEventResult.ignored;
      }
      if (event is KeyDownEvent) {
        _togglePlayPause(showHudText: false, triggerRipple: false);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _seekRelative(-5, fromKeyboard: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _adjustVolume(5, fromKeyboard: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _adjustVolume(-5, fromKeyboard: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF && event is KeyDownEvent) {
      _toggleFullscreen();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyW &&
        event is KeyDownEvent &&
        widget.onToggleWebFullscreen != null) {
      _toggleWebFullscreen();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyT &&
        event is KeyDownEvent &&
        widget.onToggleWidescreen != null) {
      _toggleWidescreen();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && event is KeyDownEvent) {
      if (_activePopover != _PlayerPopover.none) {
        setState(() => _activePopover = _PlayerPopover.none);
        return KeyEventResult.handled;
      }
      if (widget.isFullscreen) {
        _toggleFullscreen();
        return KeyEventResult.handled;
      }
      if (widget.isWebFullscreen) {
        widget.onToggleWebFullscreen?.call(false);
        return KeyEventResult.handled;
      }
      if (widget.isWidescreen) {
        widget.onToggleWidescreen?.call(false);
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.keyM && event is KeyDownEvent) {
      _toggleMute(fromKeyboard: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyD &&
        event is KeyDownEvent &&
        _danmakuAvailable) {
      final cur = AppState.instance.danmakuSettings;
      AppState.instance
          .updateDanmakuSettings(cur.copyWith(enabled: !cur.enabled));
      _showHud(cur.enabled ? '弹幕已关闭' : '弹幕已开启', instant: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyC &&
        event is KeyDownEvent &&
        !widget.isLive) {
      _toggleSubtitleShortcut();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyS && event is KeyDownEvent) {
      _captureScreenshot();
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.question ||
            (key == LogicalKeyboardKey.slash && hw.isShiftPressed))) {
      _showShortcutsDialog();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.comma && event is KeyDownEvent) {
      _frameStep(-1, fromKeyboard: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.period && event is KeyDownEvent) {
      _frameStep(1, fromKeyboard: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.bracketLeft &&
        event is KeyDownEvent &&
        widget.hasPrevEpisode) {
      widget.onPrevEpisode?.call();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.bracketRight &&
        event is KeyDownEvent &&
        widget.hasNextEpisode) {
      widget.onNextEpisode?.call();
      return KeyEventResult.handled;
    }
    // 0-9 number keys jump to 0%-90%
    if (event is KeyDownEvent && !widget.isLive) {
      final digit = _digitFromKey(key);
      if (digit != null) {
        _seekToPercent(digit, fromKeyboard: true);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  // ===========================================================================
  // ANCHORED POPOVER POSITIONING (TRIGGER-ALIGNED & CLAMPED TO PLAYER BOUNDS)
  // ===========================================================================

  ({double left, double safeW, Alignment origin}) _resolvePopoverAnchor({
    required _PlayerPopover popover,
    required GlobalKey triggerKey,
    required double popoverWidth,
    required double playerWidth,
  }) {
    final safeW = math.min(popoverWidth, math.max(120.0, playerWidth - 24.0));
    final maxLeft = math.max(12.0, playerWidth - safeW - 12.0);
    // Only an open popover needs a global transformation. While closing,
    // keep its last origin, even if a responsive control just disappeared.
    final active = _activePopover == popover;
    final stackBox = active
        ? _playerStackKey.currentContext?.findRenderObject() as RenderBox?
        : null;
    final btnBox = active
        ? triggerKey.currentContext?.findRenderObject() as RenderBox?
        : null;

    if (stackBox != null &&
        btnBox != null &&
        stackBox.attached &&
        stackBox.hasSize &&
        btnBox.hasSize &&
        btnBox.attached) {
      final btnCenter = btnBox.localToGlobal(
        Offset(btnBox.size.width / 2.0, 0),
        ancestor: stackBox,
      );
      final left = (btnCenter.dx - safeW / 2.0).clamp(12.0, maxLeft);
      final relX =
          (((btnCenter.dx - left) / safeW) * 2.0 - 1.0).clamp(-0.88, 0.88);
      final res = (left: left, origin: Alignment(relX, 1.0));
      _cachedPopoverAnchors[popover] = res;
      return (left: left, safeW: safeW, origin: res.origin);
    }

    final cached = _cachedPopoverAnchors[popover];
    if (cached != null) {
      return (
        left: cached.left.clamp(12.0, maxLeft),
        safeW: safeW,
        origin: cached.origin,
      );
    }
    return (left: maxLeft, safeW: safeW, origin: Alignment.bottomRight);
  }

  Widget _buildAnchoredPopover({
    required _PlayerPopover popover,
    required GlobalKey triggerKey,
    required double popoverWidth,
    required double playerWidth,
    required Widget Function(BuildContext context, double safeWidth) builder,
  }) {
    final anchor = _resolvePopoverAnchor(
      popover: popover,
      triggerKey: triggerKey,
      popoverWidth: popoverWidth,
      playerWidth: playerWidth,
    );
    return Positioned(
      left: anchor.left,
      bottom: widget.isLive ? 56.0 : 86.0,
      child: BiliOriginPopover(
        visible: _activePopover == popover,
        origin: anchor.origin,
        builder: (ctx) => builder(ctx, anchor.safeW),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final effectiveError = widget.streamError ?? _internalError;
    final hasActiveSubs =
        _activeSubtitleTrack != null && _subtitleCues.isNotEmpty;
    final accentColor = Theme.of(context).colorScheme.primary;
    final reduce = BiliMotion.reduceMotion(context);

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onFocusChange: (hasFocus) {
        if (!hasFocus) {
          _rightArrowDownAt = null;
          if (_fastForwardActive) {
            _endHoldFastForward();
          }
          widget.onTripleShortcutEnd?.call();
        }
      },
      onKeyEvent: _handleKeyEvent,
      child: Listener(
        onPointerSignal: (sig) {
          if (sig is PointerScrollEvent &&
              (widget.isFullscreen || widget.isWebFullscreen) &&
              _activePopover == _PlayerPopover.none &&
              !_volumeHovering) {
            if (sig.scrollDelta.dy < 0) {
              _adjustVolume(5);
            } else if (sig.scrollDelta.dy > 0) {
              _adjustVolume(-5);
            }
          }
        },
        child: ValueListenableBuilder<bool>(
          valueListenable: _playing,
          builder: (context, playing, child) {
            final hideCursor = !_showControls && playing && !_hasPinnedControls;
            return MouseRegion(
              cursor: hideCursor
                  ? SystemMouseCursors.none
                  : SystemMouseCursors.basic,
              onHover: (e) {
                final dmState = _danmakuOverlayKey.currentState;
                final wasControlsShown = _showControls;
                _revealControls();
                if (_danmakuAvailable &&
                    !_showPostRoll &&
                    _activePopover == _PlayerPopover.none &&
                    !_volumeHovering &&
                    !_scrubbing &&
                    dmState != null) {
                  final inMini = _lastPlayerWidth < 460 || widget.isPipMode;
                  final overControlChrome = wasControlsShown &&
                      ((!inMini && e.localPosition.dy <= 52) ||
                          e.localPosition.dy >=
                              _lastPlayerHeight - (inMini ? 56 : 76));
                  if (dmState.isInspecting || !overControlChrome) {
                    dmState.handlePointerHover(e.localPosition);
                  }
                }
              },
              onExit: (_) {
                _danmakuOverlayKey.currentState?.handlePointerExit();
                if (playing && !_hasPinnedControls) {
                  _setControlsVisible(false);
                }
              },
              child: child!,
            );
          },
          child: Container(
            color: Colors.black,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final playerWidth =
                    constraints.maxWidth > 0 ? constraints.maxWidth : 800.0;
                final playerHeight =
                    constraints.maxHeight > 0 ? constraints.maxHeight : 450.0;
                _lastPlayerWidth = playerWidth;
                _lastPlayerHeight = playerHeight;
                final isMiniPlayer = playerWidth < 460 || widget.isPipMode;
                final popoverMaxHeight = math.min(
                  420.0,
                  math.max(110.0, playerHeight - 92.0),
                );
                final progressPaintingEnabled = _showControls ||
                    _activePopover != _PlayerPopover.none ||
                    !_controlsAnimCtrl.isDismissed;
                final showResumeToast = !widget.isLive &&
                    !isMiniPlayer &&
                    widget.resumeTimeMs > 5000 &&
                    !_resumeDismissed &&
                    !_showPostRoll;

                return Stack(
                  key: _playerStackKey,
                  fit: StackFit.expand,
                  children: [
                    // 1. Native libmpv Video Surface
                    Transform.flip(
                      flipX: _mirrored,
                      child: Video(
                        controller: _videoController,
                        controls: NoVideoControls,
                        fit: _aspectMode == _AspectMode.cover
                            ? BoxFit.cover
                            : BoxFit.contain,
                        fill: Colors.black,
                      ),
                    ),

                    // 2. Zero-Lag Click / Double-Click / Hold-2x / Right-Click Surface
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTapUp: _handleCanvasTapUp,
                        onLongPressStart: (_) {
                          _focusNode.requestFocus();
                          _startHoldFastForward(_speed >= 2.0 ? 3.0 : 2.0);
                        },
                        onLongPressEnd: (_) => _endHoldFastForward(),
                        onLongPressCancel: _endHoldFastForward,
                        onSecondaryTapDown: (details) {
                          _focusNode.requestFocus();
                          _showContextMenu(details.globalPosition);
                        },
                      ),
                    ),

                    // 3. 60fps Interactive Danmaku Layer (VOD + Live Canvas Danmaku)
                    // CustomPaint ignores pointer so video canvas gestures work seamlessly;
                    // ONLY the floating inspection pill above a hovered/clicked danmaku catches clicks.
                    if (_danmakuAvailable)
                      ValueListenableBuilder<DanmakuSettings>(
                        valueListenable: AppState.instance.danmakuNotifier,
                        builder: (context, dmSettings, _) {
                          return DanmakuOverlay(
                            key: _danmakuOverlayKey,
                            mediaKey: widget.mediaKey,
                            danmakus: widget.danmakus,
                            positionNotifier: _position,
                            playingNotifier: _playing,
                            settings: dmSettings,
                            controller: widget.danmakuController,
                            hasActiveSubtitles: hasActiveSubs,
                            playbackSpeed:
                                _fastForwardActive ? _fastForwardRate : _speed,
                            isLive: widget.isLive,
                            interactive: !_showPostRoll && !isMiniPlayer,
                            onLikeDanmaku: widget.onLikeDanmaku,
                            likedDanmakuIds: widget.likedDanmakuIds,
                            onBlockSender: widget.onBlockDanmakuSender,
                          );
                        },
                      ),

                    // 4. Official CC / AI & Bilingual Subtitle Overlay (GPU-composited lift)
                    if (!widget.isLive && hasActiveSubs)
                      Positioned(
                        left: isMiniPlayer ? 12 : 36,
                        right: isMiniPlayer ? 12 : 36,
                        bottom: isMiniPlayer ? 12 : _subBottomMargin,
                        child: IgnorePointer(
                          child: AnimatedBuilder(
                            animation: _controlsCurve,
                            builder: (context, child) {
                              final baseBottom =
                                  isMiniPlayer ? 12.0 : _subBottomMargin;
                              final targetClearance =
                                  isMiniPlayer ? 56.0 : 86.0;
                              final maxLift =
                                  math.max(0.0, targetClearance - baseBottom);
                              return Transform.translate(
                                offset:
                                    Offset(0, -maxLift * _controlsCurve.value),
                                child: child,
                              );
                            },
                            child: ValueListenableBuilder<Duration>(
                              valueListenable: _position,
                              builder: (context, pos, _) {
                                final sec = pos.inMilliseconds / 1000.0;
                                final primaryText =
                                    _findCueText(_subtitleCues, sec);
                                final secondaryText =
                                    _secondarySubtitleCues.isNotEmpty
                                        ? _findCueText(
                                            _secondarySubtitleCues,
                                            sec,
                                          )
                                        : '';
                                if (primaryText.isEmpty &&
                                    secondaryText.isEmpty) {
                                  return const SizedBox.shrink();
                                }
                                final effectiveFont = isMiniPlayer
                                    ? (_subFontSize * 0.72).clamp(11.0, 14.0)
                                    : _subFontSize;
                                return Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: _subBgOpacity,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (primaryText.isNotEmpty)
                                          Text(
                                            primaryText,
                                            textAlign: TextAlign.center,
                                            style: BiliTheme.textStyle(
                                              color: Colors.white,
                                              fontSize: effectiveFont,
                                              height: 1.35,
                                              fontWeight: FontWeight.w500,
                                              shadows: const [
                                                Shadow(
                                                  color: Colors.black,
                                                  blurRadius: 4,
                                                  offset: Offset(0, 1),
                                                ),
                                              ],
                                            ),
                                          ),
                                        if (secondaryText.isNotEmpty) ...[
                                          if (primaryText.isNotEmpty)
                                            const SizedBox(height: 2),
                                          Text(
                                            secondaryText,
                                            textAlign: TextAlign.center,
                                            style: BiliTheme.textStyle(
                                              color: const Color(0xFFE4E7ED),
                                              fontSize: (effectiveFont * 0.85)
                                                  .clamp(11.0, 24.0),
                                              height: 1.3,
                                              fontWeight: FontWeight.w400,
                                              shadows: const [
                                                Shadow(
                                                  color: Colors.black,
                                                  blurRadius: 4,
                                                  offset: Offset(0, 1),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),

                    // 5. Iconic Official Bilibili Paused Small-TV Watermark (synced GPU lift)
                    ValueListenableBuilder<bool>(
                      valueListenable: _playing,
                      builder: (context, playing, _) {
                        return ValueListenableBuilder<bool>(
                          valueListenable: _showBufferingIndicator,
                          builder: (context, showBuf, _) {
                            final visible = !playing &&
                                !showBuf &&
                                !widget.loadingStream &&
                                effectiveError == null &&
                                !_showPostRoll &&
                                widget.videoUrl != null &&
                                widget.videoUrl!.isNotEmpty;
                            final baseBottom = isMiniPlayer ? 14.0 : 26.0;
                            final liftDistance = isMiniPlayer ? 42.0 : 60.0;
                            return Positioned(
                              right: isMiniPlayer ? 12 : 22,
                              bottom: baseBottom,
                              child: AnimatedBuilder(
                                animation: _controlsCurve,
                                builder: (context, child) {
                                  return Transform.translate(
                                    offset: Offset(
                                      0,
                                      -liftDistance * _controlsCurve.value,
                                    ),
                                    child: child,
                                  );
                                },
                                child: BiliOriginPopover(
                                  visible: visible,
                                  origin: Alignment.bottomRight,
                                  builder: (_) => BiliPausedTvWatermark(
                                    size: isMiniPlayer ? 36 : 54,
                                    onTap: () => _togglePlayPause(
                                      showHudText: false,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),

                    // 6. Center Translucent Play/Pause Circular Ripple (62px, 0.86->1.18, 260ms)
                    IgnorePointer(
                      child: Center(
                        child: RepaintBoundary(
                          child: AnimatedBuilder(
                            animation: _rippleCtrl,
                            builder: (context, _) {
                              if (!_rippleCtrl.isAnimating || reduce) {
                                return const SizedBox.shrink();
                              }
                              final t = BiliMotion.easeOutExpo
                                  .transform(_rippleCtrl.value);
                              final scale = 0.86 + (1.18 - 0.86) * t;
                              final alpha = (0.90 * (1.0 - t)).clamp(0.0, 1.0);
                              return Opacity(
                                opacity: alpha,
                                child: Transform.scale(
                                  scale: scale,
                                  child: Container(
                                    width: 62,
                                    height: 62,
                                    decoration: BoxDecoration(
                                      color: const Color(0xBD18191C),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white24,
                                        width: 1.2,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: BiliPlayPauseVectorIcon(
                                      playing: !_rippleShowsPlay,
                                      color: Colors.white,
                                      size: 28,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),

                    // 7. Hold-to-Fast-Forward Top Indicator Pill (synced offset 18 -> 60)
                    Positioned(
                      top: 18,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _controlsCurve,
                          builder: (context, child) {
                            final dy = (isMiniPlayer ? 0.0 : 42.0) *
                                _controlsCurve.value;
                            return Transform.translate(
                              offset: Offset(0, dy),
                              child: child,
                            );
                          },
                          child: Center(
                            child: BiliOriginPopover(
                              visible: _fastForwardActive,
                              origin: Alignment.topCenter,
                              builder: (_) =>
                                  BiliFastForwardPill(speed: _fastForwardRate),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // 8. Centered 3-Icon Triple Charge HUD (Fullscreen / Widescreen)
                    if (widget.tripleHoldProgressNotifier != null &&
                        (widget.isFullscreen ||
                            widget.isWebFullscreen ||
                            widget.isWidescreen))
                      IgnorePointer(
                        child: Center(
                          child: ValueListenableBuilder<double>(
                            valueListenable: widget.tripleHoldProgressNotifier!,
                            builder: (context, progress, _) {
                              final visible = progress > 0.01;
                              if (visible) {
                                _lastTripleHudProgress =
                                    progress.clamp(0.0, 1.0);
                              }
                              return BiliOriginPopover(
                                visible: visible,
                                origin: Alignment.center,
                                builder: (_) => _buildTripleChargeHud(
                                  _lastTripleHudProgress,
                                ),
                              );
                            },
                          ),
                        ),
                      ),

                    // 9. Stats for Nerds Translucent HUD (synced offset 14 -> 58)
                    Positioned(
                      left: 14,
                      top: 14,
                      child: AnimatedBuilder(
                        animation: _controlsCurve,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(0, 44.0 * _controlsCurve.value),
                            child: child,
                          );
                        },
                        child: BiliOriginPopover(
                          visible: _showStatsOverlay && !isMiniPlayer,
                          origin: Alignment.topLeft,
                          builder: (_) => _buildStatsOverlay(),
                        ),
                      ),
                    ),

                    // 10. Debounced (180ms) Buffering / Stream Loading Indicator
                    ValueListenableBuilder<bool>(
                      valueListenable: _showBufferingIndicator,
                      builder: (context, showBuf, _) {
                        final showBufOverlay =
                            (widget.loadingStream || showBuf) &&
                                effectiveError == null &&
                                !_showPostRoll;
                        return Center(
                          child: BiliOriginPopover(
                            visible: showBufOverlay,
                            origin: Alignment.center,
                            builder: (_) => RepaintBoundary(
                              child: AnimatedBuilder(
                                animation: _bufferPosListenable,
                                builder: (context, _) {
                                  final bufAhead =
                                      ((_buffered.value - _position.value)
                                                  .inMilliseconds /
                                              1000.0)
                                          .clamp(0.0, 999.0);
                                  final msg = widget.loadingStream
                                      ? '正在解析播放流...'
                                      : (bufAhead > 0.05
                                          ? '正在缓冲 · 已缓存 ${bufAhead.toStringAsFixed(1)}s'
                                          : '努力缓冲中...');
                                  return Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: isMiniPlayer ? 12 : 18,
                                      vertical: isMiniPlayer ? 8 : 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.black.withValues(alpha: 0.72),
                                      borderRadius: BorderRadius.circular(
                                        BiliTheme.rLg,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        BiliTvLoadingIndicator(
                                          size: isMiniPlayer ? 22 : 28,
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          msg,
                                          style: BiliTheme.textStyle(
                                            color: Colors.white,
                                            fontSize: isMiniPlayer ? 12 : 13,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        );
                      },
                    ),

                    // 11. Stream Error Overlay (with Retry)
                    if (effectiveError != null)
                      Center(
                        child: Container(
                          padding: EdgeInsets.all(isMiniPlayer ? 12 : 20),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.84),
                            borderRadius: BorderRadius.circular(BiliTheme.rLg),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                color: BiliTheme.biliPink,
                                size: isMiniPlayer ? 26 : 36,
                              ),
                              const SizedBox(height: 8),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: isMiniPlayer ? 260 : 320,
                                ),
                                child: Text(
                                  effectiveError,
                                  textAlign: TextAlign.center,
                                  maxLines: isMiniPlayer ? 2 : 4,
                                  overflow: TextOverflow.ellipsis,
                                  style: BiliTheme.textStyle(
                                    color: Colors.white,
                                    fontSize: isMiniPlayer ? 12 : 13,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              BiliPressScale(
                                child: FilledButton.icon(
                                  onPressed: () {
                                    setState(() {
                                      _internalError = null;
                                      _videoMirrorIndex = 0;
                                      _audioMirrorIndex = 0;
                                      _loadedStreamKey = null;
                                    });
                                    if (widget.onRetry != null) {
                                      widget.onRetry!();
                                    } else {
                                      _openIfNeeded();
                                    }
                                  },
                                  icon: const BiliRefreshVectorIcon(
                                    color: Colors.white,
                                    size: 15,
                                  ),
                                  label: const Text('重试加载'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // 12. Ending / Post-Roll Overlay (`播完后界面`)
                    Positioned.fill(
                      child: BiliOriginPopover(
                        visible: _showPostRoll && effectiveError == null,
                        origin: Alignment.center,
                        builder: (_) =>
                            _buildPostRollOverlay(playerWidth, playerHeight),
                      ),
                    ),

                    // 13. Center HUD Toast (0ms instant keyboard enter + 140ms easeOutExit fade)
                    IgnorePointer(
                      child: Center(
                        child: ExcludeSemantics(
                          excluding: _hudMessage == null,
                          child: Semantics(
                            container: true,
                            liveRegion: true,
                            child: AnimatedBuilder(
                              animation: _hudCurve,
                              builder: (context, child) {
                                final t = _hudCurve.value;
                                if (t <= 0.001 || _lastHudMessage.isEmpty) {
                                  return const SizedBox.shrink();
                                }
                                final scale = (reduce || _hudInstantEnter)
                                    ? 1.0
                                    : (0.95 + 0.05 * t);
                                return Opacity(
                                  opacity: t.clamp(0.0, 1.0),
                                  child: Transform.scale(
                                    scale: scale,
                                    child: child,
                                  ),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.78),
                                  borderRadius:
                                      BorderRadius.circular(BiliTheme.rMd),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.10),
                                  ),
                                ),
                                child: Text(
                                  _hudMessage ?? _lastHudMessage,
                                  style: BiliTheme.textStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // 14. Screenshot Saved Interactive Toast (synced offset 16 -> 58)
                    Positioned(
                      right: 16,
                      top: 16,
                      child: AnimatedBuilder(
                        animation: _controlsCurve,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(0, 42.0 * _controlsCurve.value),
                            child: child,
                          );
                        },
                        child: BiliOriginPopover(
                          visible:
                              _screenshotSavedPath != null && !isMiniPlayer,
                          origin: Alignment.topRight,
                          builder: (_) {
                            final savedPath =
                                _screenshotSavedPath ?? _lastScreenshotPath;
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xE818191C),
                                borderRadius:
                                    BorderRadius.circular(BiliTheme.rMd),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: BiliTheme.biliBlue,
                                    size: 15,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '截图已保存',
                                    style: BiliTheme.textStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: savedPath == null
                                          ? null
                                          : () =>
                                              _openScreenshotFolder(savedPath),
                                      child: Text(
                                        '打开目录',
                                        style: BiliTheme.textStyle(
                                          color: BiliTheme.biliPink,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => setState(
                                        () => _screenshotSavedPath = null,
                                      ),
                                      child: const Padding(
                                        padding: EdgeInsets.all(2),
                                        child: Icon(
                                          Icons.close_rounded,
                                          color: Colors.white54,
                                          size: 14,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                    // 15. Resume Playback Toast (synced offset 18 -> 84)
                    Positioned(
                      left: 16,
                      bottom: 18,
                      child: AnimatedBuilder(
                        animation: _controlsCurve,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(0, -66.0 * _controlsCurve.value),
                            child: child,
                          );
                        },
                        child: BiliOriginPopover(
                          visible: showResumeToast,
                          origin: Alignment.bottomLeft,
                          builder: (_) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xDD18191C),
                              borderRadius:
                                  BorderRadius.circular(BiliTheme.rMd),
                              border: Border.all(color: Colors.white12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () =>
                                        setState(() => _resumeDismissed = true),
                                    child: const Padding(
                                      padding: EdgeInsets.all(2),
                                      child: Icon(
                                        Icons.close_rounded,
                                        color: Colors.white54,
                                        size: 15,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '上次看到 ${FormatUtils.formatDurationObj(Duration(milliseconds: widget.resumeTimeMs))}',
                                  style: BiliTheme.textStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      _player.seek(
                                        Duration(
                                          milliseconds: widget.resumeTimeMs,
                                        ),
                                      );
                                      setState(() => _resumeDismissed = true);
                                      _showHud('已跳转至上次观看进度');
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        '点击跳转',
                                        style: BiliTheme.textStyle(
                                          color: BiliTheme.biliPink,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // 16. Top Title & Quick Status Bar (skipped in compact mini-player)
                    if (!isMiniPlayer)
                      Focus(
                        skipTraversal: true,
                        canRequestFocus: false,
                        onFocusChange: (hasFocus) {
                          _topControlsFocused = hasFocus;
                          if (hasFocus) {
                            _revealControls();
                          } else {
                            _scheduleHideControls();
                          }
                        },
                        child: ExcludeFocus(
                          excluding: !_showControls && !_topControlsFocused,
                          child: ExcludeSemantics(
                            excluding: !_showControls && !_topControlsFocused,
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: RepaintBoundary(
                                child: IgnorePointer(
                                  ignoring: !_showControls,
                                  child: AnimatedBuilder(
                                    animation: _controlsCurve,
                                    builder: (context, child) {
                                      final t = _controlsCurve.value;
                                      return Opacity(
                                        opacity: t.clamp(0.0, 1.0),
                                        child: reduce
                                            ? child
                                            : Transform.translate(
                                                offset: Offset(
                                                  0,
                                                  (1.0 - t) * -10.0,
                                                ),
                                                child: child,
                                              ),
                                      );
                                    },
                                    child: _buildTopBar(playerWidth),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                    // 17. Bottom Control Bar (compact mini-player HUD vs full control bar)
                    Focus(
                      skipTraversal: true,
                      canRequestFocus: false,
                      onFocusChange: (hasFocus) {
                        _bottomControlsFocused = hasFocus;
                        if (hasFocus) {
                          _revealControls();
                        } else {
                          _scheduleHideControls();
                        }
                      },
                      child: ExcludeFocus(
                        excluding: !_showControls && !_bottomControlsFocused,
                        child: ExcludeSemantics(
                          excluding: !_showControls && !_bottomControlsFocused,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: RepaintBoundary(
                              child: IgnorePointer(
                                ignoring: !_showControls,
                                child: AnimatedBuilder(
                                  animation: _controlsCurve,
                                  builder: (context, child) {
                                    final t = _controlsCurve.value;
                                    return Opacity(
                                      opacity: t.clamp(0.0, 1.0),
                                      child: reduce
                                          ? child
                                          : Transform.translate(
                                              offset: Offset(
                                                0,
                                                (1.0 - t) * 10.0,
                                              ),
                                              child: child,
                                            ),
                                    );
                                  },
                                  child: isMiniPlayer
                                      ? _buildMiniBottomControls(
                                          playerWidth,
                                          progressPaintingEnabled,
                                        )
                                      : _buildBottomControls(
                                          playerWidth,
                                          progressPaintingEnabled,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // 18. Persistent 2.5px Bottom Mini Progress Bar (gated when hidden!)
                    if (!widget.isLive)
                      ValueListenableBuilder<DanmakuSettings>(
                        valueListenable: AppState.instance.danmakuNotifier,
                        builder: (context, dm, _) {
                          final showMini =
                              !_showControls && dm.showMiniProgressBar;
                          Widget buildMiniBar() {
                            final total =
                                _duration.value.inMilliseconds.toDouble();
                            final played = total > 0
                                ? (_position.value.inMilliseconds / total)
                                    .clamp(0.0, 1.0)
                                : 0.0;
                            final buf = total > 0
                                ? (_buffered.value.inMilliseconds / total)
                                    .clamp(0.0, 1.0)
                                : 0.0;
                            return CustomPaint(
                              painter: _MiniProgressPainter(
                                playedFrac: played,
                                bufferedFrac: buf,
                                accentColor: accentColor,
                              ),
                            );
                          }

                          return Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: 2.5,
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                opacity: showMini ? 1.0 : 0.0,
                                duration: BiliMotion.resolveDuration(
                                  context,
                                  const Duration(milliseconds: 140),
                                ),
                                curve: BiliMotion.easeOutExpo,
                                child: RepaintBoundary(
                                  child: showMini
                                      ? AnimatedBuilder(
                                          animation: _miniProgressListenable,
                                          builder: (context, _) =>
                                              buildMiniBar(),
                                        )
                                      : buildMiniBar(),
                                ),
                              ),
                            ),
                          );
                        },
                      ),

                    // 19. Hover Vertical Volume Popover (anchored cleanly above progress bar)
                    if (!isMiniPlayer)
                      Positioned(
                        left: 0,
                        top: 0,
                        child: CompositedTransformFollower(
                          link: _volumeLayerLink,
                          showWhenUnlinked: false,
                          targetAnchor: Alignment.topCenter,
                          followerAnchor: Alignment.bottomCenter,
                          offset: const Offset(0, 2),
                          child: BiliOriginPopover(
                            visible: _showControls && _volumeHovering,
                            origin: Alignment.bottomCenter,
                            builder: (_) => _buildVolumePopover(),
                          ),
                        ),
                      ),

                    // 20. Trigger-Anchored Lazy Origin-Aware Player Popovers
                    if (!isMiniPlayer) ...[
                      if (widget.qualities.isNotEmpty)
                        _buildAnchoredPopover(
                          popover: _PlayerPopover.quality,
                          triggerKey: _qualityBtnKey,
                          popoverWidth: 212,
                          playerWidth: playerWidth,
                          builder: (_, safeW) =>
                              _buildQualityPanel(popoverMaxHeight, safeW),
                        ),
                      if (widget.isLive && widget.liveLineLabels.length > 1)
                        _buildAnchoredPopover(
                          popover: _PlayerPopover.liveLine,
                          triggerKey: _liveLineBtnKey,
                          popoverWidth: 164,
                          playerWidth: playerWidth,
                          builder: (_, safeW) =>
                              _buildLiveLinePanel(popoverMaxHeight, safeW),
                        ),
                      if (!widget.isLive)
                        _buildAnchoredPopover(
                          popover: _PlayerPopover.speed,
                          triggerKey: _speedBtnKey,
                          popoverWidth: 132,
                          playerWidth: playerWidth,
                          builder: (_, safeW) =>
                              _buildSpeedPanel(popoverMaxHeight, safeW),
                        ),
                      if (_danmakuAvailable)
                        _buildAnchoredPopover(
                          popover: _PlayerPopover.danmaku,
                          triggerKey: _dmSettingsBtnKey,
                          popoverWidth: 356,
                          playerWidth: playerWidth,
                          builder: (_, safeW) => _buildDanmakuSettingsPanel(
                            popoverMaxHeight,
                            safeW,
                          ),
                        ),
                      if (!widget.isLive && _canSendDanmaku)
                        _buildAnchoredPopover(
                          popover: _PlayerPopover.danmakuSendStyle,
                          triggerKey: _dmStyleBtnKey,
                          popoverWidth: 280,
                          playerWidth: playerWidth,
                          builder: (_, safeW) =>
                              _buildDanmakuSendStylePanel(safeW),
                        ),
                      _buildAnchoredPopover(
                        popover: _PlayerPopover.settings,
                        triggerKey: _settingsBtnKey,
                        popoverWidth: 318,
                        playerWidth: playerWidth,
                        builder: (_, safeW) =>
                            _buildPlayerSettingsPanel(popoverMaxHeight, safeW),
                      ),
                      if (!widget.isLive && widget.subtitleTracks.isNotEmpty)
                        _buildAnchoredPopover(
                          popover: _PlayerPopover.subtitle,
                          triggerKey: _subtitleBtnKey,
                          popoverWidth: 272,
                          playerWidth: playerWidth,
                          builder: (_, safeW) =>
                              _buildSubtitlePanel(popoverMaxHeight, safeW),
                        ),
                      if (!widget.isLive && widget.chapters.isNotEmpty)
                        _buildAnchoredPopover(
                          popover: _PlayerPopover.chapters,
                          triggerKey: _chaptersBtnKey,
                          popoverWidth: 300,
                          playerWidth: playerWidth,
                          builder: (_, safeW) =>
                              _buildChaptersPanel(popoverMaxHeight, safeW),
                        ),
                      if (!widget.isLive &&
                          widget.episodes.length > 1 &&
                          widget.onSelectEpisode != null)
                        _buildAnchoredPopover(
                          popover: _PlayerPopover.episodes,
                          triggerKey: _episodesBtnKey,
                          popoverWidth: 300,
                          playerWidth: playerWidth,
                          builder: (_, safeW) =>
                              _buildEpisodesPanel(popoverMaxHeight, safeW),
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // CENTERED 3-ICON TRIPLE CHARGE HUD (FULLSCREEN / WIDESCREEN)
  // ===========================================================================

  Widget _buildTripleChargeHud(double progress) {
    final full = progress >= 0.99;
    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xCC18191C),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: BiliTheme.biliPink.withValues(alpha: 0.45),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x88000000),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _tripleChargeBadge(
                  progress: progress,
                  icon: BiliLikeVectorIcon(
                    active: full,
                    color: BiliTheme.biliPink,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 18),
                _tripleChargeBadge(
                  progress: progress,
                  icon: BiliCoinVectorIcon(
                    active: full,
                    color: BiliTheme.biliPink,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 18),
                _tripleChargeBadge(
                  progress: progress,
                  icon: BiliStarVectorIcon(
                    active: full,
                    color: BiliTheme.biliPink,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              full ? '感谢三连！' : '长按 Q 一键三连 ${(progress * 100).round()}%',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tripleChargeBadge({
    required double progress,
    required Widget icon,
  }) {
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size.square(44),
            painter: _CircleProgressPainter(
              progress: progress,
              color: BiliTheme.biliPink,
              trackColor: Colors.white24,
              strokeWidth: 2.8,
            ),
          ),
          icon,
        ],
      ),
    );
  }

  // ===========================================================================
  // ENDING / POST-ROLL OVERLAY UI (`播完后界面`)
  // ===========================================================================

  Widget _buildPostRollOverlay(double playerWidth, double playerHeight) {
    final isTiny = playerWidth < 460 || playerHeight < 250;
    final related =
        isTiny ? const <VideoItem>[] : widget.relatedVideos.take(4).toList();
    final isCompact = playerWidth < 680 || playerHeight < 360;
    final showCountdownBanner = _autoNextCountdown > 0;
    final nextTitle = _resolveNextUpTitle();

    return Container(
      color: const Color(0xD9101216),
      padding: EdgeInsets.fromLTRB(
        isTiny ? 12 : (isCompact ? 16 : 28),
        isTiny ? 12 : 54,
        isTiny ? 12 : (isCompact ? 16 : 28),
        isTiny ? 48 : 74,
      ),
      child: Center(
        child: Scrollbar(
          controller: _postRollScrollCtrl,
          child: SingleChildScrollView(
            controller: _postRollScrollCtrl,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 740),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showCountdownBanner) ...[
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: isTiny ? 10 : 16,
                        vertical: isTiny ? 8 : 11,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(BiliTheme.rLg),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        alignment: WrapAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 30,
                                height: 30,
                                child: AnimatedBuilder(
                                  animation: _postRollCountdownCtrl,
                                  builder: (context, _) {
                                    return Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        CustomPaint(
                                          size: const Size.square(30),
                                          painter: _CircleProgressPainter(
                                            progress: 1.0 -
                                                _postRollCountdownCtrl.value,
                                            color: BiliTheme.biliPink,
                                            trackColor: Colors.white24,
                                            strokeWidth: 2.4,
                                          ),
                                        ),
                                        Text(
                                          '$_autoNextCountdown',
                                          style: BiliTheme.textStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: isTiny ? 180 : 300,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${_autoNextCountdown}s 后自动播放下一集',
                                      style: BiliTheme.textStyle(
                                        color: Colors.white70,
                                        fontSize: 11.5,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      nextTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: BiliTheme.textStyle(
                                        color: Colors.white,
                                        fontSize: isTiny ? 12.5 : 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BiliPressScale(
                                child: FilledButton(
                                  onPressed: _playNextFromPostRoll,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: BiliTheme.biliPink,
                                    minimumSize: const Size(76, 32),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    textStyle: BiliTheme.textStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  child: const Text('立即播放'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              BiliPressScale(
                                child: OutlinedButton(
                                  onPressed: _cancelPostRollCountdown,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white70,
                                    side:
                                        const BorderSide(color: Colors.white24),
                                    minimumSize: const Size(72, 32),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    textStyle: BiliTheme.textStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                  child: const Text('取消连播'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: isTiny ? 10 : 16),
                  ] else ...[
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.center,
                      children: [
                        Text(
                          '播放已结束',
                          style: BiliTheme.textStyle(
                            color: Colors.white70,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (widget.hasNextEpisode)
                          BiliPressScale(
                            child: FilledButton(
                              onPressed: _playNextFromPostRoll,
                              style: FilledButton.styleFrom(
                                backgroundColor: BiliTheme.biliPink,
                                minimumSize: const Size(82, 32),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                textStyle: BiliTheme.textStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              child: const Text('播放下一集'),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: isTiny ? 10 : 14),
                  ],

                  // Related video preview cards (up to 4)
                  if (related.isNotEmpty) ...[
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      alignment: WrapAlignment.center,
                      children: related.map((v) {
                        final cardW = isCompact ? 142.0 : 166.0;
                        return _buildPostRollVideoCard(v, cardW);
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Replay Action Pill
                  BiliPressScale(
                    onTap: _replayCurrentVideo,
                    semanticLabel: '重播',
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const BiliRefreshVectorIcon(
                            color: Colors.white,
                            size: 15,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '重播',
                            style: BiliTheme.textStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPostRollVideoCard(VideoItem video, double width) {
    final thumbH = width * 9.0 / 16.0;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _dismissPostRoll();
          widget.onSelectRelatedVideo?.call(video);
        },
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  BiliImage(
                    url: video.cover,
                    width: width,
                    height: thumbH,
                    borderRadius: BorderRadius.circular(BiliTheme.rMd),
                    thumbType: BiliThumbType.smallThumb,
                  ),
                  if (video.duration > 0)
                    Positioned(
                      right: 5,
                      bottom: 5,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(BiliTheme.rXs),
                        ),
                        child: Text(
                          FormatUtils.formatDuration(video.duration),
                          style: BiliTheme.textStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                FormatUtils.safeText(video.title, '相关推荐'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BiliTheme.textStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  height: 1.3,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // TOP & BOTTOM CONTROL BARS
  // ===========================================================================

  Widget _playerIconBtn({
    required String tooltip,
    required Widget icon,
    required VoidCallback? onPressed,
    BoxConstraints? constraints,
    bool preferBelow = false,
  }) {
    return BiliTooltip(
      message: tooltip,
      preferBelow: preferBelow,
      child: Semantics(
        button: true,
        label: tooltip,
        child: BiliPressScale(
          enabled: onPressed != null,
          child: IconButton(
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.standard,
            ),
            padding: EdgeInsets.zero,
            constraints: constraints,
            icon: icon,
            onPressed: onPressed,
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(double playerWidth) {
    final isCompact = playerWidth < 680;
    final hasAb = _abPointA != null || _abPointB != null;

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xCC000000), Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          if (widget.isFullscreen || widget.isWebFullscreen)
            _playerIconBtn(
              tooltip: '退出全屏 (Esc)',
              preferBelow: true,
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              onPressed: () {
                if (widget.isFullscreen) {
                  _toggleFullscreen();
                } else {
                  widget.onToggleWebFullscreen?.call(false);
                }
              },
            ),
          Expanded(
            child: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BiliTheme.textStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          if (hasAb && !widget.isLive) ...[
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() {
                    _abPointA = null;
                    _abPointB = null;
                  });
                  _showHud('已清除 A-B 循环');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: BiliTheme.biliPink.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: BiliTheme.biliPink.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Text(
                    'A-B ${_abPointA != null ? FormatUtils.formatDurationObj(_abPointA!) : '--'} ~ ${_abPointB != null ? FormatUtils.formatDurationObj(_abPointB!) : '--'}',
                    style: BiliTheme.textStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (!isCompact &&
              widget.onlineTotal.isNotEmpty &&
              !widget.isLive) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${widget.onlineTotal} 人正在看',
                style: BiliTheme.textStyle(
                  color: Colors.white70,
                  fontSize: 11.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (widget.isLive)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: BiliTheme.biliPink,
                borderRadius: BorderRadius.circular(BiliTheme.rXs),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BiliLiveEqualizerIcon(color: Colors.white, size: 11),
                  const SizedBox(width: 4),
                  Text(
                    'LIVE',
                    style: BiliTheme.textStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          _playerIconBtn(
            tooltip: _alwaysOnTop ? '取消窗口置顶' : '窗口置顶小窗',
            preferBelow: true,
            constraints: const BoxConstraints.tightFor(width: 34, height: 34),
            icon: Icon(
              _alwaysOnTop ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              color: _alwaysOnTop ? BiliTheme.biliPink : Colors.white70,
              size: 18,
            ),
            onPressed: _toggleAlwaysOnTop,
          ),
          _playerIconBtn(
            tooltip: '截取当前画面 (S)',
            preferBelow: true,
            constraints: const BoxConstraints.tightFor(width: 34, height: 34),
            icon: const Icon(
              Icons.camera_alt_outlined,
              color: Colors.white70,
              size: 18,
            ),
            onPressed: _captureScreenshot,
          ),
        ],
      ),
    );
  }

  /// Streamlined compact HUD for floating mini-player / PiP (`< 460px` or `isPipMode`):
  /// Play/Pause, compact tabular timecode, mute/volume toggle, restore & fullscreen
  /// with zero `RenderFlex overflow`.
  Widget _buildMiniBottomControls(
    double playerWidth,
    bool progressPaintingEnabled,
  ) {
    const miniConstraints = BoxConstraints.tightFor(width: 30, height: 30);

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 4),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Color(0xE6000000)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!widget.isLive)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: BiliProgressBar(
                mediaKey: widget.mediaKey,
                positionNotifier: _position,
                durationNotifier: _duration,
                bufferedNotifier: _buffered,
                videoShot: widget.videoShot,
                chapters: widget.chapters,
                highEnergyCurve: const [],
                showHighEnergy: false,
                paintingEnabled: progressPaintingEnabled,
                onSeek: (target) {
                  _dismissPostRoll();
                  _danmakuOverlayKey.currentState?.dismissInspection();
                  _player.seek(target);
                  _revealControls();
                },
                onScrubStateChanged: (scrubbing) {
                  _scrubbing = scrubbing;
                  _revealControls();
                },
              ),
            ),
          Row(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: _playing,
                builder: (context, playing, _) {
                  return _playerIconBtn(
                    tooltip: playing ? '暂停 (Space)' : '播放 (Space)',
                    constraints: miniConstraints,
                    icon: BiliPlayPauseVectorIcon(
                      playing: playing,
                      color: Colors.white,
                      size: 18,
                    ),
                    onPressed: () => _togglePlayPause(showHudText: false),
                  );
                },
              ),
              if (widget.isLive)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: BiliTheme.biliPink,
                      borderRadius: BorderRadius.circular(BiliTheme.rXs),
                    ),
                    child: Text(
                      'LIVE',
                      style: BiliTheme.textStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ValueListenableBuilder<Duration>(
                    valueListenable: _position,
                    builder: (context, pos, _) {
                      return ValueListenableBuilder<Duration>(
                        valueListenable: _duration,
                        builder: (context, dur, _) {
                          final leftStr = _showRemainingTime
                              ? '-${FormatUtils.formatDurationObj(dur > pos ? dur - pos : Duration.zero)}'
                              : FormatUtils.formatDurationObj(pos);
                          final rightStr = FormatUtils.formatDurationObj(dur);
                          return MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(
                                () => _showRemainingTime = !_showRemainingTime,
                              ),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                child: Text(
                                  '$leftStr / $rightStr',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: BiliTheme.textStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              if (widget.isLive) const Spacer(),
              Listener(
                onPointerSignal: (sig) {
                  if (sig is PointerScrollEvent) {
                    if (sig.scrollDelta.dy < 0) {
                      _adjustVolume(5);
                    } else if (sig.scrollDelta.dy > 0) {
                      _adjustVolume(-5);
                    }
                  }
                },
                child: _playerIconBtn(
                  tooltip: _volume == 0 ? '取消静音 (M)' : '静音 (M) · 滚轮调音量',
                  constraints: miniConstraints,
                  icon: BiliVolumeVectorIcon(
                    level: _volume == 0 ? 0 : (_volume < 50 ? 1 : 2),
                    color: Colors.white,
                    size: 17,
                  ),
                  onPressed: _toggleMute,
                ),
              ),
              if (widget.onTogglePip != null && widget.isPipMode)
                _playerIconBtn(
                  tooltip: '返回主窗口',
                  constraints: miniConstraints,
                  icon: const BiliPipIcon(
                    active: true,
                    color: BiliTheme.biliPink,
                    size: 17,
                  ),
                  onPressed: widget.onTogglePip,
                ),
              _playerIconBtn(
                tooltip: widget.isFullscreen ? '退出全屏 (Esc)' : '全屏 (F)',
                constraints: miniConstraints,
                icon: BiliFullscreenIcon(
                  active: widget.isFullscreen,
                  color: Colors.white,
                  size: 17,
                ),
                onPressed: _toggleFullscreen,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomControls(
    double playerWidth,
    bool progressPaintingEnabled,
  ) {
    final layout = PlayerBarLayout(widget, playerWidth);
    final isCompact = layout.compact;
    final showEmbeddedDanmaku = layout.showInput;

    final qualityLabel = widget.qualities
            .where((q) => q.qn == widget.currentQuality)
            .map((q) => q.description)
            .firstOrNull ??
        (BiliConstants.qualityLabels[widget.currentQuality] ?? '画质');
    final displayQualityLabel =
        isCompact ? qualityLabel.split(' ').first : qualityLabel;

    final currentLineLabel = (widget.isLive && widget.liveLineLabels.length > 1)
        ? widget.liveLineLabels[widget.currentLiveLineIndex
            .clamp(0, widget.liveLineLabels.length - 1)]
        : '线路';

    final iconBtnConstraints = BoxConstraints.tightFor(
      width: isCompact ? 32 : 34,
      height: 34,
    );

    return Container(
      padding:
          EdgeInsets.fromLTRB(isCompact ? 8 : 12, 18, isCompact ? 8 : 12, 6),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Color(0xE6000000)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1:1 Bilibili Progress Bar (Segmented Chapters + Small-TV Knob + High-Energy PBP)
          if (!widget.isLive)
            ValueListenableBuilder<DanmakuSettings>(
              valueListenable: AppState.instance.danmakuNotifier,
              builder: (context, dm, _) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: BiliProgressBar(
                    mediaKey: widget.mediaKey,
                    positionNotifier: _position,
                    durationNotifier: _duration,
                    bufferedNotifier: _buffered,
                    videoShot: widget.videoShot,
                    chapters: widget.chapters,
                    highEnergyCurve: widget.highEnergyCurve,
                    showHighEnergy: dm.showHighEnergyBar,
                    paintingEnabled: progressPaintingEnabled,
                    onSeek: (target) {
                      _dismissPostRoll();
                      _danmakuOverlayKey.currentState?.dismissInspection();
                      _player.seek(target);
                      _revealControls();
                    },
                    onScrubStateChanged: (scrubbing) {
                      _scrubbing = scrubbing;
                      _revealControls();
                    },
                  ),
                );
              },
            ),

          // Responsive Control Row (guaranteed 0 overflow from 460px..1920px)
          Row(
            children: [
              // Prev Episode (Authentic BiliNextEpisodeIcon reversed)
              if (!widget.isLive && widget.hasPrevEpisode && !isCompact)
                _playerIconBtn(
                  tooltip: '上一P ([)',
                  constraints: iconBtnConstraints,
                  icon: const BiliNextEpisodeIcon(
                    color: Colors.white,
                    size: 19,
                    reversed: true,
                  ),
                  onPressed: widget.onPrevEpisode,
                ),

              // Play / Pause (160ms BiliPlayPauseVectorIcon morph)
              ValueListenableBuilder<bool>(
                valueListenable: _playing,
                builder: (context, playing, _) {
                  return _playerIconBtn(
                    tooltip: playing ? '暂停 (Space)' : '播放 (Space)',
                    constraints: iconBtnConstraints,
                    icon: BiliPlayPauseVectorIcon(
                      playing: playing,
                      color: Colors.white,
                      size: 21,
                    ),
                    onPressed: () => _togglePlayPause(showHudText: false),
                  );
                },
              ),

              // Next Episode (Authentic BiliNextEpisodeIcon)
              if (!widget.isLive && widget.hasNextEpisode && !layout.narrow)
                _playerIconBtn(
                  tooltip: '下一P (])',
                  constraints: iconBtnConstraints,
                  icon: const BiliNextEpisodeIcon(
                    color: Colors.white,
                    size: 19,
                  ),
                  onPressed: widget.onNextEpisode,
                ),

              // Clickable Tabular Timecode Display + Concise Active Chapter Title
              if (!widget.isLive)
                ValueListenableBuilder<Duration>(
                  valueListenable: _position,
                  builder: (context, pos, _) {
                    final activeChapter = (layout.chapterWidth >= 54 &&
                            widget.chapters.isNotEmpty)
                        ? _findActiveChapter(pos.inSeconds)
                        : null;
                    return ValueListenableBuilder<Duration>(
                      valueListenable: _duration,
                      builder: (context, dur, _) {
                        final leftStr = _showRemainingTime
                            ? '-${FormatUtils.formatDurationObj(dur > pos ? dur - pos : Duration.zero)}'
                            : FormatUtils.formatDurationObj(pos);
                        final rightStr = FormatUtils.formatDurationObj(dur);
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            BiliTooltip(
                              message:
                                  _showRemainingTime ? '点击切换已播放时间' : '点击切换剩余时间',
                              preferBelow: false,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => setState(
                                    () => _showRemainingTime =
                                        !_showRemainingTime,
                                  ),
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                        maxWidth: layout.timeWidth),
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: isCompact ? 3 : 5,
                                        vertical: 5,
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          layout.narrow
                                              ? leftStr
                                              : '$leftStr / $rightStr',
                                          style: BiliTheme.textStyle(
                                            color: Colors.white,
                                            fontSize: isCompact ? 12.5 : 13,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (activeChapter != null) ...[
                              MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () =>
                                      _togglePopover(_PlayerPopover.chapters),
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: layout.chapterWidth,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 4),
                                      child: Text(
                                        '· ${activeChapter.content}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: BiliTheme.textStyle(
                                          color: Colors.white70,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    );
                  },
                ),

              // Center: Embedded Danmaku Input Pill (Fullscreen / Web-Fullscreen / >= 960px)
              if (showEmbeddedDanmaku)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 340),
                        child: _buildEmbeddedDanmakuBar(),
                      ),
                    ),
                  ),
                )
              else
                const Spacer(),

              // Episodes (`选集`) Popover Button
              if (!widget.isLive &&
                  widget.episodes.length > 1 &&
                  widget.onSelectEpisode != null)
                KeyedSubtree(
                  key: _episodesBtnKey,
                  child: _controlTextBtn(
                    label: '选集',
                    maxWidth: layout.buttonWidth,
                    compact: isCompact,
                    active: _activePopover == _PlayerPopover.episodes,
                    onTap: () => _togglePopover(_PlayerPopover.episodes),
                  ),
                ),

              // Video Chapters button (`view_points`)
              if (!widget.isLive && widget.chapters.isNotEmpty && !isCompact)
                KeyedSubtree(
                  key: _chaptersBtnKey,
                  child: _controlTextBtn(
                    label: '章节',
                    maxWidth: layout.buttonWidth,
                    compact: isCompact,
                    active: _activePopover == _PlayerPopover.chapters,
                    onTap: () => _togglePopover(_PlayerPopover.chapters),
                  ),
                ),

              // Subtitles button (`BiliSubtitleVectorIcon`)
              if (!widget.isLive &&
                  widget.subtitleTracks.isNotEmpty &&
                  !isCompact)
                KeyedSubtree(
                  key: _subtitleBtnKey,
                  child: _playerIconBtn(
                    tooltip: _loadingSubtitle
                        ? '字幕加载中...'
                        : (_activeSubtitleTrack != null
                            ? '字幕：${_activeSubtitleTrack!.lanDoc} (C)'
                            : '字幕 (C)'),
                    constraints: iconBtnConstraints,
                    icon: BiliSubtitleVectorIcon(
                      active: _activeSubtitleTrack != null,
                      color: (_activeSubtitleTrack != null ||
                              _activePopover == _PlayerPopover.subtitle)
                          ? BiliTheme.biliPink
                          : Colors.white,
                      size: 19,
                    ),
                    onPressed: () => _togglePopover(_PlayerPopover.subtitle),
                  ),
                ),

              // Danmaku Toggle (`BiliDanmakuToggleIcon`) & Settings (`BiliDanmakuSettingsIcon`)
              // Available on VOD AND Live rooms when danmakuController is attached!
              if (_danmakuAvailable)
                ValueListenableBuilder<DanmakuSettings>(
                  valueListenable: AppState.instance.danmakuNotifier,
                  builder: (context, dm, _) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _playerIconBtn(
                          tooltip: dm.enabled ? '关闭弹幕 (D)' : '开启弹幕 (D)',
                          constraints: iconBtnConstraints,
                          icon: BiliDanmakuToggleIcon(
                            enabled: dm.enabled,
                            color: dm.enabled
                                ? BiliTheme.biliPink
                                : Colors.white70,
                            size: 19,
                          ),
                          onPressed: () {
                            AppState.instance.updateDanmakuSettings(
                              dm.copyWith(enabled: !dm.enabled),
                            );
                          },
                        ),
                        KeyedSubtree(
                          key: _dmSettingsBtnKey,
                          child: _playerIconBtn(
                            tooltip: '弹幕设置',
                            constraints: iconBtnConstraints,
                            icon: BiliDanmakuSettingsIcon(
                              color: _activePopover == _PlayerPopover.danmaku
                                  ? BiliTheme.biliPink
                                  : Colors.white,
                              size: 19,
                            ),
                            onPressed: () =>
                                _togglePopover(_PlayerPopover.danmaku),
                          ),
                        ),
                      ],
                    );
                  },
                ),

              // Live CDN Line Switcher (`线路`)
              if (widget.isLive && widget.liveLineLabels.length > 1)
                KeyedSubtree(
                  key: _liveLineBtnKey,
                  child: _controlTextBtn(
                    label: currentLineLabel,
                    maxWidth: layout.qualityWidth,
                    compact: isCompact,
                    active: _activePopover == _PlayerPopover.liveLine,
                    onTap: () => _togglePopover(_PlayerPopover.liveLine),
                  ),
                ),

              // Quality Selector Popover Trigger
              if (widget.qualities.isNotEmpty)
                KeyedSubtree(
                  key: _qualityBtnKey,
                  child: _controlTextBtn(
                    label: displayQualityLabel,
                    maxWidth: layout.qualityWidth,
                    compact: isCompact,
                    active: _activePopover == _PlayerPopover.quality,
                    onTap: () => _togglePopover(_PlayerPopover.quality),
                  ),
                ),

              // Playback Speed Popover Trigger
              if (!widget.isLive)
                KeyedSubtree(
                  key: _speedBtnKey,
                  child: _controlTextBtn(
                    label: _speed == 1.0 ? '倍速' : '${_speed}x',
                    maxWidth: layout.speedWidth,
                    compact: isCompact,
                    active:
                        _speed != 1.0 || _activePopover == _PlayerPopover.speed,
                    onTap: () => _togglePopover(_PlayerPopover.speed),
                  ),
                ),

              // 1:1 Hover Vertical Volume Button (scroll wheel adjusts volume in ALL modes!)
              CompositedTransformTarget(
                link: _volumeLayerLink,
                child: Listener(
                  onPointerSignal: (sig) {
                    if (sig is PointerScrollEvent) {
                      if (sig.scrollDelta.dy < 0) {
                        _adjustVolume(5);
                      } else if (sig.scrollDelta.dy > 0) {
                        _adjustVolume(-5);
                      }
                    }
                  },
                  child: MouseRegion(
                    onEnter: (_) => _onVolumeHoverEnter(),
                    onExit: (_) => _onVolumeHoverExit(),
                    child: _playerIconBtn(
                      tooltip: '静音 (M) · 悬停/滚轮调节音量',
                      constraints: iconBtnConstraints,
                      icon: BiliVolumeVectorIcon(
                        level: _volume == 0 ? 0 : (_volume < 50 ? 1 : 2),
                        color:
                            _volumeHovering ? BiliTheme.biliPink : Colors.white,
                        size: 20,
                      ),
                      onPressed: _toggleMute,
                    ),
                  ),
                ),
              ),

              // Pro Settings Gear (`BiliSettingsGearIcon`)
              KeyedSubtree(
                key: _settingsBtnKey,
                child: _playerIconBtn(
                  tooltip: '播放设置',
                  constraints: iconBtnConstraints,
                  icon: BiliSettingsGearIcon(
                    color: _activePopover == _PlayerPopover.settings
                        ? BiliTheme.biliPink
                        : Colors.white,
                    size: 19,
                  ),
                  onPressed: () => _togglePopover(_PlayerPopover.settings),
                ),
              ),

              // Picture-in-Picture (`画中画` BiliPipIcon)
              if (widget.onTogglePip != null && !widget.isFullscreen)
                _playerIconBtn(
                  tooltip: widget.isPipMode ? '退出画中画' : '画中画小窗',
                  constraints: iconBtnConstraints,
                  icon: BiliPipIcon(
                    active: widget.isPipMode,
                    color: widget.isPipMode ? BiliTheme.biliPink : Colors.white,
                    size: 19,
                  ),
                  onPressed: widget.onTogglePip,
                ),

              // Widescreen / Theater Mode (`BiliWidescreenIcon`)
              if (widget.onToggleWidescreen != null &&
                  !widget.isFullscreen &&
                  !isCompact)
                _playerIconBtn(
                  tooltip: widget.isWidescreen ? '退出宽屏 (T)' : '宽屏模式 (T)',
                  constraints: iconBtnConstraints,
                  icon: BiliWidescreenIcon(
                    active: widget.isWidescreen,
                    color:
                        widget.isWidescreen ? BiliTheme.biliPink : Colors.white,
                    size: 19,
                  ),
                  onPressed: _toggleWidescreen,
                ),

              // Web Fullscreen (`BiliWebFullscreenIcon`)
              if (widget.onToggleWebFullscreen != null &&
                  !widget.isFullscreen &&
                  !isCompact)
                _playerIconBtn(
                  tooltip: widget.isWebFullscreen ? '退出网页全屏 (W)' : '网页全屏 (W)',
                  constraints: iconBtnConstraints,
                  icon: BiliWebFullscreenIcon(
                    active: widget.isWebFullscreen,
                    color: widget.isWebFullscreen
                        ? BiliTheme.biliPink
                        : Colors.white,
                    size: 19,
                  ),
                  onPressed: _toggleWebFullscreen,
                ),

              // OS Fullscreen (`BiliFullscreenIcon`)
              _playerIconBtn(
                tooltip: widget.isFullscreen ? '退出全屏 (Esc)' : '全屏 (F)',
                constraints: iconBtnConstraints,
                icon: BiliFullscreenIcon(
                  active: widget.isFullscreen,
                  color: Colors.white,
                  size: 19,
                ),
                onPressed: _toggleFullscreen,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmbeddedDanmakuBar() {
    return Container(
      height: 30,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: _danmakuInputFocusNode.hasFocus
              ? BiliTheme.biliPink.withValues(alpha: 0.85)
              : Colors.white.withValues(alpha: 0.14),
        ),
      ),
      child: Row(
        children: [
          KeyedSubtree(
            key: _dmStyleBtnKey,
            child: BiliTooltip(
              message: '弹幕样式（字号 / 模式 / 颜色）',
              preferBelow: false,
              child: BiliPressScale(
                child: InkWell(
                  onTap: () => _togglePopover(_PlayerPopover.danmakuSendStyle),
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(15),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'A',
                          style: BiliTheme.textStyle(
                            color: _activePopover ==
                                    _PlayerPopover.danmakuSendStyle
                                ? BiliTheme.biliPink
                                : Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: Color(0xFF000000 | _dmSendColor),
                            shape: BoxShape.circle,
                            border:
                                Border.all(color: Colors.white54, width: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(width: 1, height: 14, color: Colors.white24),
          Expanded(
            child: TextField(
              controller: _danmakuInput,
              focusNode: _danmakuInputFocusNode,
              style: BiliTheme.textStyle(color: Colors.white, fontSize: 12),
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _submitEmbeddedDanmaku(),
              decoration: InputDecoration(
                hintText: '发个友善的弹幕见证当下',
                hintStyle: BiliTheme.textStyle(
                  color: Colors.white54,
                  fontSize: 11.5,
                ),
                filled: false,
                isDense: true,
                border: InputBorder.none,
                focusedBorder: InputBorder.none,
                enabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
              ),
            ),
          ),
          BiliPressScale(
            onTap: _sendingDanmaku ? null : _submitEmbeddedDanmaku,
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: _sendingDanmaku
                    ? BiliTheme.biliPink.withValues(alpha: 0.5)
                    : BiliTheme.biliPink,
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(15),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                _sendingDanmaku ? '发送中' : '发送',
                style: BiliTheme.textStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVolumePopover() {
    // Invisible bottom hover bridge clears the progress bar cleanly while keeping
    // pointer hover continuous between the Volume button and vertical slider.
    return Listener(
      onPointerSignal: (sig) {
        if (sig is PointerScrollEvent) {
          if (sig.scrollDelta.dy < 0) {
            _adjustVolume(5);
          } else if (sig.scrollDelta.dy > 0) {
            _adjustVolume(-5);
          }
        }
      },
      child: MouseRegion(
        onEnter: (_) => _onVolumeHoverEnter(),
        onExit: (_) => _onVolumeHoverExit(),
        child: Container(
          color: Colors.transparent,
          padding: EdgeInsets.only(bottom: widget.isLive ? 10.0 : 34.0),
          child: Container(
            width: 44,
            height: 148,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xF018191C),
              borderRadius: BorderRadius.circular(BiliTheme.rMd),
              border: Border.all(color: Colors.white12),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x70000000),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                Text(
                  '${_volume.round()}',
                  style: BiliTheme.textStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3.0,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5.5,
                        ),
                        overlayShape:
                            const RoundSliderOverlayShape(overlayRadius: 10),
                        activeTrackColor: BiliTheme.biliPink,
                        inactiveTrackColor: Colors.white24,
                        thumbColor: Colors.white,
                      ),
                      child: Slider(
                        min: 0,
                        max: 100,
                        value: _volume.clamp(0.0, 100.0),
                        onChanged: (v) => _setVolume(v, showHud: false),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // POPOVER PANELS
  // ===========================================================================

  Widget _buildDanmakuSendStylePanel(double width) {
    return Material(
      color: const Color(0xF018191C),
      borderRadius: BorderRadius.circular(BiliTheme.rLg),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: width,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(BiliTheme.rLg),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Semantics(
                  header: true,
                  child: const Text(
                    '弹幕发送样式',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: '关闭面板',
                  icon:
                      const Icon(Icons.close, color: Colors.white70, size: 15),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                  onPressed: () =>
                      setState(() => _activePopover = _PlayerPopover.none),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '字号',
              style: TextStyle(color: Colors.white60, fontSize: 11),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _darkChip(
                  label: '小 (18)',
                  selected: _dmSendFontSize <= 18,
                  onTap: () {
                    setState(() => _dmSendFontSize = 18);
                    _notifyDanmakuSendStyleChanged();
                  },
                ),
                const SizedBox(width: 6),
                _darkChip(
                  label: '标准 (25)',
                  selected: _dmSendFontSize > 18,
                  onTap: () {
                    setState(() => _dmSendFontSize = 25);
                    _notifyDanmakuSendStyleChanged();
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              '弹幕模式',
              style: TextStyle(color: Colors.white60, fontSize: 11),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _darkChip(
                  label: '滚动',
                  selected: _dmSendMode == 1,
                  onTap: () {
                    setState(() => _dmSendMode = 1);
                    _notifyDanmakuSendStyleChanged();
                  },
                ),
                const SizedBox(width: 6),
                _darkChip(
                  label: '顶部',
                  selected: _dmSendMode == 5,
                  onTap: () {
                    setState(() => _dmSendMode = 5);
                    _notifyDanmakuSendStyleChanged();
                  },
                ),
                const SizedBox(width: 6),
                _darkChip(
                  label: '底部',
                  selected: _dmSendMode == 4,
                  onTap: () {
                    setState(() => _dmSendMode = 4);
                    _notifyDanmakuSendStyleChanged();
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              '弹幕颜色',
              style: TextStyle(color: Colors.white60, fontSize: 11),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _biliDmColors.map((hex) {
                final selected = _dmSendColor == hex;
                final fill = Color(0xFF000000 | hex);
                final isLightSwatch = fill.computeLuminance() > 0.5;
                final label =
                    _biliDmColorNames[hex] ?? '#${hex.toRadixString(16)}';
                return Semantics(
                  button: true,
                  selected: selected,
                  label: '弹幕颜色：$label',
                  child: Tooltip(
                    message: label,
                    excludeFromSemantics: true,
                    child: InkWell(
                      onTap: () {
                        setState(() => _dmSendColor = hex);
                        _notifyDanmakuSendStyleChanged();
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: fill,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color:
                                selected ? BiliTheme.biliPink : Colors.white30,
                            width: selected ? 2.4 : 1.0,
                          ),
                        ),
                        child: selected
                            ? Icon(
                                Icons.check_rounded,
                                size: 13,
                                color: isLightSwatch
                                    ? const Color(0xFF18191C)
                                    : Colors.white,
                              )
                            : null,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveLinePanel(double maxHeight, double width) {
    return _ScrollablePopoverShell(
      width: width,
      maxHeight: maxHeight,
      title: '直播线路',
      onClose: () => setState(() => _activePopover = _PlayerPopover.none),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(widget.liveLineLabels.length, (idx) {
          final label = widget.liveLineLabels[idx];
          final selected = idx == widget.currentLiveLineIndex;
          return InkWell(
            onTap: () {
              setState(() => _activePopover = _PlayerPopover.none);
              widget.onSelectLiveLine?.call(idx);
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? BiliTheme.biliPink.withValues(alpha: 0.16)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: selected ? BiliTheme.biliPink : Colors.white,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (selected)
                    const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: BiliTheme.biliPink,
                    ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildQualityPanel(double maxHeight, double width) {
    final isLoggedIn = AppState.instance.isLoggedIn;
    final isVip = AppState.instance.currentUser?.isVip ?? false;

    return _ScrollablePopoverShell(
      width: width,
      maxHeight: maxHeight,
      title: '清晰度',
      onClose: () => setState(() => _activePopover = _PlayerPopover.none),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: widget.qualities.map((q) {
          final selected = q.qn == widget.currentQuality;
          final badge = q.badgeLabel;
          final Color badgeColor = switch (badge) {
            '限免' => const Color(0xFFF59E0B),
            '大会员' => BiliTheme.biliPink,
            '登录' => BiliTheme.biliBlue,
            _ => BiliTheme.biliPink,
          };
          final needsLoginBlock = q.needLogin && !isLoggedIn;
          final needsVipBlock = q.needVip && !isVip && !q.isFreeTrial;
          final isBlocked = needsLoginBlock || needsVipBlock;

          return InkWell(
            onTap: () {
              setState(() => _activePopover = _PlayerPopover.none);
              if (isBlocked) {
                if (widget.onQualityBlocked != null) {
                  widget.onQualityBlocked!(q);
                } else {
                  _showHud(
                    needsLoginBlock
                        ? '切换「${q.description}」需要先登录账号'
                        : '「${q.description}」需要大会员权限',
                  );
                }
                return;
              }
              widget.onQualityChanged?.call(q.qn);
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? BiliTheme.biliPink.withValues(alpha: 0.16)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      q.description,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: selected
                            ? BiliTheme.biliPink
                            : (isBlocked ? Colors.white60 : Colors.white),
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (badge.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(BiliTheme.rXs),
                      ),
                      child: Text(
                        badge,
                        style: BiliTheme.textStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (selected)
                    const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: BiliTheme.biliPink,
                    ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSpeedPanel(double maxHeight, double width) {
    return _ScrollablePopoverShell(
      width: width,
      maxHeight: maxHeight,
      title: '倍速',
      onClose: () => setState(() => _activePopover = _PlayerPopover.none),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: _speedOptions.map((r) {
          final selected = (_speed - r).abs() < 0.01;
          return InkWell(
            onTap: () {
              _setSpeed(r);
              setState(() => _activePopover = _PlayerPopover.none);
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? BiliTheme.biliPink.withValues(alpha: 0.16)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${r}x',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: selected ? BiliTheme.biliPink : Colors.white,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w400,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (selected)
                    const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: BiliTheme.biliPink,
                    ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildEpisodesPanel(double maxHeight, double width) {
    return _ScrollablePopoverShell(
      width: width,
      maxHeight: maxHeight,
      title: '选集 (${widget.episodes.length})',
      onClose: () => setState(() => _activePopover = _PlayerPopover.none),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(widget.episodes.length, (idx) {
          final ep = widget.episodes[idx];
          final active = idx == widget.currentEpisodeIndex;
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: InkWell(
              onTap: () {
                setState(() => _activePopover = _PlayerPopover.none);
                widget.onSelectEpisode?.call(idx);
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: active
                      ? BiliTheme.biliPink.withValues(alpha: 0.16)
                      : Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(8),
                  border: active
                      ? Border.all(
                          color: BiliTheme.biliPink.withValues(alpha: 0.6),
                        )
                      : null,
                ),
                child: Row(
                  children: [
                    if (active) ...[
                      const BiliLiveEqualizerIcon(
                        color: BiliTheme.biliPink,
                        size: 12,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ep.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: active ? BiliTheme.biliPink : Colors.white,
                              fontSize: 12.5,
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                          if (ep.subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              ep.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _controlTextBtn({
    required String label,
    required double maxWidth,
    required bool active,
    required VoidCallback onTap,
    bool compact = false,
  }) {
    return BiliPressScale(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(BiliTheme.rSm),
        child: Container(
          constraints: BoxConstraints(maxWidth: maxWidth),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 4 : 6,
            vertical: 5,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BiliTheme.textStyle(
              color: active ? BiliTheme.biliPink : Colors.white,
              fontSize: compact ? 12.5 : 13,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatsOverlay() {
    final st = _player.state;
    final w = st.width ?? 0;
    final h = st.height ?? 0;
    final bufAhead =
        ((_buffered.value - _position.value).inMilliseconds / 1000.0)
            .clamp(0.0, 999.0);
    final vBitrateMbps = (widget.activeVideoBitrate ?? 0) > 0
        ? '${((widget.activeVideoBitrate ?? 0) / 1000000.0).toStringAsFixed(2)} Mbps'
        : '--';
    final aBitrateKbps = st.audioBitrate != null && st.audioBitrate! > 0
        ? '${(st.audioBitrate! / 1000).round()} kbps'
        : '--';
    final cdnLabel =
        _videoMirrorIndex == 0 ? '主 CDN' : '备用 CDN #${_videoMirrorIndex + 1}';

    final diagnosticText = [
      '分辨率: ${w > 0 ? '${w}x$h' : '--'}',
      '视频编码: ${widget.activeCodecDetail ?? widget.currentCodec}',
      '硬件解码: $_mpvHwdecCurrent',
      '实时帧率: $_mpvEstimatedFps',
      '丢帧计数: $_mpvFrameDrops',
      '音画同步: $_mpvAvSync',
      '视频码率: $vBitrateMbps',
      '音频码率: $aBitrateKbps',
      '已缓冲: ${bufAhead.toStringAsFixed(1)} s',
      '线路: $cdnLabel',
    ].join('\n');

    return Container(
      width: 294,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xDC14161A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Text(
                '视频统计信息',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: diagnosticText));
                    _showHud('已复制视频统计信息');
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      '复制信息',
                      style: TextStyle(
                        color: BiliTheme.biliBlue,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleStatsOverlay,
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(Icons.close, color: Colors.white60, size: 15),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _statLine('分辨率', w > 0 ? '${w}x$h' : '--'),
          _statLine('视频编码', widget.activeCodecDetail ?? widget.currentCodec),
          _statLine('硬件解码', _mpvHwdecCurrent),
          _statLine('实时帧率', _mpvEstimatedFps),
          _statLine('丢帧 / 同步', '$_mpvFrameDrops 帧 · $_mpvAvSync'),
          _statLine('视频 / 音频码率', '$vBitrateMbps / $aBitrateKbps'),
          _statLine('已缓冲时长', '${bufAhead.toStringAsFixed(1)} s'),
          _statLine(
            '当前倍速',
            '${(_fastForwardActive ? _fastForwardRate : _speed)}x',
          ),
          _statLine('当前线路', cdnLabel),
        ],
      ),
    );
  }

  Widget _statLine(String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3.5),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              k,
              style: const TextStyle(color: Colors.white54, fontSize: 11.5),
            ),
          ),
          Expanded(
            child: Text(
              v,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerSettingsPanel(double maxHeight, double width) {
    return ListenableBuilder(
      listenable: _playerSettingsListenable,
      builder: (context, _) {
        final autoNext = AppState.instance.autoNextPart;
        final loudness = AppState.instance.loudnessNorm;
        final dmCfg = AppState.instance.danmakuSettings;

        return _ScrollablePopoverShell(
          width: width,
          maxHeight: maxHeight,
          title: '播放器高级设置',
          onClose: () => setState(() => _activePopover = _PlayerPopover.none),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              PlaybackTimerPanel(
                timer: _sleepTimer,
                live: widget.isLive,
                onEndSelected: _armEndPause,
                onFeedback: (text) => _showHud(text),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(color: Colors.white12, height: 1),
              ),
              // Video Codec selector
              if (widget.availableCodecs.isNotEmpty &&
                  widget.onCodecChanged != null) ...[
                const Text(
                  '视频编码',
                  style: TextStyle(color: Colors.white60, fontSize: 11.5),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ['AUTO', ...widget.availableCodecs].map((c) {
                    final selected = widget.currentCodec == c;
                    return _darkChip(
                      label: c == 'AUTO' ? '自动' : c,
                      selected: selected,
                      onTap: () => widget.onCodecChanged?.call(c),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
              ],

              // Audio quality selector
              if (widget.audioOptions.length > 1 &&
                  widget.onAudioChanged != null) ...[
                const Text(
                  '音质选择',
                  style: TextStyle(color: Colors.white60, fontSize: 11.5),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: widget.audioOptions.map((a) {
                    final selected = widget.currentAudioId == a.id;
                    return _darkChip(
                      label: a.audioLabel,
                      selected: selected,
                      onTap: () => widget.onAudioChanged?.call(a.id),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
              ],

              // Aspect Ratio selector
              const Text(
                '画面比例',
                style: TextStyle(color: Colors.white60, fontSize: 11.5),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _darkChip(
                    label: '自适应',
                    selected: _aspectMode == _AspectMode.auto,
                    onTap: () => _setAspectMode(_AspectMode.auto),
                  ),
                  _darkChip(
                    label: '16:9',
                    selected: _aspectMode == _AspectMode.r16x9,
                    onTap: () => _setAspectMode(_AspectMode.r16x9),
                  ),
                  _darkChip(
                    label: '4:3',
                    selected: _aspectMode == _AspectMode.r4x3,
                    onTap: () => _setAspectMode(_AspectMode.r4x3),
                  ),
                  _darkChip(
                    label: '铺满',
                    selected: _aspectMode == _AspectMode.cover,
                    onTap: () => _setAspectMode(_AspectMode.cover),
                  ),
                ],
              ),

              // A-B Loop controls
              if (!widget.isLive) ...[
                const SizedBox(height: 10),
                const Text(
                  'A-B 区间循环',
                  style: TextStyle(color: Colors.white60, fontSize: 11.5),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _darkChip(
                      label: _abPointA != null
                          ? 'A: ${FormatUtils.formatDurationObj(_abPointA!)}'
                          : '设 A 点',
                      selected: _abPointA != null,
                      onTap: () {
                        final cur = _position.value;
                        setState(() {
                          _abPointA = cur;
                          if (_abPointB != null && _abPointB! <= cur) {
                            _abPointB = null;
                          }
                        });
                        _showHud(
                          '已设置 A 点：${FormatUtils.formatDurationObj(cur)}',
                        );
                      },
                    ),
                    _darkChip(
                      label: _abPointB != null
                          ? 'B: ${FormatUtils.formatDurationObj(_abPointB!)}'
                          : '设 B 点',
                      selected: _abPointB != null,
                      onTap: () {
                        final cur = _position.value;
                        if (_abPointA == null) {
                          _showHud('请先设置 A 点');
                          return;
                        }
                        if (cur <= _abPointA!) {
                          _showHud('B 点时间需晚于 A 点');
                          return;
                        }
                        if (_sleepTimer.atEnd) _sleepTimer.cancel();
                        setState(() => _abPointB = cur);
                        _showHud(
                          'A-B 循环已开启 (${FormatUtils.formatDurationObj(_abPointA!)} - ${FormatUtils.formatDurationObj(cur)})',
                        );
                      },
                    ),
                    if (_abPointA != null || _abPointB != null)
                      _darkChip(
                        label: '清除',
                        selected: false,
                        onTap: () {
                          setState(() {
                            _abPointA = null;
                            _abPointB = null;
                          });
                          _showHud('已清除 A-B 循环');
                        },
                      ),
                  ],
                ),
              ],

              const SizedBox(height: 10),
              const Divider(color: Colors.white12, height: 1),
              const SizedBox(height: 6),

              if (widget.onToggleLightsOff != null)
                _toggleRow(
                  '关灯模式',
                  widget.lightsOff,
                  (_) => widget.onToggleLightsOff?.call(),
                ),
              _toggleRow(
                '音量均衡',
                loudness,
                (v) => _toggleLoudnessNorm(v),
              ),
              _toggleRow('镜像翻转', _mirrored, (_) => _toggleMirror()),
              if (!widget.isLive) ...[
                _toggleRow(
                  '洗脑循环（单集循环）',
                  _singleLoop,
                  (_) => _toggleSingleLoop(),
                ),
                _toggleRow(
                  '播完自动连播下一P',
                  autoNext,
                  (v) => AppState.instance.setAutoNextPart(v),
                ),
                if (widget.onToggleSkipOpEd != null)
                  _toggleRow(
                    '跳过片头片尾',
                    widget.skipOpEdEnabled,
                    (v) => widget.onToggleSkipOpEd?.call(v),
                  ),
                _toggleRow(
                  '高能进度条',
                  dmCfg.showHighEnergyBar,
                  (v) => AppState.instance.updateDanmakuSettings(
                    dmCfg.copyWith(showHighEnergyBar: v),
                  ),
                ),
                _toggleRow(
                  '底边进度条',
                  dmCfg.showMiniProgressBar,
                  (v) => AppState.instance.updateDanmakuSettings(
                    dmCfg.copyWith(showMiniProgressBar: v),
                  ),
                ),
              ],
              _toggleRow('窗口置顶小窗', _alwaysOnTop, (_) => _toggleAlwaysOnTop()),
              _toggleRow(
                '视频统计信息',
                _showStatsOverlay,
                (_) => _toggleStatsOverlay(),
              ),
              const SizedBox(height: 6),
              const Divider(color: Colors.white12, height: 1),
              const SizedBox(height: 6),
              InkWell(
                onTap: () {
                  setState(() => _activePopover = _PlayerPopover.none);
                  _showShortcutsDialog();
                },
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                  child: Row(
                    children: [
                      Icon(
                        Icons.keyboard_rounded,
                        size: 16,
                        color: Colors.white70,
                      ),
                      SizedBox(width: 8),
                      Text(
                        '快捷键说明 (?)',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Spacer(),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: Colors.white54,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSubtitlePanel(double maxHeight, double width) {
    final secondaryCandidates = _activeSubtitleTrack == null
        ? const <SubtitleTrackInfo>[]
        : widget.subtitleTracks
            .where((t) => t.subtitleUrl != _activeSubtitleTrack!.subtitleUrl)
            .toList();

    return _ScrollablePopoverShell(
      width: width,
      maxHeight: maxHeight,
      title: '官方 / AI 字幕 (C)',
      onClose: () => setState(() => _activePopover = _PlayerPopover.none),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                '主字幕轨道',
                style: BiliTheme.textStyle(
                  color: Colors.white60,
                  fontSize: 11,
                ),
              ),
              if (_loadingSubtitle) ...[
                const SizedBox(width: 6),
                Text(
                  '加载中...',
                  style: BiliTheme.textStyle(
                    color: BiliTheme.biliPink,
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          _subtitleRow(
            label: '关闭字幕',
            selected: _activeSubtitleTrack == null,
            onTap: () {
              _selectSubtitleTrack(null);
            },
          ),
          ...widget.subtitleTracks.map(
            (t) => _subtitleRow(
              label: t.lanDoc,
              selected: _activeSubtitleTrack?.subtitleUrl == t.subtitleUrl,
              onTap: () => _selectSubtitleTrack(t),
            ),
          ),
          if (secondaryCandidates.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Divider(color: Colors.white12, height: 1),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '双语副字幕',
                  style: BiliTheme.textStyle(
                    color: Colors.white60,
                    fontSize: 11,
                  ),
                ),
                if (_loadingSecondarySubtitle) ...[
                  const SizedBox(width: 6),
                  Text(
                    '加载中...',
                    style: BiliTheme.textStyle(
                      color: BiliTheme.biliPink,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            _subtitleRow(
              label: '关闭副字幕',
              selected: _secondarySubtitleTrack == null,
              onTap: () => _selectSecondarySubtitleTrack(null),
            ),
            ...secondaryCandidates.map(
              (t) => _subtitleRow(
                label: t.lanDoc,
                selected: _secondarySubtitleTrack?.subtitleUrl == t.subtitleUrl,
                onTap: () => _selectSecondarySubtitleTrack(t),
              ),
            ),
          ],
          const SizedBox(height: 8),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 8),
          const Text(
            '字幕样式',
            style: TextStyle(color: Colors.white60, fontSize: 11),
          ),
          const SizedBox(height: 4),
          _sliderRow(
            '字幕字号',
            '${_subFontSize.round()}px',
            _subFontSize,
            14.0,
            28.0,
            (v) {
              setState(() => _subFontSize = v);
              AppState.instance.setSubtitleStyle(fontSize: v);
            },
          ),
          _sliderRow(
            '背景透明',
            '${(_subBgOpacity * 100).round()}%',
            _subBgOpacity,
            0.0,
            0.9,
            (v) {
              setState(() => _subBgOpacity = v);
              AppState.instance.setSubtitleStyle(bgOpacity: v);
            },
          ),
          _sliderRow(
            '底部边距',
            '${_subBottomMargin.round()}px',
            _subBottomMargin,
            16.0,
            96.0,
            (v) {
              setState(() => _subBottomMargin = v);
              AppState.instance.setSubtitleStyle(bottomMargin: v);
            },
          ),
        ],
      ),
    );
  }

  Widget _subtitleRow({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? BiliTheme.biliPink.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? BiliTheme.biliPink : Colors.white,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_rounded,
                size: 16,
                color: BiliTheme.biliPink,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildChaptersPanel(double maxHeight, double width) {
    return _ScrollablePopoverShell(
      width: width,
      maxHeight: maxHeight,
      title: '视频章节 (${widget.chapters.length})',
      onClose: () => setState(() => _activePopover = _PlayerPopover.none),
      child: ValueListenableBuilder<Duration>(
        valueListenable: _position,
        builder: (context, pos, _) {
          final curSec = pos.inSeconds;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(widget.chapters.length, (idx) {
              final ch = widget.chapters[idx];
              final active =
                  curSec >= ch.fromSec && (ch.toSec <= 0 || curSec < ch.toSec);
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  onTap: () {
                    _dismissPostRoll();
                    _player.seek(Duration(seconds: ch.fromSec));
                    setState(() => _activePopover = _PlayerPopover.none);
                    _showHud('跳转章节：${ch.content}');
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: active
                          ? BiliTheme.biliPink.withValues(alpha: 0.16)
                          : Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(8),
                      border: active
                          ? Border.all(
                              color: BiliTheme.biliPink.withValues(alpha: 0.6),
                            )
                          : null,
                    ),
                    child: Row(
                      children: [
                        if (ch.imgUrl.isNotEmpty) ...[
                          BiliImage(
                            url: ch.imgUrl,
                            width: 68,
                            height: 40,
                            borderRadius: BorderRadius.circular(6),
                            thumbType: BiliThumbType.smallThumb,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ch.content,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: active
                                      ? BiliTheme.biliPink
                                      : Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: active
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                FormatUtils.formatDurationObj(
                                  Duration(seconds: ch.fromSec),
                                ),
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 11,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }

  Widget _buildDanmakuSettingsPanel(double maxHeight, double width) {
    final loadedTotal =
        widget.danmakuCount > 0 ? widget.danmakuCount : widget.danmakus.length;

    return ValueListenableBuilder<DanmakuSettings>(
      valueListenable: AppState.instance.danmakuNotifier,
      builder: (context, cfg, _) {
        final densityVal = cfg.densityLevel.clamp(0, 10);
        return _ScrollablePopoverShell(
          width: width,
          maxHeight: maxHeight,
          title: '弹幕设置',
          headerTrailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (loadedTotal > 0) ...[
                Text(
                  '${FormatUtils.formatCount(loadedTotal)}条',
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 8),
              ],
              InkWell(
                onTap: () {
                  AppState.instance.updateDanmakuSettings(
                    DanmakuSettings.defaults.copyWith(
                      blockedKeywords: cfg.blockedKeywords,
                      blockedMidHashes: cfg.blockedMidHashes,
                      enableRegexBlock: cfg.enableRegexBlock,
                    ),
                  );
                  _showHud('已恢复默认设置，保留屏蔽列表');
                },
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text(
                    '恢复默认',
                    style: TextStyle(
                      color: BiliTheme.biliBlue,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          onClose: () => setState(() => _activePopover = _PlayerPopover.none),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              DanmakuStylePreview(
                settings: cfg,
                playerWidth: _lastPlayerWidth,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const SizedBox(
                    width: 66,
                    child: Text('弹幕字体', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                  ),
                  Expanded(
                    child: Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final font in DanmakuFont.values)
                        _darkChip(
                          label: font.label,
                          selected: cfg.font == font,
                          onTap: () => AppState.instance.updateDanmakuSettings(
                            cfg.copyWith(font: font),
                          ),
                        ),
                    ]),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Core Appearance Sliders
              _sliderRow(
                '不透明度',
                '${(cfg.opacity * 100).round()}%',
                cfg.opacity,
                0.2,
                1.0,
                divisions: 40,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(opacity: v)),
              ),
              _sliderRow(
                '字号缩放',
                '${(cfg.fontSizeScale * 100).round()}%',
                cfg.fontSizeScale,
                0.65,
                1.5,
                divisions: 34,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(fontSizeScale: v)),
              ),
              // Stroke Style (0 = 描边, 1 = 投影, 2 = 45°描边)
              const SizedBox(height: 6),
              Row(
                children: [
                  const SizedBox(
                    width: 66,
                    child: Text(
                      '描边类型',
                      style: TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                  ),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _darkChip(
                          label: '描边',
                          selected: cfg.strokeStyle == 0,
                          onTap: () => AppState.instance.updateDanmakuSettings(
                            cfg.copyWith(strokeStyle: 0),
                          ),
                        ),
                        _darkChip(
                          label: '投影',
                          selected: cfg.strokeStyle == 1,
                          onTap: () => AppState.instance.updateDanmakuSettings(
                            cfg.copyWith(strokeStyle: 1),
                          ),
                        ),
                        _darkChip(
                          label: '45°描边',
                          selected: cfg.strokeStyle == 2,
                          onTap: () => AppState.instance.updateDanmakuSettings(
                            cfg.copyWith(strokeStyle: 2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // Pro Danmaku Toggles
              _toggleRow(
                '加粗字体',
                cfg.boldFont,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(boldFont: v)),
              ),
              _toggleRow(
                '跟随屏幕缩放',
                cfg.followScreenScale,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(followScreenScale: v)),
              ),
              _sliderRow(
                '显示区域',
                '${(cfg.displayArea * 100).round()}%',
                cfg.displayArea,
                0.25,
                1.0,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(displayArea: v)),
              ),
              _sliderRow(
                '弹幕速度',
                '${(15 - cfg.speed).round()}档',
                15 - cfg.speed,
                2.0,
                11.0,
                divisions: 9,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(speed: 15 - v)),
              ),
              const SizedBox(height: 8),

              const Divider(color: Colors.white12, height: 24),
              // Type & Shield Chips
              const Text(
                '显示与屏蔽',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _darkChip(
                    label: '滚动',
                    selected: cfg.showScroll,
                    onTap: () => AppState.instance.updateDanmakuSettings(
                      cfg.copyWith(showScroll: !cfg.showScroll),
                    ),
                  ),
                  _darkChip(
                    label: '顶部',
                    selected: cfg.showTop,
                    onTap: () => AppState.instance.updateDanmakuSettings(
                      cfg.copyWith(showTop: !cfg.showTop),
                    ),
                  ),
                  _darkChip(
                    label: '底部',
                    selected: cfg.showBottom,
                    onTap: () => AppState.instance.updateDanmakuSettings(
                      cfg.copyWith(showBottom: !cfg.showBottom),
                    ),
                  ),
                  _darkChip(
                    label: '屏蔽高级',
                    selected: cfg.blockAdvanced,
                    onTap: () => AppState.instance.updateDanmakuSettings(
                      cfg.copyWith(blockAdvanced: !cfg.blockAdvanced),
                    ),
                  ),
                  _darkChip(
                    label: '屏蔽彩色',
                    selected: cfg.blockColorful,
                    onTap: () => AppState.instance.updateDanmakuSettings(
                      cfg.copyWith(blockColorful: !cfg.blockColorful),
                    ),
                  ),
                  _darkChip(
                    label: '防挡字幕',
                    selected: cfg.preventSubtitleOverlap,
                    onTap: () => AppState.instance.updateDanmakuSettings(
                      cfg.copyWith(
                        preventSubtitleOverlap: !cfg.preventSubtitleOverlap,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Real 0..10 Smart Cloud Shield (云屏蔽)
              _sliderRow(
                '云屏蔽',
                densityVal == 0 ? '关闭' : '$densityVal级',
                densityVal.toDouble(),
                0.0,
                10.0,
                divisions: 10,
                (v) => AppState.instance.updateDanmakuSettings(
                  cfg.copyWith(densityLevel: v.round()),
                ),
              ),

              _toggleRow(
                '合并重复弹幕',
                cfg.mergeDuplicate,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(mergeDuplicate: v)),
              ),
              _toggleRow(
                '屏蔽游客弹幕',
                cfg.blockGuest,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(blockGuest: v)),
              ),
              _toggleRow(
                '正则屏蔽',
                cfg.enableRegexBlock,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(enableRegexBlock: v)),
              ),
              const SizedBox(height: 4),

              // Keyword / Regex Blocking Input
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 34,
                      child: TextField(
                        controller: _blockKeywordInput,
                        focusNode: _blockKeywordFocusNode,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                        onSubmitted: (_) => _addBlockKeyword(cfg),
                        decoration: InputDecoration(
                          hintText: cfg.enableRegexBlock
                              ? '添加屏蔽词 / 正则表达式...'
                              : '添加屏蔽关键词...',
                          hintStyle: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12.5,
                          ),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  BiliPressScale(
                    child: FilledButton(
                      onPressed: () => _addBlockKeyword(cfg),
                      style: FilledButton.styleFrom(
                        backgroundColor: BiliTheme.biliPink,
                        minimumSize: const Size(48, 30),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        textStyle: BiliTheme.textStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('屏蔽'),
                    ),
                  ),
                ],
              ),

              // ALL Blocked Keywords (no truncation!)
              if (cfg.blockedKeywords.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      '已屏蔽关键词 (${cfg.blockedKeywords.length})',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Spacer(),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => AppState.instance.updateDanmakuSettings(
                          cfg.copyWith(blockedKeywords: const []),
                        ),
                        child: const Text(
                          '清空',
                          style: TextStyle(
                            color: BiliTheme.biliBlue,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: cfg.blockedKeywords.map((kw) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              kw,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                final next =
                                    List<String>.from(cfg.blockedKeywords)
                                      ..remove(kw);
                                AppState.instance.updateDanmakuSettings(
                                  cfg.copyWith(blockedKeywords: next),
                                );
                              },
                              child: const Icon(
                                Icons.close,
                                size: 12,
                                color: Colors.white54,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],

              // Blocked Sender Hashes (`已屏蔽发送者 N 人` + `清空`)
              if (cfg.blockedMidHashes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '已屏蔽发送者 ${cfg.blockedMidHashes.length} 人',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const Spacer(),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            AppState.instance.updateDanmakuSettings(
                              cfg.copyWith(blockedMidHashes: const []),
                            );
                            _showHud('已清空屏蔽发送者列表');
                          },
                          child: const Text(
                            '清空',
                            style: TextStyle(
                              color: BiliTheme.biliPink,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  void _addBlockKeyword(DanmakuSettings cfg) {
    final kw = _blockKeywordInput.text.trim();
    if (kw.isEmpty) return;
    if (cfg.enableRegexBlock) {
      try {
        RegExp(kw, caseSensitive: false);
      } on FormatException {
        _showHud('正则表达式有误，请检查后再试');
        return;
      }
    }
    _blockKeywordInput.clear();
    if (cfg.blockedKeywords.contains(kw)) return;
    AppState.instance.updateDanmakuSettings(
      cfg.copyWith(blockedKeywords: [...cfg.blockedKeywords, kw]),
    );
  }

  Widget _darkChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
          curve: BiliMotion.easeOutExpo,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? BiliTheme.biliPink.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? BiliTheme.biliPink : Colors.white12,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? BiliTheme.biliPink : Colors.white70,
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }

  Widget _toggleRow(
    String label,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12.5),
            ),
          ),
          Transform.scale(
            scale: 0.78,
            child: Switch(
              value: value,
              activeThumbColor: BiliTheme.biliPink,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sliderRow(
    String label,
    String valueText,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    int? divisions,
  }) {
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          SizedBox(
            width: 66,
            child: Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12.5),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.8,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 5.5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                activeTrackColor: BiliTheme.biliPink,
                inactiveTrackColor: Colors.white24,
                thumbColor: Colors.white,
              ),
              child: Slider(
                value: value.clamp(min, max),
                min: min,
                max: max,
                divisions: divisions,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              valueText,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Self-owning scrollable list inside the Keyboard Shortcuts dialog.
class _ShortcutsListView extends StatefulWidget {
  final List<(String, String)> shortcuts;

  const _ShortcutsListView({required this.shortcuts});

  @override
  State<_ShortcutsListView> createState() => _ShortcutsListViewState();
}

class _ShortcutsListViewState extends State<_ShortcutsListView> {
  final ScrollController _ctrl = BiliScrollController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scrollbar(
      controller: _ctrl,
      child: ListView.separated(
        controller: _ctrl,
        shrinkWrap: true,
        itemCount: widget.shortcuts.length,
        separatorBuilder: (_, _) => Divider(
          height: 1,
          color: isDark ? Colors.white10 : Colors.black12,
        ),
        itemBuilder: (context, idx) {
          final (keyLabel, desc) = widget.shortcuts[idx];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 74),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : const Color(0xFFF1F2F3),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isDark ? Colors.white12 : const Color(0xFFE3E5E7),
                    ),
                  ),
                  child: Text(
                    keyLabel,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    desc,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Circular progress ring painter used by Post-Roll countdown & Triple-Charge HUD.
class _CircleProgressPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  const _CircleProgressPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
    if (progress > 0.001) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CircleProgressPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}

/// Dedicated self-owning scrollable popover container so every lazy player popover
/// owns and disposes its own [ScrollController] + [Scrollbar] with bounded maxHeight.
class _ScrollablePopoverShell extends StatefulWidget {
  final double width;
  final double maxHeight;
  final String title;
  final Widget? headerTrailing;
  final VoidCallback onClose;
  final Widget child;

  const _ScrollablePopoverShell({
    required this.width,
    required this.maxHeight,
    required this.title,
    this.headerTrailing,
    required this.onClose,
    required this.child,
  });

  @override
  State<_ScrollablePopoverShell> createState() =>
      _ScrollablePopoverShellState();
}

class _ScrollablePopoverShellState extends State<_ScrollablePopoverShell> {
  final ScrollController _scrollCtrl = BiliScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: Material(
        color: const Color(0xF018191C),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        elevation: 8,
        shadowColor: const Color(0x70000000),
        child: Container(
          width: widget.width,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      widget.title,
                      style: BiliTheme.textStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (widget.headerTrailing != null) ...[
                    widget.headerTrailing!,
                    const SizedBox(width: 6),
                  ],
                  IconButton(
                    tooltip: '关闭面板',
                    icon: const Icon(Icons.close,
                        color: Colors.white70, size: 15),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: widget.onClose,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: Scrollbar(
                  controller: _scrollCtrl,
                  thumbVisibility: false,
                  child: SingleChildScrollView(
                    controller: _scrollCtrl,
                    child: widget.child,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Persistent 2.5px bottom mini progress bar shown flush at the bottom edge when controls hide.
class _MiniProgressPainter extends CustomPainter {
  final double playedFrac;
  final double bufferedFrac;
  final Color accentColor;

  _MiniProgressPainter({
    required this.playedFrac,
    required this.bufferedFrac,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Colors.white.withValues(alpha: 0.16),
    );
    if (bufferedFrac > 0) {
      canvas.drawRect(
        Rect.fromLTWH(
          0,
          0,
          (size.width * bufferedFrac).clamp(0.0, size.width),
          size.height,
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.34),
      );
    }
    if (playedFrac > 0) {
      canvas.drawRect(
        Rect.fromLTWH(
          0,
          0,
          (size.width * playedFrac).clamp(0.0, size.width),
          size.height,
        ),
        Paint()..color = accentColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MiniProgressPainter old) =>
      old.playedFrac != playedFrac ||
      old.bufferedFrac != bufferedFrac ||
      old.accentColor != accentColor;
}
