import 'dart:async';
import 'dart:io';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';
import '../../core/api/video_api.dart';
import '../../core/constants/bili_constants.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_icons.dart';
import 'bili_progress_bar.dart';
import 'danmaku_overlay.dart';

enum _PlayerPopover { none, danmaku, settings, subtitle, chapters }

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
  final VideoShotData? videoShot;
  final List<VideoChapterPoint> chapters;
  final List<SubtitleTrackInfo> subtitleTracks;
  final String onlineTotal;
  final int resumeTimeMs;
  final String? shareUrl;
  final bool hasPrevEpisode;
  final bool hasNextEpisode;
  final VoidCallback? onPrevEpisode;
  final VoidCallback? onNextEpisode;
  final ValueChanged<Duration>? onPositionTick;
  final VoidCallback? onVideoCompleted;
  final bool isWidescreen;
  final ValueChanged<bool>? onToggleWidescreen;
  final bool isWebFullscreen;
  final ValueChanged<bool>? onToggleWebFullscreen;
  final bool isFullscreen;
  final ValueChanged<bool>? onToggleFullscreen;

  const BiliVideoPlayer({
    super.key,
    this.mediaKey,
    required this.title,
    this.videoUrl,
    this.videoBackupUrls = const [],
    this.audioUrl,
    this.audioBackupUrls = const [],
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
    this.videoShot,
    this.chapters = const [],
    this.subtitleTracks = const [],
    this.onlineTotal = '',
    this.resumeTimeMs = 0,
    this.shareUrl,
    this.hasPrevEpisode = false,
    this.hasNextEpisode = false,
    this.onPrevEpisode,
    this.onNextEpisode,
    this.onPositionTick,
    this.onVideoCompleted,
    this.isWidescreen = false,
    this.onToggleWidescreen,
    this.isWebFullscreen = false,
    this.onToggleWebFullscreen,
    this.isFullscreen = false,
    this.onToggleFullscreen,
  });

  @override
  State<BiliVideoPlayer> createState() => BiliVideoPlayerState();
}

class BiliVideoPlayerState extends State<BiliVideoPlayer> {
  late final Player _player;
  late final VideoController _videoController;
  final FocusNode _focusNode = FocusNode();
  final TextEditingController _blockKeywordInput = TextEditingController();

  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> _duration = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> _buffered = ValueNotifier(Duration.zero);
  final ValueNotifier<bool> _playing = ValueNotifier(false);
  final ValueNotifier<bool> _buffering = ValueNotifier(false);

  double _volume = 85;
  double _lastNonZeroVolume = 85;
  double _speed = 1.0;

  // Hold-to-fast-forward (Mobile long-press + Web hold Right Arrow)
  bool _fastForwardActive = false;
  double _fastForwardRate = 2.0;
  DateTime? _rightArrowDownAt;

  // Pro Player Modes & Options
  _PlayerPopover _activePopover = _PlayerPopover.none;
  _AspectMode _aspectMode = _AspectMode.auto;
  bool _mirrored = false;
  bool _singleLoop = false;
  bool _alwaysOnTop = false;
  bool _showStatsOverlay = false;

  // Subtitles state
  SubtitleTrackInfo? _activeSubtitleTrack;
  List<SubtitleCue> _subtitleCues = const [];
  bool _loadingSubtitle = false;
  final Map<String, List<SubtitleCue>> _subtitleCache = {};

  // Resume playback toast
  bool _resumeDismissed = false;
  Timer? _resumeHideTimer;

  // Controls visibility & HUD
  bool _showControls = true;
  bool _scrubbing = false;
  String? _hudMessage;
  Timer? _hideControlsTimer;
  Timer? _hudTimer;
  Timer? _statsTimer;

  // Stream loading & CDN failover state
  String? _loadedKey;
  int _videoMirrorIndex = 0;
  String? _internalError;

  final List<StreamSubscription> _subs = [];

  Duration get currentPosition => _position.value;

  void seekTo(Duration target) {
    if (widget.isLive) return;
    _player.seek(target);
    _revealControls();
  }

  @override
  void initState() {
    super.initState();
    _player = Player(
      configuration: const PlayerConfiguration(
        bufferSize: 64 * 1024 * 1024,
      ),
    );
    _videoController = VideoController(_player);

    _subs.add(_player.stream.position.listen((d) {
      if (!_scrubbing) _position.value = d;
      widget.onPositionTick?.call(d);
    }));
    _subs.add(_player.stream.duration.listen((d) => _duration.value = d));
    _subs.add(_player.stream.buffer.listen((d) => _buffered.value = d));
    _subs.add(_player.stream.playing.listen((p) {
      _playing.value = p;
      if (mounted) _scheduleHideControls();
    }));
    _subs.add(_player.stream.buffering.listen((b) => _buffering.value = b));
    _subs.add(_player.stream.completed.listen((done) {
      if (done && !widget.isLive && !_singleLoop) {
        widget.onVideoCompleted?.call();
      }
    }));
    _subs.add(_player.stream.error.listen(_onPlayerStreamError));

    _player.setVolume(_volume);
    _openIfNeeded();
    _scheduleHideControls();
    _armResumePromptIfNeeded();
  }

  @override
  void didUpdateWidget(covariant BiliVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);

    final mediaChanged = widget.mediaKey != null &&
        oldWidget.mediaKey != null &&
        widget.mediaKey != oldWidget.mediaKey;

    if (mediaChanged) {
      _videoMirrorIndex = 0;
      _internalError = null;
      _resumeDismissed = false;
      _activeSubtitleTrack = null;
      _subtitleCues = const [];
      _position.value = Duration.zero;
      _duration.value = Duration.zero;
      _buffered.value = Duration.zero;
      _armResumePromptIfNeeded();
    } else if (oldWidget.resumeTimeMs != widget.resumeTimeMs &&
        widget.resumeTimeMs > 5000) {
      _resumeDismissed = false;
      _armResumePromptIfNeeded();
    }

    if (oldWidget.videoUrl != widget.videoUrl ||
        oldWidget.audioUrl != widget.audioUrl) {
      _videoMirrorIndex = 0;
      _internalError = null;
      final sameMedia = !mediaChanged &&
          (widget.mediaKey == null || oldWidget.mediaKey == widget.mediaKey) &&
          oldWidget.videoUrl != null;
      _openIfNeeded(preservePosition: sameMedia);
    }
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    _hudTimer?.cancel();
    _resumeHideTimer?.cancel();
    _statsTimer?.cancel();
    if (_alwaysOnTop) {
      try {
        WindowManager.instance.getCurrent()?.isAlwaysOnTop = false;
      } catch (_) {}
    }
    for (final s in _subs) {
      s.cancel();
    }
    _position.dispose();
    _duration.dispose();
    _buffered.dispose();
    _playing.dispose();
    _buffering.dispose();
    _focusNode.dispose();
    _blockKeywordInput.dispose();
    _player.dispose();
    super.dispose();
  }

  void _armResumePromptIfNeeded() {
    _resumeHideTimer?.cancel();
    if (widget.resumeTimeMs > 5000 && !widget.isLive) {
      _resumeHideTimer = Timer(const Duration(seconds: 10), () {
        if (mounted) setState(() => _resumeDismissed = true);
      });
    }
  }

  List<String> get _allVideoUrls => [
        if (widget.videoUrl != null && widget.videoUrl!.isNotEmpty)
          widget.videoUrl!,
        ...widget.videoBackupUrls.where((u) => u.isNotEmpty),
      ];

  Future<void> _onPlayerStreamError(String err) async {
    if (!mounted || err.trim().isEmpty) return;
    // Ignore benign cancellation noise when switching streams
    final lower = err.toLowerCase();
    if (lower.contains('loading failed') ||
        lower.contains('failed to open') ||
        lower.contains('http') ||
        lower.contains('403') ||
        lower.contains('404')) {
      final urls = _allVideoUrls;
      if (_videoMirrorIndex + 1 < urls.length) {
        _videoMirrorIndex++;
        _showHud('线路异常，正在切换备用线路 #${_videoMirrorIndex + 1}...');
        await _openMirrorUrl(
          urls[_videoMirrorIndex],
          preservePosition: _position.value > const Duration(seconds: 2),
        );
      } else {
        setState(() => _internalError = '视频流播放异常，请点击重试或切换画质');
      }
    }
  }

  Future<void> _openIfNeeded({bool preservePosition = false}) async {
    final vUrl = widget.videoUrl;
    if (vUrl == null || vUrl.isEmpty) return;
    final key = '${widget.mediaKey ?? ''}|$vUrl|${widget.audioUrl ?? ''}';
    if (key == _loadedKey) return;
    _loadedKey = key;
    await _openMirrorUrl(vUrl, preservePosition: preservePosition);
  }

  Future<void> _openMirrorUrl(
    String vUrl, {
    bool preservePosition = false,
  }) async {
    final resumePos =
        preservePosition && !widget.isLive ? _position.value : Duration.zero;
    final audioUrl = widget.audioUrl ?? '';

    try {
      if (_player.platform is NativePlayer) {
        final native = _player.platform as NativePlayer;
        await native.setProperty('hwdec', 'auto-safe');
        await native.setProperty('demuxer-max-bytes', '48MiB');
        await native.setProperty('demuxer-max-back-bytes', '16MiB');
        await native.setProperty('referrer', BiliConstants.referer);
        await native.setProperty('user-agent', BiliConstants.userAgent);
        await native.setProperty('audio-files', audioUrl);
        await _applyAspectProperty(native);
      }

      await _player.open(
        Media(
          vUrl,
          httpHeaders: BiliConstants.mediaHeaders,
          start: resumePos > const Duration(seconds: 2) ? resumePos : null,
        ),
        play: true,
      );
      await _player.setRate(_fastForwardActive ? _fastForwardRate : _speed);
      await _player.setVolume(_volume);
      await _player.setPlaylistMode(
        _singleLoop ? PlaylistMode.single : PlaylistMode.none,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _internalError = '播放器打开流失败：$e');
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

  Future<void> _setAspectMode(_AspectMode mode) async {
    setState(() => _aspectMode = mode);
    if (_player.platform is NativePlayer) {
      await _applyAspectProperty(_player.platform as NativePlayer);
    }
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
    final next = !_singleLoop;
    setState(() => _singleLoop = next);
    await _player.setPlaylistMode(
      next ? PlaylistMode.single : PlaylistMode.none,
    );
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
      _statsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && _showStatsOverlay) setState(() {});
      });
    }
  }

  Future<void> _captureScreenshot() async {
    try {
      final bytes = await _player.screenshot(format: 'image/png');
      if (bytes == null || bytes.isEmpty) {
        _showHud('截图失败：尚未解码出画面帧');
        return;
      }
      Directory? targetDir;
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        targetDir = Directory(
          '$userProfile${Platform.pathSeparator}Pictures${Platform.pathSeparator}BiliBili_Screenshots',
        );
      } else {
        final tmp = await getTemporaryDirectory();
        targetDir = Directory('${tmp.path}${Platform.pathSeparator}BiliBili_Screenshots');
      }
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }
      final now = DateTime.now();
      final stamp =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
          '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
      final file = File('${targetDir.path}${Platform.pathSeparator}bili_$stamp.png');
      await file.writeAsBytes(bytes, flush: true);
      _showHud('截图已保存：bili_$stamp.png');
    } catch (e) {
      _showHud('截图失败：$e');
    }
  }

  Future<void> _selectSubtitleTrack(SubtitleTrackInfo? track) async {
    if (track == null) {
      setState(() {
        _activeSubtitleTrack = null;
        _subtitleCues = const [];
        _loadingSubtitle = false;
      });
      _showHud('字幕已关闭');
      return;
    }

    final cached = _subtitleCache[track.subtitleUrl];
    if (cached != null) {
      setState(() {
        _activeSubtitleTrack = track;
        _subtitleCues = cached;
        _loadingSubtitle = false;
      });
      _showHud('已切换字幕：${track.lanDoc}');
      return;
    }

    setState(() {
      _activeSubtitleTrack = track;
      _loadingSubtitle = true;
    });
    final cues = await VideoApi.fetchSubtitleCues(track.subtitleUrl);
    if (!mounted) return;
    _subtitleCache[track.subtitleUrl] = cues;
    setState(() {
      _subtitleCues = cues;
      _loadingSubtitle = false;
    });
    _showHud(cues.isEmpty ? '字幕加载为空' : '已开启字幕：${track.lanDoc}');
  }

  void _toggleSubtitleShortcut() {
    if (widget.subtitleTracks.isEmpty) {
      _showHud('当前视频无官方字幕');
      return;
    }
    if (_activeSubtitleTrack != null) {
      _selectSubtitleTrack(null);
    } else {
      _selectSubtitleTrack(widget.subtitleTracks.first);
    }
  }

  String _findActiveSubtitleText(double sec) {
    if (_subtitleCues.isEmpty) return '';
    // Binary search for matching subtitle cue
    int lo = 0;
    int hi = _subtitleCues.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final cue = _subtitleCues[mid];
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

  void _startHoldFastForward(double targetRate) {
    if (widget.isLive || _fastForwardActive) return;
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
    _player.setRate(_speed);
  }

  void _showHud(String msg) {
    _hudTimer?.cancel();
    setState(() => _hudMessage = msg);
    _hudTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _hudMessage = null);
    });
  }

  void _scheduleHideControls() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 3), () {
      if (mounted &&
          _playing.value &&
          !_scrubbing &&
          _activePopover == _PlayerPopover.none) {
        setState(() => _showControls = false);
      }
    });
  }

  void _revealControls() {
    if (!_showControls) {
      setState(() => _showControls = true);
    }
    _scheduleHideControls();
  }

  void _togglePopover(_PlayerPopover target) {
    setState(() {
      _activePopover = _activePopover == target ? _PlayerPopover.none : target;
      _showControls = true;
    });
    _scheduleHideControls();
  }

  void _togglePlayPause() {
    _player.playOrPause();
    _showHud(_playing.value ? '已暂停' : '继续播放');
    _revealControls();
  }

  void _seekRelative(int seconds) {
    if (widget.isLive) return;
    final target = _position.value + Duration(seconds: seconds);
    final maxDur = _duration.value;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (maxDur > Duration.zero && target > maxDur ? maxDur : target);
    _player.seek(clamped);
    _showHud(
      '${seconds > 0 ? '+' : ''}${seconds}s (${FormatUtils.formatDurationObj(clamped)})',
    );
    _revealControls();
  }

  void _frameStep(int direction) {
    if (widget.isLive) return;
    if (_playing.value) _player.pause();
    final delta = Duration(milliseconds: direction > 0 ? 40 : -40);
    final target = _position.value + delta;
    final clamped = target < Duration.zero ? Duration.zero : target;
    _player.seek(clamped);
    _showHud(direction > 0 ? '下一帧 →' : '← 上一帧');
  }

  void _adjustVolume(double delta) {
    final next = (_volume + delta).clamp(0.0, 100.0);
    setState(() {
      _volume = next;
      if (next > 0) _lastNonZeroVolume = next;
    });
    _player.setVolume(_volume);
    _showHud('音量 ${_volume.round()}%');
  }

  void _toggleMute() {
    setState(() {
      if (_volume > 0) {
        _lastNonZeroVolume = _volume;
        _volume = 0;
      } else {
        _volume = _lastNonZeroVolume > 0 ? _lastNonZeroVolume : 80;
      }
    });
    _player.setVolume(_volume);
    _showHud(_volume == 0 ? '已静音' : '音量 ${_volume.round()}%');
  }

  void _toggleFullscreen() {
    final next = !widget.isFullscreen;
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

  Future<void> _showContextMenu(Offset globalPos) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final playing = _playing.value;
    final selected = await showMenu<String>(
      context: context,
      color: const Color(0xF01C1E22),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Colors.white12),
      ),
      position: RelativeRect.fromRect(
        Rect.fromLTWH(globalPos.dx, globalPos.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        _ctxMenuItem('play', playing ? Icons.pause_rounded : Icons.play_arrow_rounded, playing ? '暂停播放 (Space)' : '继续播放 (Space)'),
        _ctxMenuItem('mirror', Icons.flip_rounded, _mirrored ? '关闭镜像翻转' : '开启镜像翻转'),
        if (!widget.isLive)
          _ctxMenuItem('loop', Icons.repeat_one_rounded, _singleLoop ? '关闭洗脑循环' : '开启洗脑循环'),
        _ctxMenuItem('screenshot', Icons.camera_alt_outlined, '截取当前画面 (PNG)'),
        _ctxMenuItem('ontop', Icons.push_pin_outlined, _alwaysOnTop ? '取消窗口置顶' : '窗口置顶小窗'),
        _ctxMenuItem('stats', Icons.analytics_outlined, _showStatsOverlay ? '关闭视频统计信息' : '视频统计信息'),
        if (widget.shareUrl != null && widget.shareUrl!.isNotEmpty)
          _ctxMenuItem('copy', Icons.link_rounded, '复制视频链接'),
      ],
    );

    if (!mounted || selected == null) return;
    switch (selected) {
      case 'play':
        _togglePlayPause();
        break;
      case 'mirror':
        _toggleMirror();
        break;
      case 'loop':
        _toggleSingleLoop();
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
      case 'copy':
        Clipboard.setData(ClipboardData(text: widget.shareUrl!));
        _showHud('已复制视频链接');
        break;
    }
  }

  PopupMenuItem<String> _ctxMenuItem(String value, IconData icon, String label) {
    return PopupMenuItem<String>(
      value: value,
      height: 36,
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.white70),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;

    // Handle Right Arrow tap (+5s) vs hold (Web Bilibili 3.0x fast-forward!)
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
          _startHoldFastForward(3.0);
        }
        return KeyEventResult.handled;
      }
      if (event is KeyUpEvent) {
        if (_fastForwardActive) {
          _endHoldFastForward();
        } else {
          _seekRelative(5);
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
      if (event is KeyDownEvent) _togglePlayPause();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _seekRelative(-5);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _adjustVolume(5);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _adjustVolume(-5);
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
      _toggleMute();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyD && event is KeyDownEvent) {
      final cur = AppState.instance.danmakuSettings;
      AppState.instance.updateDanmakuSettings(cur.copyWith(enabled: !cur.enabled));
      _showHud(cur.enabled ? '弹幕已关闭' : '弹幕已开启');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyC && event is KeyDownEvent) {
      _toggleSubtitleShortcut();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.comma && event is KeyDownEvent) {
      _frameStep(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.period && event is KeyDownEvent) {
      _frameStep(1);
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
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final effectiveError = widget.streamError ?? _internalError;
    final hasActiveSubs = _activeSubtitleTrack != null && _subtitleCues.isNotEmpty;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Listener(
        onPointerSignal: (sig) {
          if (sig is PointerScrollEvent &&
              (widget.isFullscreen || widget.isWebFullscreen)) {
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
            final hideCursor = !_showControls &&
                playing &&
                _activePopover == _PlayerPopover.none;
            return MouseRegion(
              cursor: hideCursor
                  ? SystemMouseCursors.none
                  : SystemMouseCursors.basic,
              onHover: (_) => _revealControls(),
              onExit: (_) {
                if (playing &&
                    !_scrubbing &&
                    _activePopover == _PlayerPopover.none) {
                  setState(() => _showControls = false);
                }
              },
              child: child!,
            );
          },
          child: Container(
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Native libmpv Video Surface (supports GPU mirror flip & aspect fit)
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

                // 2. 60fps Danmaku Layer (with subtitle-safe zone + keyword/color filters)
                if (!widget.isLive)
                  ListenableBuilder(
                    listenable: AppState.instance,
                    builder: (context, _) {
                      return DanmakuOverlay(
                        danmakus: widget.danmakus,
                        positionNotifier: _position,
                        playingNotifier: _playing,
                        settings: AppState.instance.danmakuSettings,
                        controller: widget.danmakuController,
                        hasActiveSubtitles: hasActiveSubs,
                      );
                    },
                  ),

                // 3. Official CC / AI Subtitle Overlay
                if (!widget.isLive && hasActiveSubs)
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 180),
                    curve: BiliMotion.easeOut,
                    left: 36,
                    right: 36,
                    bottom: _showControls ? 86 : 24,
                    child: IgnorePointer(
                      child: ValueListenableBuilder<Duration>(
                        valueListenable: _position,
                        builder: (context, pos, _) {
                          final text =
                              _findActiveSubtitleText(pos.inMilliseconds / 1000.0);
                          if (text.isEmpty) return const SizedBox.shrink();
                          return Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.62),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                text,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  height: 1.35,
                                  fontWeight: FontWeight.w500,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black,
                                      blurRadius: 4,
                                      offset: Offset(0, 1),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),

                // 4. Click / Double-Click / Mobile Hold-2x / Right-Click Surface
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () {
                      _focusNode.requestFocus();
                      if (_activePopover != _PlayerPopover.none) {
                        setState(() => _activePopover = _PlayerPopover.none);
                      } else {
                        _togglePlayPause();
                      }
                    },
                    onDoubleTap: _toggleFullscreen,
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

                // 5. Mobile & Web Hold-to-Fast-Forward Top Indicator Pill
                if (_fastForwardActive)
                  Positioned(
                    top: 18,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: Center(
                        child: _FastForwardPill(rate: _fastForwardRate),
                      ),
                    ),
                  ),

                // 6. Stats for Nerds Translucent HUD
                if (_showStatsOverlay)
                  Positioned(
                    left: 14,
                    top: _showControls ? 58 : 14,
                    child: _buildStatsOverlay(),
                  ),

                // 7. Buffering / Stream Loading Indicator (with BiliTvLoadingIndicator)
                ValueListenableBuilder<bool>(
                  valueListenable: _buffering,
                  builder: (context, buffering, _) {
                    if (!widget.loadingStream && !buffering) {
                      return const SizedBox.shrink();
                    }
                    if (effectiveError != null) return const SizedBox.shrink();
                    return Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const BiliTvLoadingIndicator(size: 28),
                            const SizedBox(width: 10),
                            Text(
                              widget.loadingStream ? '正在解析播放流...' : '努力缓冲中...',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

                // 8. Stream Error Overlay (with Retry)
                if (effectiveError != null)
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.84),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: BiliTheme.biliPink,
                            size: 36,
                          ),
                          const SizedBox(height: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: Text(
                              effectiveError,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: () {
                              setState(() {
                                _internalError = null;
                                _videoMirrorIndex = 0;
                                _loadedKey = null;
                              });
                              if (widget.onRetry != null) {
                                widget.onRetry!();
                              } else {
                                _openIfNeeded();
                              }
                            },
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('重试加载'),
                          ),
                        ],
                      ),
                    ),
                  ),

                // 9. Center HUD Toast (Emil smooth retargetable opacity + 0.95->1.0 scale)
                IgnorePointer(
                  child: Center(
                    child: AnimatedOpacity(
                      opacity: _hudMessage != null ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 160),
                      curve: BiliMotion.easeOut,
                      child: AnimatedScale(
                        scale: _hudMessage != null ? 1.0 : 0.95,
                        duration: const Duration(milliseconds: 160),
                        curve: BiliMotion.easeOut,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.76),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _hudMessage ?? '',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // 10. Resume Playback Toast (`上次看到 MM:SS · 点击跳转`)
                if (!widget.isLive &&
                    widget.resumeTimeMs > 5000 &&
                    !_resumeDismissed)
                  Positioned(
                    left: 16,
                    bottom: _showControls ? 82 : 18,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xDD18191C),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: () => setState(() => _resumeDismissed = true),
                            child: const Icon(
                              Icons.close_rounded,
                              color: Colors.white54,
                              size: 15,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '上次看到 ${FormatUtils.formatDurationObj(Duration(milliseconds: widget.resumeTimeMs))}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 10),
                          GestureDetector(
                            onTap: () {
                              _player.seek(
                                Duration(milliseconds: widget.resumeTimeMs),
                              );
                              setState(() => _resumeDismissed = true);
                              _showHud('已跳转至上次观看进度');
                            },
                            child: const Text(
                              '点击跳转',
                              style: TextStyle(
                                color: BiliTheme.biliPink,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // 11. Top Title & Quick Status Bar
                AnimatedOpacity(
                  opacity: _showControls ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 180),
                  child: IgnorePointer(
                    ignoring: !_showControls,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: _buildTopBar(),
                    ),
                  ),
                ),

                // 12. Bottom Control Bar
                AnimatedOpacity(
                  opacity: _showControls ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 180),
                  child: IgnorePointer(
                    ignoring: !_showControls,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: _buildBottomControls(),
                    ),
                  ),
                ),

                // 13. Origin-Aware Player Popovers (Danmaku / Settings / Subtitle / Chapters)
                if (!widget.isLive)
                  Positioned(
                    right: 14,
                    bottom: 70,
                    child: BiliOriginPopover(
                      visible: _activePopover == _PlayerPopover.danmaku,
                      origin: Alignment.bottomRight,
                      child: _buildDanmakuSettingsPanel(),
                    ),
                  ),
                Positioned(
                  right: 14,
                  bottom: 70,
                  child: BiliOriginPopover(
                    visible: _activePopover == _PlayerPopover.settings,
                    origin: Alignment.bottomRight,
                    child: _buildPlayerSettingsPanel(),
                  ),
                ),
                if (!widget.isLive && widget.subtitleTracks.isNotEmpty)
                  Positioned(
                    right: 14,
                    bottom: 70,
                    child: BiliOriginPopover(
                      visible: _activePopover == _PlayerPopover.subtitle,
                      origin: Alignment.bottomRight,
                      child: _buildSubtitlePanel(),
                    ),
                  ),
                if (!widget.isLive && widget.chapters.isNotEmpty)
                  Positioned(
                    right: 14,
                    bottom: 70,
                    child: BiliOriginPopover(
                      visible: _activePopover == _PlayerPopover.chapters,
                      origin: Alignment.bottomRight,
                      child: _buildChaptersPanel(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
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
            IconButton(
              tooltip: '退出全屏 (Esc)',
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
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (widget.onlineTotal.isNotEmpty && !widget.isLive) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${widget.onlineTotal} 人正在看',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11.5,
                  fontFeatures: [FontFeature.tabularFigures()],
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
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'LIVE',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          IconButton(
            tooltip: _alwaysOnTop ? '取消窗口置顶' : '窗口置顶小窗',
            icon: Icon(
              _alwaysOnTop ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              color: _alwaysOnTop ? BiliTheme.biliPink : Colors.white70,
              size: 18,
            ),
            onPressed: _toggleAlwaysOnTop,
          ),
          IconButton(
            tooltip: '截取当前画面 (PNG)',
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

  Widget _buildBottomControls() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 6),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Color(0xE2000000)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Custom Bilibili Progress Bar (Buffered + Chapters + Videoshot Preview!)
          if (!widget.isLive)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: BiliProgressBar(
                positionNotifier: _position,
                durationNotifier: _duration,
                bufferedNotifier: _buffered,
                videoShot: widget.videoShot,
                chapters: widget.chapters,
                onSeek: (target) {
                  _player.seek(target);
                  _revealControls();
                },
                onScrubStateChanged: (scrubbing) {
                  _scrubbing = scrubbing;
                  _revealControls();
                },
              ),
            ),

          // Control Buttons Row
          Row(
            children: [
              // Prev Episode
              if (!widget.isLive && widget.hasPrevEpisode)
                IconButton(
                  tooltip: '上一P ([)',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.skip_previous_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                  onPressed: widget.onPrevEpisode,
                ),

              // Play / Pause
              ValueListenableBuilder<bool>(
                valueListenable: _playing,
                builder: (context, playing, _) {
                  return IconButton(
                    tooltip: playing ? '暂停 (Space)' : '播放 (Space)',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                    onPressed: _togglePlayPause,
                  );
                },
              ),

              // Next Episode
              if (!widget.isLive && widget.hasNextEpisode)
                IconButton(
                  tooltip: '下一P (])',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.skip_next_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                  onPressed: widget.onNextEpisode,
                ),

              // Time Display
              if (!widget.isLive)
                ValueListenableBuilder<Duration>(
                  valueListenable: _position,
                  builder: (context, pos, _) {
                    return ValueListenableBuilder<Duration>(
                      valueListenable: _duration,
                      builder: (context, dur, _) {
                        return Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Text(
                            '${FormatUtils.formatDurationObj(pos)} / ${FormatUtils.formatDurationObj(dur)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),

              const Spacer(),

              // Video Chapters button (`view_points`)
              if (!widget.isLive && widget.chapters.isNotEmpty)
                _controlTextBtn(
                  label: '章节',
                  active: _activePopover == _PlayerPopover.chapters,
                  onTap: () => _togglePopover(_PlayerPopover.chapters),
                ),

              // Subtitles button (`CC / AI`)
              if (!widget.isLive && widget.subtitleTracks.isNotEmpty)
                _controlTextBtn(
                  label: _loadingSubtitle
                      ? '加载中'
                      : (_activeSubtitleTrack != null ? '字幕·开' : '字幕'),
                  active: _activeSubtitleTrack != null ||
                      _activePopover == _PlayerPopover.subtitle,
                  onTap: () => _togglePopover(_PlayerPopover.subtitle),
                ),

              // Danmaku Toggle & Settings
              if (!widget.isLive)
                ListenableBuilder(
                  listenable: AppState.instance,
                  builder: (context, _) {
                    final dm = AppState.instance.danmakuSettings;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: dm.enabled ? '关闭弹幕 (D)' : '开启弹幕 (D)',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            dm.enabled
                                ? Icons.subtitles_rounded
                                : Icons.subtitles_off_rounded,
                            color: dm.enabled ? BiliTheme.biliPink : Colors.white70,
                            size: 20,
                          ),
                          onPressed: () {
                            AppState.instance.updateDanmakuSettings(
                              dm.copyWith(enabled: !dm.enabled),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: '弹幕设置',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.tune_rounded,
                            color: _activePopover == _PlayerPopover.danmaku
                                ? BiliTheme.biliPink
                                : Colors.white,
                            size: 19,
                          ),
                          onPressed: () => _togglePopover(_PlayerPopover.danmaku),
                        ),
                      ],
                    );
                  },
                ),

              // Quality Selector
              if (widget.qualities.isNotEmpty)
                PopupMenuButton<int>(
                  tooltip: '切换清晰度',
                  color: const Color(0xF01C1E22),
                  initialValue: widget.currentQuality,
                  onSelected: (qn) => widget.onQualityChanged?.call(qn),
                  itemBuilder: (_) => widget.qualities
                      .map(
                        (q) => PopupMenuItem<int>(
                          value: q.qn,
                          height: 36,
                          child: Row(
                            children: [
                              Text(
                                q.description,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: q.qn == widget.currentQuality
                                      ? BiliTheme.biliPink
                                      : Colors.white,
                                  fontWeight: q.qn == widget.currentQuality
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                              if (q.qn >= 112) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: BiliTheme.biliPink,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: const Text(
                                    '大会员',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                    child: Text(
                      widget.qualities
                              .where((q) => q.qn == widget.currentQuality)
                              .map((q) => q.description)
                              .firstOrNull ??
                          (BiliConstants.qualityLabels[widget.currentQuality] ??
                              '画质'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),

              // Playback Speed
              if (!widget.isLive)
                PopupMenuButton<double>(
                  tooltip: '倍速播放 (长按画面或右方向键快进)',
                  color: const Color(0xF01C1E22),
                  initialValue: _speed,
                  onSelected: (rate) {
                    setState(() => _speed = rate);
                    _player.setRate(rate);
                    _showHud('倍速 ${rate}x');
                  },
                  itemBuilder: (_) => const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0]
                      .map(
                        (r) => PopupMenuItem<double>(
                          value: r,
                          height: 34,
                          child: Text(
                            '${r}x',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: r == _speed
                                  ? BiliTheme.biliPink
                                  : Colors.white,
                              fontWeight: r == _speed
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                    child: Text(
                      _speed == 1.0 ? '倍速' : '${_speed}x',
                      style: TextStyle(
                        color: _speed == 1.0 ? Colors.white : BiliTheme.biliPink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),

              // Volume Control
              IconButton(
                tooltip: '静音 (M)',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _volume == 0
                      ? Icons.volume_off_rounded
                      : (_volume < 50
                          ? Icons.volume_down_rounded
                          : Icons.volume_up_rounded),
                  color: Colors.white,
                  size: 20,
                ),
                onPressed: _toggleMute,
              ),
              SizedBox(
                width: 68,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2.5,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4.5),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 9),
                    activeTrackColor: BiliTheme.biliPink,
                    inactiveTrackColor: Colors.white24,
                    thumbColor: Colors.white,
                  ),
                  child: Slider(
                    min: 0,
                    max: 100,
                    value: _volume,
                    onChanged: (v) {
                      setState(() {
                        _volume = v;
                        if (v > 0) _lastNonZeroVolume = v;
                      });
                      _player.setVolume(v);
                    },
                  ),
                ),
              ),

              // Pro Settings Gear (Codec, Audio, Aspect, Mirror, Loop, Screenshot, Stats)
              IconButton(
                tooltip: '播放设置（编码 / 音质 / 比例 / 镜像 / 循环）',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.settings_outlined,
                  color: _activePopover == _PlayerPopover.settings
                      ? BiliTheme.biliPink
                      : Colors.white,
                  size: 19,
                ),
                onPressed: () => _togglePopover(_PlayerPopover.settings),
              ),

              // Widescreen / Theater Mode (T)
              if (widget.onToggleWidescreen != null && !widget.isFullscreen)
                IconButton(
                  tooltip: widget.isWidescreen ? '退出宽屏 (T)' : '宽屏模式 (T)',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    widget.isWidescreen
                        ? Icons.crop_16_9_rounded
                        : Icons.width_wide_rounded,
                    color: widget.isWidescreen ? BiliTheme.biliPink : Colors.white,
                    size: 20,
                  ),
                  onPressed: _toggleWidescreen,
                ),

              // Web Fullscreen (W)
              if (widget.onToggleWebFullscreen != null && !widget.isFullscreen)
                IconButton(
                  tooltip: widget.isWebFullscreen ? '退出网页全屏 (W)' : '网页全屏 (W)',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    widget.isWebFullscreen
                        ? Icons.close_fullscreen_rounded
                        : Icons.open_in_full_rounded,
                    color:
                        widget.isWebFullscreen ? BiliTheme.biliPink : Colors.white,
                    size: 18,
                  ),
                  onPressed: _toggleWebFullscreen,
                ),

              // OS Fullscreen (F)
              IconButton(
                tooltip: widget.isFullscreen ? '退出全屏 (Esc)' : '全屏 (F)',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  widget.isFullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                onPressed: _toggleFullscreen,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _controlTextBtn({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        child: Text(
          label,
          style: TextStyle(
            color: active ? BiliTheme.biliPink : Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildStatsOverlay() {
    final st = _player.state;
    final w = st.width ?? 0;
    final h = st.height ?? 0;
    final bufAhead = ((_buffered.value - _position.value).inMilliseconds / 1000.0)
        .clamp(0.0, 999.0);
    final vBitrateMbps = (widget.activeVideoBitrate ?? 0) > 0
        ? '${((widget.activeVideoBitrate ?? 0) / 1000000.0).toStringAsFixed(2)} Mbps'
        : '--';
    final aBitrateKbps = st.audioBitrate != null && st.audioBitrate! > 0
        ? '${(st.audioBitrate! / 1000).round()} kbps'
        : '--';

    return Container(
      width: 280,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xD814161A),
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
              GestureDetector(
                onTap: _toggleStatsOverlay,
                child: const Icon(Icons.close, color: Colors.white60, size: 15),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _statLine('分辨率', w > 0 ? '${w}x$h' : '--'),
          _statLine('视频编码', widget.activeCodecDetail ?? widget.currentCodec),
          _statLine('视频码率 / 帧率', '$vBitrateMbps / ${widget.activeVideoFps ?? '--'}'),
          _statLine('音频码率', aBitrateKbps),
          _statLine('已缓冲时长', '${bufAhead.toStringAsFixed(1)} s'),
          _statLine('当前倍速', '${(_fastForwardActive ? _fastForwardRate : _speed)}x'),
          _statLine('解码内核', 'libmpv (hwdec=auto-safe)'),
          _statLine('当前线路', _videoMirrorIndex == 0 ? '主 CDN' : '备用 CDN #${_videoMirrorIndex + 1}'),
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

  Widget _buildPlayerSettingsPanel() {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final autoNext = AppState.instance.autoNextPart;
        return Container(
          width: 310,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xF018191C),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Text(
                    '播放器高级设置',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70, size: 16),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () =>
                        setState(() => _activePopover = _PlayerPopover.none),
                  ),
                ],
              ),
              const SizedBox(height: 10),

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
              const SizedBox(height: 10),
              const Divider(color: Colors.white12, height: 1),
              const SizedBox(height: 6),

              _toggleRow('镜像翻转', _mirrored, (_) => _toggleMirror()),
              if (!widget.isLive) ...[
                _toggleRow('洗脑循环（单集循环）', _singleLoop, (_) => _toggleSingleLoop()),
                _toggleRow(
                  '播完自动连播下一P',
                  autoNext,
                  (v) => AppState.instance.setAutoNextPart(v),
                ),
              ],
              _toggleRow('窗口置顶小窗', _alwaysOnTop, (_) => _toggleAlwaysOnTop()),
              _toggleRow(
                '视频统计信息',
                _showStatsOverlay,
                (_) => _toggleStatsOverlay(),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSubtitlePanel() {
    return Container(
      width: 240,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xF018191C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Text(
                '官方 / AI 字幕 (C)',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70, size: 15),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () =>
                    setState(() => _activePopover = _PlayerPopover.none),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _subtitleRow(
            label: '关闭字幕',
            selected: _activeSubtitleTrack == null,
            onTap: () {
              _selectSubtitleTrack(null);
              setState(() => _activePopover = _PlayerPopover.none);
            },
          ),
          ...widget.subtitleTracks.map(
            (t) => _subtitleRow(
              label: t.lanDoc,
              selected: _activeSubtitleTrack?.subtitleUrl == t.subtitleUrl,
              onTap: () {
                _selectSubtitleTrack(t);
                setState(() => _activePopover = _PlayerPopover.none);
              },
            ),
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
                  color: selected ? BiliTheme.biliPink : Colors.white,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (selected)
              const Icon(Icons.check_rounded, size: 16, color: BiliTheme.biliPink),
          ],
        ),
      ),
    );
  }

  Widget _buildChaptersPanel() {
    final curSec = _position.value.inSeconds;
    return Container(
      width: 300,
      constraints: const BoxConstraints(maxHeight: 340),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xF018191C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                '视频章节 (${widget.chapters.length})',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70, size: 15),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () =>
                    setState(() => _activePopover = _PlayerPopover.none),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: widget.chapters.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, idx) {
                final ch = widget.chapters[idx];
                final active = curSec >= ch.fromSec &&
                    (ch.toSec <= 0 || curSec < ch.toSec);
                return InkWell(
                  onTap: () {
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
                          ? Border.all(color: BiliTheme.biliPink.withValues(alpha: 0.6))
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
                            thumbType: BiliThumbType.cover,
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
                                  color: active ? BiliTheme.biliPink : Colors.white,
                                  fontSize: 12.5,
                                  fontWeight:
                                      active ? FontWeight.w700 : FontWeight.w500,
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
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDanmakuSettingsPanel() {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final cfg = AppState.instance.danmakuSettings;
        return Container(
          width: 316,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xF018191C),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Text(
                    '弹幕显示与屏蔽设置',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70, size: 16),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () =>
                        setState(() => _activePopover = _PlayerPopover.none),
                  ),
                ],
              ),
              const SizedBox(height: 8),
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
              const SizedBox(height: 8),
              _sliderRow(
                '不透明度',
                '${(cfg.opacity * 100).round()}%',
                cfg.opacity,
                0.2,
                1.0,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(opacity: v)),
              ),
              _sliderRow(
                '字号缩放',
                '${(cfg.fontSizeScale * 100).round()}%',
                cfg.fontSizeScale,
                0.7,
                1.5,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(fontSizeScale: v)),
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
                '${(14 - cfg.speed).round()}档',
                14 - cfg.speed,
                2.0,
                10.0,
                (v) => AppState.instance
                    .updateDanmakuSettings(cfg.copyWith(speed: 14 - v)),
              ),
              const SizedBox(height: 6),
              // Keyword blocking
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 30,
                      child: TextField(
                        controller: _blockKeywordInput,
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                        onSubmitted: (_) => _addBlockKeyword(cfg),
                        decoration: InputDecoration(
                          hintText: '添加屏蔽关键词...',
                          hintStyle: const TextStyle(
                            color: Colors.white38,
                            fontSize: 11.5,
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
                  FilledButton(
                    onPressed: () => _addBlockKeyword(cfg),
                    style: FilledButton.styleFrom(
                      backgroundColor: BiliTheme.biliPink,
                      minimumSize: const Size(48, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(fontSize: 11.5),
                    ),
                    child: const Text('屏蔽'),
                  ),
                ],
              ),
              if (cfg.blockedKeywords.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: cfg.blockedKeywords.take(8).map((kw) {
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
                          Text(
                            kw,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: () {
                              final next = List<String>.from(cfg.blockedKeywords)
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
                        ],
                      ),
                    );
                  }).toList(),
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
    return GestureDetector(
      onTap: onTap,
      child: Container(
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
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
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
    ValueChanged<double> onChanged,
  ) {
    return SizedBox(
      height: 30,
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              activeColor: BiliTheme.biliPink,
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              valueText,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mobile & Web Bilibili animated fast-forward top pill (`>>> 2.0x 倍速快进中`).
class _FastForwardPill extends StatefulWidget {
  final double rate;

  const _FastForwardPill({required this.rate});

  @override
  State<_FastForwardPill> createState() => _FastForwardPillState();
}

class _FastForwardPillState extends State<_FastForwardPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xCC18191C),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final step = (_ctrl.value * 3).floor();
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < 3; i++)
                Icon(
                  Icons.play_arrow_rounded,
                  size: 14,
                  color: i == step
                      ? BiliTheme.biliPink
                      : Colors.white.withValues(alpha: 0.45),
                ),
              const SizedBox(width: 6),
              Text(
                '${widget.rate}x 倍速快进中',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
