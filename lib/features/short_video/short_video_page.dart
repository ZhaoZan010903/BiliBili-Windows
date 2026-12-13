import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../app.dart';
import '../../core/api/feed_api.dart';
import '../../core/api/video_api.dart';
import '../../core/constants/bili_constants.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_scroll.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_comment_section.dart';
import '../../widgets/bili_icons.dart';
import '../auth/qr_login_dialog.dart';
import '../player/danmaku_overlay.dart';

class ShortVideoPage extends StatefulWidget {
  final bool isTabActive;

  const ShortVideoPage({super.key, required this.isTabActive});

  @override
  State<ShortVideoPage> createState() => _ShortVideoPageState();
}

class _ShortVideoPageState extends State<ShortVideoPage>
    with TickerProviderStateMixin, RouteAware {
  static const int _maxFeedItems = 120;

  final PageController _pageController = PageController();
  final ScrollController _railScrollCtrl = BiliScrollController();
  final FocusNode _focusNode = FocusNode();
  final List<VideoItem> _feed = [];
  int _currentIndex = 0;
  int _freshIdx = 1;
  bool _loading = true;
  bool _fetchingMore = false;
  bool _suppressPageChange = false;
  String? _feedError;

  // Precision touchpad & mouse wheel smoother (accumulates micro-deltas + inertia guard)
  double _wheelAccum = 0.0;
  Duration _lastWheelEventAt = Duration.zero;
  Duration _lastWheelSwitch = Duration.zero;
  bool _wheelCoolingDown = false;
  int _lastWheelDirection = 0;

  // Shared single hardware player reused across vertical Story items for instant switching & low RAM
  late final Player _player;
  late final VideoController _videoController;
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> _duration = ValueNotifier(Duration.zero);
  final ValueNotifier<bool> _playing = ValueNotifier(false);
  final ValueNotifier<bool> _firstFrameReady = ValueNotifier(false);
  final List<StreamSubscription> _subs = [];

  // RouteAware & memory release lifecycle
  PageRoute<dynamic>? _subscribedRoute;
  bool _routeCovered = false;
  bool _stoppedForBackground = false;
  bool _disposed = false;
  Duration _savedPosition = Duration.zero;
  int _playSeq = 0;
  int _openedPlaySeq = 0;
  Timer? _firstFrameFallbackTimer;
  int _resolvedAid = 0;

  // Slim scrubber drag isolation (zero libmpv seek flood while dragging)
  bool _scrubbing = false;
  double _scrubValueMs = 0.0;
  bool _pointerOverRail = false;

  List<DanmakuItem> _danmakus = const [];
  bool _loadingStream = false;
  String? _streamError;

  // Per-video interaction states + 1:1 coordinated One-Click Triple controller
  late final BiliTripleActionController _tripleCtrl;
  bool _liked = false;
  int _coins = 0;
  bool _favored = false;
  bool _following = false;
  int _likeDelta = 0;

  // GPU-composited slide-in comment drawer (cached CurvedAnimations + interactive drag-to-close)
  late final AnimationController _drawerCtrl;
  late final CurvedAnimation _drawerScrimCurved;
  late final CurvedAnimation _drawerSlideCurved;
  bool _showComments = false;
  bool _drawerMounted = false;
  bool _drawerUsesDirectValue = false;
  double _drawerDragDx = 0.0;

  // Concurrent Bilibili pink thumbs-up multi-tap bursts (<= 6), snappy 190ms tap disambiguator & 2x hold
  static const int _maxLikeBursts = 6;
  final List<_LikeBurstEntry> _likeBursts = [];
  final math.Random _burstRng = math.Random();
  int _burstSeq = 0;
  Timer? _singleTapTimer;
  Timer? _comboResetTimer;
  DateTime _lastTapAt = DateTime.fromMillisecondsSinceEpoch(0);
  Offset _lastTapPos = Offset.zero;
  bool _inDoubleTapCombo = false;
  bool _holdFastForward = false;

  bool get _effectivelyActive => widget.isTabActive && !_routeCovered;

  @override
  void initState() {
    super.initState();
    _player = Player(
      configuration: const PlayerConfiguration(bufferSize: 48 * 1024 * 1024),
    );
    _videoController = VideoController(_player);
    _player.setPlaylistMode(PlaylistMode.single);
    _player.setVolume(AppState.instance.playerVolume);
    _subs.add(_player.stream.position.listen((d) {
      _position.value = d;
      if (!_firstFrameReady.value &&
          !_loadingStream &&
          _openedPlaySeq == _playSeq &&
          d > Duration.zero) {
        _firstFrameFallbackTimer?.cancel();
        _firstFrameReady.value = true;
      }
    }));
    _subs.add(_player.stream.width.listen((w) {
      if (w != null &&
          w > 0 &&
          !_firstFrameReady.value &&
          !_loadingStream &&
          _openedPlaySeq == _playSeq) {
        _firstFrameFallbackTimer?.cancel();
        _firstFrameReady.value = true;
      }
    }));
    _subs.add(_player.stream.duration.listen((d) => _duration.value = d));
    _subs.add(_player.stream.playing.listen((p) => _playing.value = p));

    _tripleCtrl = BiliTripleActionController(
      vsync: this,
      onShortTapLike: () => _toggleLike(),
      onTripleTriggered: _executeTripleLike,
      isAlreadyTripled: () => _liked && _coins > 0 && _favored,
    );

    _drawerCtrl = AnimationController(
      vsync: this,
      duration: BiliMotion.drawer,
      reverseDuration: BiliMotion.drawerExit,
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed && _drawerMounted && mounted) {
          setState(() => _drawerMounted = false);
        }
      });
    _drawerScrimCurved = CurvedAnimation(
      parent: _drawerCtrl,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );
    _drawerSlideCurved = CurvedAnimation(
      parent: _drawerCtrl,
      curve: BiliMotion.easeDrawer,
      reverseCurve: BiliMotion.easeDrawerExit,
    );

    _loadFeed(initial: true);
    if (_effectivelyActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _effectivelyActive) {
          _focusNode.requestFocus();
        }
      });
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
      _subscribedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didUpdateWidget(covariant ShortVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isTabActive != widget.isTabActive) {
      if (!widget.isTabActive) {
        _releasePlayerForBackground();
      } else if (_effectivelyActive) {
        _player.setVolume(AppState.instance.playerVolume);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _effectivelyActive) {
            _focusNode.requestFocus();
          }
        });
        if (_stoppedForBackground) {
          _resumeFromBackground();
        } else if (_feed.isNotEmpty) {
          _playCurrentVideo();
        }
      }
    }
  }

  @override
  void didPushNext() {
    _routeCovered = true;
    _releasePlayerForBackground();
  }

  @override
  void didPopNext() {
    _routeCovered = false;
    if (widget.isTabActive) {
      _player.setVolume(AppState.instance.playerVolume);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _effectivelyActive) {
          _focusNode.requestFocus();
        }
      });
      _resumeFromBackground();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _playSeq++;
    _singleTapTimer?.cancel();
    _comboResetTimer?.cancel();
    _firstFrameFallbackTimer?.cancel();
    if (_subscribedRoute != null) {
      appRouteObserver.unsubscribe(this);
      _subscribedRoute = null;
    }
    for (final s in _subs) {
      s.cancel();
    }
    _tripleCtrl.dispose();
    _drawerScrimCurved.dispose();
    _drawerSlideCurved.dispose();
    _drawerCtrl.dispose();
    _pageController.dispose();
    _railScrollCtrl.dispose();
    _focusNode.dispose();
    _position.dispose();
    _duration.dispose();
    _playing.dispose();
    _firstFrameReady.dispose();
    _player.dispose();
    super.dispose();
  }

  void _resetHoldInteractions({bool notify = true}) {
    _singleTapTimer?.cancel();
    _comboResetTimer?.cancel();
    _inDoubleTapCombo = false;
    _tripleCtrl.endHold(isTapUp: false, fromKeyboard: true);
    if (_holdFastForward || _scrubbing) {
      if (notify && mounted && !_disposed) {
        setState(() {
          _holdFastForward = false;
          _scrubbing = false;
        });
      } else {
        _holdFastForward = false;
        _scrubbing = false;
      }
    }
    if (!_disposed) {
      _player.setRate(1.0);
    }
  }

  /// Releases libmpv's decode buffers completely when Shorts goes to background
  /// (leaving tab or another route pushed on top) to prevent 48 MiB leak & audio bleed.
  void _releasePlayerForBackground() {
    _playSeq++; // Cancel any in-flight stream opens
    _openedPlaySeq = 0;
    _firstFrameFallbackTimer?.cancel();
    _firstFrameReady.value = false;
    _resetHoldInteractions();
    final currentPos = _position.value;
    if (currentPos > Duration.zero) {
      _savedPosition = currentPos;
    }
    _stoppedForBackground = true;
    if (!_disposed) {
      _player.stop();
    }
  }

  void _resumeFromBackground() {
    if (!_stoppedForBackground || !_effectivelyActive || _feed.isEmpty) return;
    _stoppedForBackground = false;
    final seekPos = _savedPosition;
    _playCurrentVideo(resumePosition: seekPos);
  }

  void _openComments() {
    if (_showComments) return;
    _resetHoldInteractions();
    final reduce = BiliMotion.reduceMotion(context);
    setState(() {
      _showComments = true;
      _drawerMounted = true;
      _drawerUsesDirectValue = false;
    });
    if (reduce) {
      _drawerCtrl.value = 1.0;
    } else {
      _drawerCtrl.forward();
    }
  }

  void _closeComments() {
    if (!_showComments) return;
    final reduce = BiliMotion.reduceMotion(context);
    setState(() {
      _showComments = false;
      _drawerUsesDirectValue = false;
    });
    if (reduce) {
      _drawerCtrl.value = 0.0;
      setState(() => _drawerMounted = false);
    } else {
      _drawerCtrl.reverse();
    }
  }

  void _onDrawerDragStart(DragStartDetails details, double drawerWidth) {
    if (!_drawerMounted) return;
    final liveProgress = _drawerUsesDirectValue
        ? _drawerCtrl.value
        : _drawerSlideCurved.value;
    _drawerCtrl.stop();
    _drawerCtrl.value = liveProgress.clamp(0.0, 1.0);
    _drawerUsesDirectValue = true;
    _drawerDragDx = (1.0 - _drawerCtrl.value) * drawerWidth;
  }

  void _onDrawerDragUpdate(DragUpdateDetails details, double drawerWidth) {
    if (!_drawerMounted) return;
    _drawerDragDx = (_drawerDragDx + details.delta.dx).clamp(0.0, drawerWidth);
    _drawerCtrl.value = (1.0 - _drawerDragDx / drawerWidth).clamp(0.0, 1.0);
  }

  void _onDrawerDragEnd(DragEndDetails details, double drawerWidth) {
    if (!_drawerMounted) return;
    final velocityPx = details.primaryVelocity ?? 0.0;
    final draggedFraction = 1.0 - _drawerCtrl.value;
    final shouldDismiss = draggedFraction > 0.35 || velocityPx > 320.0;
    final normalizedVelocity = -velocityPx / math.max(drawerWidth, 1.0);
    final reduce = BiliMotion.reduceMotion(context);

    if (shouldDismiss) {
      setState(() {
        _showComments = false;
        _drawerUsesDirectValue = true;
      });
      if (reduce) {
        _drawerCtrl.value = 0.0;
        if (mounted) setState(() => _drawerMounted = false);
        return;
      }
      final sim = SpringSimulation(
        BiliMotion.springFluid,
        _drawerCtrl.value,
        0.0,
        normalizedVelocity,
      );
      _drawerCtrl.animateWith(sim).whenComplete(() {
        if (mounted && !_showComments && _drawerCtrl.value <= 0.01) {
          setState(() {
            _drawerMounted = false;
            _drawerUsesDirectValue = false;
          });
        }
      });
    } else {
      setState(() {
        _showComments = true;
        _drawerUsesDirectValue = true;
      });
      if (reduce) {
        _drawerCtrl.value = 1.0;
        return;
      }
      final sim = SpringSimulation(
        BiliMotion.springFluid,
        _drawerCtrl.value,
        1.0,
        normalizedVelocity,
      );
      _drawerCtrl.animateWith(sim).whenComplete(() {
        if (mounted && _showComments) {
          _drawerUsesDirectValue = false;
        }
      });
    }
  }

  void _onDrawerDragCancel(double drawerWidth) {
    _onDrawerDragEnd(DragEndDetails(), drawerWidth);
  }

  void _toggleComments() {
    if (_showComments) {
      _closeComments();
    } else {
      _openComments();
    }
  }

  Future<void> _loadFeed({bool initial = false}) async {
    if (_fetchingMore) return;
    setState(() {
      if (initial) {
        _loading = true;
        _feedError = null;
      }
      _fetchingMore = true;
    });

    try {
      final list = await FeedApi.fetchRecommend(
        freshIdx: _freshIdx,
        pageSize: 20,
      );
      if (!mounted) return;
      final existing = _feed.map((e) => e.bvid).toSet();
      // Prioritize shorter punchy videos (<= 6 min) first, then rest
      final fresh = list.where((v) => !existing.contains(v.bvid)).toList()
        ..sort((a, b) {
          final aShort = a.duration > 0 && a.duration <= 360 ? 0 : 1;
          final bShort = b.duration > 0 && b.duration <= 360 ? 0 : 1;
          return aShort.compareTo(bShort);
        });

      int trimmedPrefix = 0;
      final canTrimNow = !_pageController.hasClients ||
          !_pageController.position.isScrollingNotifier.value;
      setState(() {
        _feed.addAll(fresh);
        if (canTrimNow && _feed.length > _maxFeedItems && _currentIndex > 20) {
          final excess = _feed.length - _maxFeedItems;
          trimmedPrefix = excess.clamp(0, _currentIndex - 10);
          if (trimmedPrefix > 0) {
            _feed.removeRange(0, trimmedPrefix);
            _currentIndex -= trimmedPrefix;
          }
        }
        _freshIdx++;
        _loading = false;
        _fetchingMore = false;
        _feedError = null;
      });

      // Synchronously realign PageController in the same frame before layout/paint
      // so trimming the feed prefix never flashes a wrong video for 1 frame!
      if (trimmedPrefix > 0 && _pageController.hasClients) {
        _suppressPageChange = true;
        _pageController.jumpToPage(_currentIndex);
        _suppressPageChange = false;
      }

      if (initial && _feed.isNotEmpty && _effectivelyActive) {
        _playCurrentVideo();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _fetchingMore = false;
          if (_feed.isEmpty) {
            _feedError = FormatUtils.friendlyError(e, '短视频流加载失败，请稍后重试');
          }
        });
      }
    }
  }

  Future<void> _playCurrentVideo({Duration? resumePosition}) async {
    if (_feed.isEmpty || _currentIndex >= _feed.length) return;
    if (!_effectivelyActive) {
      _stoppedForBackground = true;
      return;
    }

    final item = _feed[_currentIndex];
    final targetIdx = _currentIndex;
    final seq = ++_playSeq;
    final isResume = resumePosition != null && resumePosition.inSeconds >= 1;

    _openedPlaySeq = 0;
    _firstFrameFallbackTimer?.cancel();
    _firstFrameReady.value = false;
    _resetHoldInteractions(notify: false);

    setState(() {
      _loadingStream = true;
      _streamError = null;
      _resolvedAid = item.aid;
      _holdFastForward = false;
      _scrubbing = false;
      if (!isResume) {
        _savedPosition = Duration.zero;
        _danmakus = const [];
        _liked = false;
        _coins = 0;
        _favored = false;
        _following = false;
        _likeDelta = 0;
      }
    });

    try {
      int cid = item.cid;
      int aid = item.aid;
      if (cid <= 0 || aid <= 0) {
        final detail = await VideoApi.fetchVideoDetail(bvid: item.bvid);
        cid = detail.cid;
        aid = detail.aid;
      }
      if (!mounted || seq != _playSeq || _currentIndex != targetIdx) return;
      if (aid != _resolvedAid) {
        setState(() => _resolvedAid = aid);
      }

      final playInfo = await VideoApi.fetchPlayUrl(
        bvid: item.bvid,
        cid: cid,
        qn: AppState.instance.defaultQuality,
      );
      if (!mounted || seq != _playSeq || _currentIndex != targetIdx) return;

      final dashV = playInfo.pickVideoStream(AppState.instance.defaultQuality);
      final dashA = playInfo.pickBestAudioStream();
      final vUrl = dashV?.baseUrl.isNotEmpty == true
          ? dashV!.baseUrl
          : playInfo.fallbackDurl;
      if (vUrl == null || vUrl.isEmpty) {
        setState(() {
          _loadingStream = false;
          _streamError = '未获取到播放流';
        });
        return;
      }

      if (_player.platform is NativePlayer) {
        final native = _player.platform as NativePlayer;
        await native.setProperty('hwdec', 'auto-safe');
        await native.setProperty('demuxer-max-bytes', '32MiB');
        await native.setProperty('referrer', BiliConstants.referer);
        await native.setProperty('user-agent', BiliConstants.userAgent);
        await native.setProperty(
          'audio-files',
          dashV != null ? (dashA?.baseUrl ?? '') : '',
        );
      }

      if (!mounted ||
          seq != _playSeq ||
          _currentIndex != targetIdx ||
          !_effectivelyActive) {
        return;
      }

      await _player.open(
        Media(vUrl, httpHeaders: BiliConstants.mediaHeaders),
        play: _effectivelyActive,
      );

      if (!mounted ||
          _disposed ||
          seq != _playSeq ||
          _currentIndex != targetIdx ||
          !_effectivelyActive) {
        if (!_disposed) {
          try {
            await _player.stop();
          } catch (_) {}
        }
        return;
      }

      await _player.setRate(1.0);
      await _player.setVolume(AppState.instance.playerVolume);

      if (isResume && mounted && seq == _playSeq && _effectivelyActive) {
        await _player.seek(resumePosition);
      }

      if (!mounted ||
          _disposed ||
          seq != _playSeq ||
          _currentIndex != targetIdx ||
          !_effectivelyActive) {
        if (!_disposed) {
          try {
            await _player.stop();
          } catch (_) {}
        }
        return;
      }
      _openedPlaySeq = seq;
      setState(() => _loadingStream = false);
      _firstFrameFallbackTimer?.cancel();
      _firstFrameFallbackTimer = Timer(const Duration(milliseconds: 350), () {
        if (mounted &&
            _openedPlaySeq == seq &&
            !_loadingStream &&
            !_firstFrameReady.value) {
          _firstFrameReady.value = true;
        }
      });

      // Load danmaku & relation status asynchronously
      VideoApi.fetchDanmakuXml(cid).then((dms) {
        if (mounted && seq == _playSeq && _currentIndex == targetIdx) {
          setState(() => _danmakus = dms);
        }
      });

      VideoApi.fetchVideoRelationStatus(
        bvid: item.bvid,
        aid: aid,
        ownerMid: item.ownerMid,
      ).then((rel) {
        if (mounted && seq == _playSeq && _currentIndex == targetIdx) {
          setState(() {
            _liked = rel.liked;
            _coins = rel.coins;
            _favored = rel.favored;
            _following = rel.following;
          });
        }
      });
    } catch (e) {
      if (mounted && seq == _playSeq && _currentIndex == targetIdx) {
        setState(() {
          _loadingStream = false;
          _streamError = FormatUtils.friendlyError(e, '视频加载失败，点击重试');
        });
      }
    }
  }

  void _goToPage(int index, {bool keyboard = false}) {
    if (index < 0 || index >= _feed.length) return;
    unawaited(
      BiliSafeScroll.animateToPage(
        context,
        _pageController,
        index,
        duration: keyboard ? Duration.zero : BiliMotion.drawer,
        curve: BiliMotion.easeDrawer,
      ),
    );
  }

  void _onWheelScroll(PointerScrollEvent event) {
    if (_showComments || _pointerOverRail || _feed.isEmpty) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;

    final now = event.timeStamp;
    final gapMs = (now - _lastWheelEventAt).inMilliseconds;
    _lastWheelEventAt = now;

    // Reset on the next signal instead of creating a timer per input sample.
    if (gapMs >= 160 || gapMs < 0) {
      _wheelAccum = 0.0;
      _wheelCoolingDown = false;
    }

    final reversed = dy.sign != _lastWheelDirection && dy.abs() >= 52;
    if (_wheelCoolingDown) {
      final sinceSwitch = (now - _lastWheelSwitch).inMilliseconds;
      // Ignore decaying touchpad inertia events while still permitting deliberate mouse notches
      final isDiscreteNotch = sinceSwitch >= 340 && dy.abs() >= 75.0;
      if (!isDiscreteNotch && !reversed) return;
      _wheelCoolingDown = false;
      _wheelAccum = 0.0;
    }

    // Direction reversal clears stale opposite delta cleanly
    if ((_wheelAccum > 0 && dy < 0) || (_wheelAccum < 0 && dy > 0)) {
      _wheelAccum = 0.0;
    }

    _wheelAccum += dy;
    const double switchThreshold = 52.0;

    if (_wheelAccum.abs() < switchThreshold) return;
    _lastWheelDirection = _wheelAccum.sign.toInt();
    _wheelAccum = 0.0;
    _wheelCoolingDown = true;
    _lastWheelSwitch = now;
    final page = _pageController.hasClients ? _pageController.page : null;
    // Let an opposite notch catch an in-flight transition before onPageChanged.
    final from = reversed && page != null
        ? (dy > 0 ? page.floor() : page.ceil())
        : _currentIndex;
    _goToPage((from + _lastWheelDirection).clamp(0, _feed.length - 1));
  }

  void _spawnLikeBurst(Offset localPos) {
    final angle = (_burstRng.nextDouble() - 0.5) * 0.42;
    setState(() {
      if (_likeBursts.length >= _maxLikeBursts) {
        _likeBursts.removeAt(0);
      }
      _likeBursts.add(
        _LikeBurstEntry(
          id: ++_burstSeq,
          offset: localPos,
          angle: angle,
        ),
      );
    });
  }

  /// Snappy 190ms single/double-tap disambiguator eliminating Flutter's 300ms
  /// DoubleTapGestureRecognizer delay while allowing rapid multi-tap thumbs-up combos!
  void _handleStageTapUp(TapUpDetails details) {
    if (_showComments) {
      _singleTapTimer?.cancel();
      _comboResetTimer?.cancel();
      _inDoubleTapCombo = false;
      _closeComments();
      return;
    }

    final now = DateTime.now();
    final elapsedMs = now.difference(_lastTapAt).inMilliseconds;
    final dist = (details.localPosition - _lastTapPos).distance;
    final isDoubleOrCombo =
        (elapsedMs <= 190 && dist <= 64.0) ||
        (_inDoubleTapCombo && elapsedMs <= 260 && dist <= 88.0);

    _lastTapAt = now;
    _lastTapPos = details.localPosition;

    if (isDoubleOrCombo) {
      _singleTapTimer?.cancel();
      _inDoubleTapCombo = true;
      _comboResetTimer?.cancel();
      _comboResetTimer = Timer(const Duration(milliseconds: 260), () {
        _inDoubleTapCombo = false;
      });
      _focusNode.requestFocus();
      _spawnLikeBurst(details.localPosition);
      _toggleLike(forceLike: true);
      return;
    }

    _inDoubleTapCombo = false;
    _singleTapTimer?.cancel();
    _singleTapTimer = Timer(const Duration(milliseconds: 190), () {
      if (!mounted || !_effectivelyActive || _showComments) return;
      _focusNode.requestFocus();
      _player.playOrPause();
    });
  }

  Future<bool> _ensureLogin() async {
    if (AppState.instance.isLoggedIn) return true;
    final ok = await QrLoginDialog.show(context);
    return ok == true;
  }

  bool _isSameCurrentVideo(int targetIdx, String targetBvid) =>
      mounted &&
      _currentIndex == targetIdx &&
      targetIdx >= 0 &&
      targetIdx < _feed.length &&
      _feed[targetIdx].bvid == targetBvid;

  Future<void> _toggleLike({bool forceLike = false}) async {
    if (_feed.isEmpty) return;
    if (forceLike && _liked) return;
    final targetIdx = _currentIndex;
    final item = _feed[targetIdx];
    if (!await _ensureLogin()) return;
    if (!_isSameCurrentVideo(targetIdx, item.bvid)) return;
    final next = forceLike ? true : !_liked;
    final prevLiked = _liked;
    final prevDelta = _likeDelta;
    setState(() {
      _liked = next;
      _likeDelta += next ? 1 : -1;
    });
    try {
      await VideoApi.toggleLike(bvid: item.bvid, like: next);
    } catch (e) {
      if (!mounted) return;
      if (_isSameCurrentVideo(targetIdx, item.bvid)) {
        setState(() {
          _liked = prevLiked;
          _likeDelta = prevDelta;
        });
      }
      _toast(FormatUtils.friendlyError(e, '点赞失败，请稍后重试'), isError: true);
    }
  }

  /// Authentic Bilibili 1:1 One-Click Triple (`一键三连`) on Short Video rail.
  Future<void> _executeTripleLike() async {
    if (_feed.isEmpty || _tripleCtrl.busy) return;
    final targetIdx = _currentIndex;
    final item = _feed[targetIdx];
    if (!await _ensureLogin()) return;
    if (!_isSameCurrentVideo(targetIdx, item.bvid)) return;

    _tripleCtrl.busy = true;

    final prevLiked = _liked;
    final prevCoins = _coins;
    final prevFavored = _favored;
    final prevLikeDelta = _likeDelta;

    setState(() {
      if (!_liked) {
        _liked = true;
        _likeDelta += 1;
      }
      _coins = math.max(_coins, 2);
      _favored = true;
    });

    try {
      final res = await VideoApi.tripleLike(bvid: item.bvid);
      if (!_isSameCurrentVideo(targetIdx, item.bvid)) return;
      setState(() {
        _liked = prevLiked || res.like;
        _likeDelta = prevLikeDelta + (_liked && !prevLiked ? 1 : 0);
        _coins = math.max(
          prevCoins,
          res.coin ? math.max(res.multiply, 1) : prevCoins,
        );
        _favored = prevFavored || res.fav;
      });
      _toast('一键三连成功！感谢支持 UP 主');
    } catch (e) {
      if (!mounted) return;
      if (_isSameCurrentVideo(targetIdx, item.bvid)) {
        setState(() {
          _liked = prevLiked;
          _coins = prevCoins;
          _favored = prevFavored;
          _likeDelta = prevLikeDelta;
        });
      }
      _toast(
        FormatUtils.friendlyError(e, '一键三连失败，请稍后重试'),
        isError: true,
      );
    } finally {
      if (!_disposed) {
        _tripleCtrl.busy = false;
      }
    }
  }

  Future<void> _toggleFollow() async {
    if (_feed.isEmpty) return;
    final targetIdx = _currentIndex;
    final item = _feed[targetIdx];
    if (!await _ensureLogin()) return;
    if (!_isSameCurrentVideo(targetIdx, item.bvid)) return;
    final next = !_following;
    try {
      await VideoApi.modifyFollow(fid: item.ownerMid, follow: next);
      if (!_isSameCurrentVideo(targetIdx, item.bvid)) return;
      setState(() => _following = next);
      _toast(next ? '已关注 ${item.ownerName}' : '已取消关注');
    } catch (e) {
      if (mounted) {
        _toast(FormatUtils.friendlyError(e, '关注操作失败'), isError: true);
      }
    }
  }

  Future<void> _quickCoin() async {
    if (_feed.isEmpty) return;
    final targetIdx = _currentIndex;
    final item = _feed[targetIdx];
    if (!await _ensureLogin()) return;
    if (!_isSameCurrentVideo(targetIdx, item.bvid)) return;
    if (_coins >= 2) {
      _toast('该视频已投满 2 枚硬币');
      return;
    }
    try {
      await VideoApi.addCoin(bvid: item.bvid, multiply: 1, alsoLike: true);
      if (!_isSameCurrentVideo(targetIdx, item.bvid)) return;
      setState(() {
        _coins += 1;
        if (!_liked) {
          _liked = true;
          _likeDelta += 1;
        }
      });
      _toast('已投币 1 枚并点赞！');
    } catch (e) {
      if (mounted) {
        _toast(FormatUtils.friendlyError(e, '投币失败，请稍后重试'), isError: true);
      }
    }
  }

  Future<void> _quickFavorite() async {
    if (_feed.isEmpty) return;
    final targetIdx = _currentIndex;
    final item = _feed[targetIdx];
    if (!await _ensureLogin()) return;
    if (!_isSameCurrentVideo(targetIdx, item.bvid)) return;
    final me = AppState.instance.currentUser;
    if (me == null) return;
    final aid = _resolvedAid > 0 ? _resolvedAid : item.aid;
    try {
      final folders = await VideoApi.fetchFavFoldersForVideo(
        mid: me.mid,
        aid: aid,
      );
      if (!_isSameCurrentVideo(targetIdx, item.bvid)) return;
      if (folders.isEmpty) return;
      final next = !_favored;
      await VideoApi.dealFavorite(
        aid: aid,
        addFolderIds: next ? [folders.first.id] : const [],
        delFolderIds: next ? const [] : [folders.first.id],
      );
      if (!_isSameCurrentVideo(targetIdx, item.bvid)) return;
      setState(() => _favored = next);
      _toast(next ? '已收藏到默认收藏夹' : '已取消收藏');
    } catch (e) {
      if (mounted) {
        _toast(FormatUtils.friendlyError(e, '收藏操作失败，请稍后重试'), isError: true);
      }
    }
  }

  bool _isEditingText() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    // NEVER hijack Ctrl/Alt/Meta combos (Copy/Paste/SelectAll) or active text editing!
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (_isEditingText()) {
      return KeyEventResult.ignored;
    }

    // Isolate comment drawer: only Escape closes it; block story keys behind the drawer!
    if (_showComments) {
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.escape) {
        _closeComments();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.keyQ) {
        if (!_tripleCtrl.isHolding) {
          _tripleCtrl.startHold(fromKeyboard: true);
        }
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
          event.logicalKey == LogicalKeyboardKey.keyS) {
        _goToPage(_currentIndex + 1, keyboard: true);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowUp ||
          event.logicalKey == LogicalKeyboardKey.keyW) {
        _goToPage(_currentIndex - 1, keyboard: true);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.space) {
        _player.playOrPause();
        return KeyEventResult.handled;
      }
    } else if (event is KeyUpEvent) {
      if (event.logicalKey == LogicalKeyboardKey.keyQ) {
        _tripleCtrl.endHold(isTapUp: false, fromKeyboard: true);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    BiliToast.show(context, msg, isError: isError);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const ColoredBox(
        color: Color(0xFF0E0F12),
        child: Center(
          child: BiliTvLoadingIndicator(size: 46, label: '正在装填短视频流...'),
        ),
      );
    }
    if (_feed.isEmpty) {
      return ColoredBox(
        color: const Color(0xFF0E0F12),
        child: Theme(
          data: Theme.of(context).copyWith(
            brightness: Brightness.dark,
            colorScheme: Theme.of(context).colorScheme.copyWith(
              onSurfaceVariant: Colors.white70,
            ),
          ),
          child: BiliEmptyStateIllustration(
            type: _feedError != null
                ? BiliEmptyIllustrationType.networkError
                : BiliEmptyIllustrationType.empty,
            message: _feedError ?? '暂时没有更多短视频推荐',
            subtitle: '请检查网络连接或点击重新加载',
            actionLabel: '重新加载短视频流',
            onAction: () => _loadFeed(initial: true),
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final current = _feed[_currentIndex];
    final currentAid = _resolvedAid > 0 ? _resolvedAid : current.aid;

    return Focus(
      focusNode: _focusNode,
      onFocusChange: (hasFocus) {
        if (!hasFocus) {
          _resetHoldInteractions();
        }
      },
      onKeyEvent: _handleKey,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final drawerWidth =
              math.min(380.0, constraints.maxWidth * 0.88).clamp(300.0, 380.0);

          return Stack(
            fit: StackFit.expand,
            children: [
              // Main Cinema Story Stage
              Stack(
                fit: StackFit.expand,
                children: [
                  // Ambient blurred backdrop isolated in RepaintBoundary with micro thumb (10x less VRAM!)
                  RepaintBoundary(
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                      child: ColorFiltered(
                        colorFilter: ColorFilter.mode(
                          Colors.black.withValues(alpha: 0.68),
                          BlendMode.darken,
                        ),
                        child: BiliImage(
                          url: current.cover,
                          fit: BoxFit.cover,
                          thumbType: BiliThumbType.micro,
                        ),
                      ),
                    ),
                  ),

                  // Vertical Story PageView (decisive spring snap; wheel owned exclusively by slide listener)
                  ScrollConfiguration(
                    behavior: const _BiliStoryScrollBehavior(),
                    child: PageView.builder(
                      controller: _pageController,
                      scrollDirection: Axis.vertical,
                      physics: const _BiliStoryScrollPhysics(),
                      itemCount: _feed.length,
                      onPageChanged: (idx) {
                        if (_suppressPageChange) return;
                        _resetHoldInteractions(notify: false);
                        _firstFrameFallbackTimer?.cancel();
                        _openedPlaySeq = 0;
                        _firstFrameReady.value = false;
                        setState(() {
                          _currentIndex = idx;
                          _holdFastForward = false;
                          _scrubbing = false;
                          _likeBursts.clear();
                        });
                        _playCurrentVideo();
                        if (idx >= _feed.length - 4) {
                          _loadFeed();
                        }
                      },
                      itemBuilder: (context, index) {
                        final item = _feed[index];
                        final isActive = index == _currentIndex;
                        return _buildStorySlide(item, isActive);
                      },
                    ),
                  ),

                  // Concurrent Bilibili Pink Thumbs-Up Multi-Tap Bursts (<= 6)
                  for (final burst in _likeBursts)
                    _BiliLikeBurst(
                      key: ValueKey('like-burst-${burst.id}'),
                      entry: burst,
                      onFinished: () {
                        if (!mounted) return;
                        setState(() {
                          _likeBursts.removeWhere((e) => e.id == burst.id);
                        });
                      },
                    ),

                  // Right-side Floating 1:1 Bilibili Action Rail (overflow-safe & wheel-isolated)
                  Positioned(
                    right: 16,
                    top: 16,
                    bottom: 20,
                    child: MouseRegion(
                      onEnter: (_) => _pointerOverRail = true,
                      onExit: (_) => _pointerOverRail = false,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: math.max(200, constraints.maxHeight - 36),
                          ),
                          child: SingleChildScrollView(
                            controller: _railScrollCtrl,
                            physics: const ClampingScrollPhysics(),
                            child: _buildRightActionRail(current),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Top Hint Pill
                  Positioned(
                    top: 14,
                    left: 18,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Text(
                          '短视频 Story · 滚轮或 ↑/↓ 切换 · 双击点赞 · 长按 Q 三连',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              // Subtle click-away scrim when comment drawer is open
              if (_drawerMounted)
                Positioned.fill(
                  right: drawerWidth,
                  child: IgnorePointer(
                    ignoring: !_showComments,
                    child: AnimatedBuilder(
                      animation: _drawerCtrl,
                      builder: (context, child) {
                        final opacity = (_drawerUsesDirectValue
                                ? _drawerCtrl.value
                                : _drawerScrimCurved.value)
                            .clamp(0.0, 1.0);
                        return Opacity(opacity: opacity, child: child);
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _closeComments,
                        child: ColoredBox(
                          color: Colors.black.withValues(alpha: 0.25),
                        ),
                      ),
                    ),
                  ),
                ),

              // GPU-Composited Slide-In Comment Drawer with 1:1 Interactive Drag-to-Close
              if (_drawerMounted)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: drawerWidth,
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _drawerCtrl,
                      builder: (context, child) {
                        final t = (_drawerUsesDirectValue
                                ? _drawerCtrl.value
                                : _drawerSlideCurved.value)
                            .clamp(0.0, 1.0);
                        return FractionalTranslation(
                          translation: Offset(1.0 - t, 0.0),
                          child: child,
                        );
                      },
                      child: Material(
                        elevation: 16,
                        color: theme.colorScheme.surface,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              left: BorderSide(color: theme.dividerColor),
                            ),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              BiliCommentSection(
                                key: ValueKey('short-comments-$currentAid'),
                                currentPosition: () => _position.value,
                                oid: currentAid,
                                ownerMid: current.ownerMid,
                                ownerName: current.ownerName,
                                ownerFace: current.ownerFace,
                                compact: true,
                                headerTitle: '评论',
                                onRequireLogin: _ensureLogin,
                                onClose: _closeComments,
                                onSeekTimestamp: (target) {
                                  _player.seek(target);
                                  _toast(
                                    '已跳转至 ${FormatUtils.formatDurationObj(target)}',
                                  );
                                },
                              ),
                              // Top header horizontal drag-to-close zone
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 44,
                                height: 46,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onHorizontalDragStart: (d) =>
                                      _onDrawerDragStart(d, drawerWidth),
                                  onHorizontalDragUpdate: (d) =>
                                      _onDrawerDragUpdate(d, drawerWidth),
                                  onHorizontalDragEnd: (d) =>
                                      _onDrawerDragEnd(d, drawerWidth),
                                  onHorizontalDragCancel: () =>
                                      _onDrawerDragCancel(drawerWidth),
                                ),
                              ),
                              // Left-edge drag handle strip (1:1 Apple fluid close gesture)
                              Positioned(
                                top: 0,
                                bottom: 0,
                                left: 0,
                                width: 18,
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.resizeLeftRight,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.translucent,
                                    onHorizontalDragStart: (d) =>
                                        _onDrawerDragStart(d, drawerWidth),
                                    onHorizontalDragUpdate: (d) =>
                                        _onDrawerDragUpdate(d, drawerWidth),
                                    onHorizontalDragEnd: (d) =>
                                        _onDrawerDragEnd(d, drawerWidth),
                                    onHorizontalDragCancel: () =>
                                        _onDrawerDragCancel(drawerWidth),
                                    child: Center(
                                      child: Container(
                                        width: 4,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.onSurface
                                              .withValues(alpha: 0.16),
                                          borderRadius:
                                              BorderRadius.circular(2),
                                        ),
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
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStorySlide(VideoItem item, bool isActive) {
    final safeOwner = FormatUtils.safeText(item.ownerName, '未知 UP 主');
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerSignal: (sig) {
        if (sig is PointerScrollEvent) {
          // Claim PointerScrollEvent in the pointer signal resolver before PageView's
          // Scrollable sees it so mouse wheel never fights our story smoother.
          GestureBinding.instance.pointerSignalResolver.register(sig, (event) {
            if (event is PointerScrollEvent) {
              _onWheelScroll(event);
            }
          });
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (isActive)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: _handleStageTapUp,
              onLongPressStart: (_) {
                if (_showComments) return;
                _singleTapTimer?.cancel();
                _comboResetTimer?.cancel();
                _inDoubleTapCombo = false;
                _focusNode.requestFocus();
                setState(() => _holdFastForward = true);
                _player.setRate(2.0);
              },
              onLongPressEnd: (_) {
                setState(() => _holdFastForward = false);
                _player.setRate(1.0);
              },
              onLongPressCancel: () {
                setState(() => _holdFastForward = false);
                _player.setRate(1.0);
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Current video cover stays smoothly rendered underneath until first video frame arrives (zero black flash!)
                  ValueListenableBuilder<bool>(
                    valueListenable: _firstFrameReady,
                    builder: (context, ready, child) {
                      return AnimatedOpacity(
                        opacity: ready ? 0.0 : 1.0,
                        duration: BiliMotion.resolveDuration(
                          context,
                          const Duration(milliseconds: 180),
                        ),
                        curve: BiliMotion.easeOutExpo,
                        child: child,
                      );
                    },
                    child: Center(
                      child: BiliImage(
                        url: item.cover,
                        fit: BoxFit.contain,
                        thumbType: BiliThumbType.cover,
                      ),
                    ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: _firstFrameReady,
                    builder: (context, ready, child) {
                      return AnimatedOpacity(
                        opacity: ready ? 1.0 : 0.0,
                        duration: BiliMotion.resolveDuration(
                          context,
                          const Duration(milliseconds: 160),
                        ),
                        curve: BiliMotion.easeOutExpo,
                        child: child,
                      );
                    },
                    child: Video(
                      controller: _videoController,
                      controls: NoVideoControls,
                      fit: BoxFit.contain,
                      fill: Colors.transparent,
                    ),
                  ),
                  ValueListenableBuilder<DanmakuSettings>(
                    valueListenable: AppState.instance.danmakuNotifier,
                    builder: (context, dmSettings, _) => DanmakuOverlay(
                      mediaKey: 'short-${item.bvid}-${item.cid}',
                      danmakus: _danmakus,
                      positionNotifier: _position,
                      playingNotifier: _playing,
                      settings: dmSettings,
                      playbackSpeed: _holdFastForward ? 2.0 : 1.0,
                      visible: _effectivelyActive,
                      interactive: false,
                    ),
                  ),
                // Animated paused Bilibili small-TV watermark indicator (160ms easeOut opacity + 0.90 -> 1.0 scale)
                ValueListenableBuilder<bool>(
                  valueListenable: _playing,
                  builder: (context, playing, _) {
                    final showPaused =
                        !playing && !_loadingStream && _streamError == null;
                    final reduce = BiliMotion.reduceMotion(context);
                    final dur = BiliMotion.resolveDuration(
                      context,
                      const Duration(milliseconds: 160),
                    );
                    return IgnorePointer(
                      ignoring: !showPaused,
                      child: Center(
                        child: AnimatedOpacity(
                          opacity: showPaused ? 1.0 : 0.0,
                          duration: dur,
                          curve: BiliMotion.easeOut,
                          child: AnimatedScale(
                            scale: (showPaused || reduce) ? 1.0 : 0.90,
                            duration: dur,
                            curve: BiliMotion.easeOut,
                            child: Container(
                              width: 78,
                              height: 78,
                              decoration: BoxDecoration(
                                color: const Color(0x8818191C),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.16),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: const BiliPausedTvWatermark(size: 46),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                // Animated shared BiliFastForwardPill wrapped in top-anchored BiliOriginPopover
                Positioned(
                  top: 22,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: BiliOriginPopover(
                        visible: _holdFastForward,
                        origin: Alignment.topCenter,
                        builder: (_) => const BiliFastForwardPill(
                          speed: 2.0,
                          label: '2.0x 倍速快进中',
                        ),
                      ),
                    ),
                  ),
                ),
                if (_loadingStream)
                  const Center(
                    child: BiliTvLoadingIndicator(size: 42),
                  ),
                if (_streamError != null)
                  Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 320),
                      decoration: BoxDecoration(
                        color: const Color(0xCC18191C),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Theme(
                        data: Theme.of(context).copyWith(
                          brightness: Brightness.dark,
                          colorScheme: Theme.of(context).colorScheme.copyWith(
                            onSurfaceVariant: Colors.white70,
                          ),
                        ),
                        child: BiliEmptyStateIllustration(
                          type: BiliEmptyIllustrationType.networkError,
                          message: _streamError!,
                          actionLabel: '点击重试',
                          onAction: _playCurrentVideo,
                          size: 56,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          )
        else
          Center(
            child: BiliImage(
              url: item.cover,
              fit: BoxFit.contain,
              thumbType: BiliThumbType.cover,
            ),
          ),

        // Bottom gradient overlay + authentic Bilibili UP metadata (NO TikTok '@' prefix!)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 48, 92, 18),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xDD000000)],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: BiliHoverLink(
                        text: safeOwner,
                        hoverColor: BiliTheme.biliBlueDark,
                        onTap: () => AppNavigator.openSpace(
                          context,
                          item.ownerMid,
                          uname: safeOwner,
                        ),
                        style: BiliTheme.textStyle(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          shadows: const [
                            Shadow(color: Colors.black54, blurRadius: 4),
                          ],
                        ),
                      ),
                    ),
                    if (item.tname.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white12,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          item.tname,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  FormatUtils.safeText(item.title, item.bvid),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    height: 1.4,
                    shadows: [Shadow(color: Colors.black45, blurRadius: 4)],
                  ),
                ),
                const SizedBox(height: 10),
                if (isActive) _buildSlimScrubber(),
              ],
            ),
          ),
        ),
      ],
      ),
    );
  }

  Widget _buildRightActionRail(VideoItem current) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // UP Avatar + Follow badge
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: BiliAvatar(
                url: current.ownerFace,
                radius: 22,
                onTap: () => AppNavigator.openSpace(
                  context,
                  current.ownerMid,
                  uname: current.ownerName,
                ),
              ),
            ),
            Positioned(
              bottom: -7,
              child: BiliPressScale(
                semanticLabel: _following ? '已关注 UP 主' : '关注 UP 主',
                onTap: _toggleFollow,
                child: AnimatedContainer(
                  duration: BiliMotion.resolveDuration(
                    context,
                    const Duration(milliseconds: 160),
                  ),
                  curve: BiliMotion.easeOut,
                  width: 21,
                  height: 21,
                  decoration: BoxDecoration(
                    color: _following
                        ? const Color(0xFF61666D)
                        : BiliTheme.biliPink,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.92),
                      width: 1.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: AnimatedSwitcher(
                    duration: BiliMotion.resolveDuration(
                      context,
                      const Duration(milliseconds: 160),
                    ),
                    switchInCurve: BiliMotion.easeOutExpo,
                    switchOutCurve: BiliMotion.easeOutExit,
                    transitionBuilder: (child, anim) {
                      if (BiliMotion.reduceMotion(context)) {
                        return FadeTransition(opacity: anim, child: child);
                      }
                      return FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.88, end: 1.0)
                              .animate(anim),
                          child: child,
                        ),
                      );
                    },
                    child: Icon(
                      _following ? Icons.check_rounded : Icons.add_rounded,
                      key: ValueKey(_following),
                      color: Colors.white,
                      size: 13,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        // 1:1 Synchronized Triple-Like Rail (Like + Coin + Favorite)
        BiliTripleSyncButton(
          tripleController: _tripleCtrl,
          role: BiliTripleRole.like,
          isPrimaryTrigger: true,
          layout: Axis.vertical,
          darkSurface: true,
          active: _liked,
          countLabel: FormatUtils.formatCount(
            (current.likeCount + _likeDelta).clamp(0, 999999999),
          ),
          activeColor: BiliTheme.biliPink,
          tooltip: '单击点赞 · 长按一键三连 (Q)',
          onTap: () => _toggleLike(),
          iconBuilder: (active, color, _) => BiliLikeVectorIcon(
            active: active,
            color: color,
            size: 21,
          ),
        ),
        const SizedBox(height: 14),
        BiliTripleSyncButton(
          tripleController: _tripleCtrl,
          role: BiliTripleRole.coin,
          layout: Axis.vertical,
          darkSurface: true,
          active: _coins > 0,
          countLabel: _coins > 0 ? '已投$_coins币' : '投币',
          activeColor: BiliTheme.biliPink,
          tooltip: '投币支持 UP 主',
          onTap: _quickCoin,
          iconBuilder: (active, color, flip) => BiliCoinVectorIcon(
            active: active,
            color: color,
            size: 21,
            flipAngle: flip,
          ),
        ),
        const SizedBox(height: 14),
        BiliTripleSyncButton(
          tripleController: _tripleCtrl,
          role: BiliTripleRole.favorite,
          layout: Axis.vertical,
          darkSurface: true,
          active: _favored,
          countLabel: _favored ? '已收藏' : '收藏',
          activeColor: BiliTheme.biliPink,
          tooltip: '收藏到默认收藏夹',
          onTap: _quickFavorite,
          iconBuilder: (active, color, _) => BiliStarVectorIcon(
            active: active,
            color: color,
            size: 21,
          ),
        ),
        const SizedBox(height: 14),
        _storyAction(
          iconWidget: BiliCommentVectorIcon(
            color: _showComments ? BiliTheme.biliBlue : Colors.white,
            size: 21,
          ),
          label: '评论',
          labelColor: _showComments ? BiliTheme.biliBlue : Colors.white,
          onTap: _toggleComments,
        ),
        const SizedBox(height: 14),
        _storyAction(
          iconWidget: const BiliShareVectorIcon(
            color: Colors.white,
            size: 21,
          ),
          label: '分享',
          onTap: () {
            Clipboard.setData(
              ClipboardData(
                text: 'https://www.bilibili.com/video/${current.bvid}',
              ),
            );
            _toast('视频链接已复制到剪贴板');
          },
        ),
        const SizedBox(height: 14),
        _storyAction(
          iconWidget: const BiliWidescreenIcon(
            active: false,
            color: Colors.white,
            size: 20,
          ),
          label: '详情',
          onTap: () {
            _releasePlayerForBackground();
            AppNavigator.openVideo(
              context,
              bvid: current.bvid,
              aid: _resolvedAid > 0 ? _resolvedAid : current.aid,
              cid: current.cid,
              title: current.title,
              cover: current.cover,
            );
          },
        ),
        const SizedBox(height: 16),
        // Up / Down quick switches with crisp Bilibili vector chevrons
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _circleNavBtn(
              up: true,
              tooltip: '上一个视频 (↑)',
              onTap: _currentIndex > 0 ? () => _goToPage(_currentIndex - 1) : null,
            ),
            const SizedBox(width: 6),
            _circleNavBtn(
              up: false,
              tooltip: '下一个视频 (↓)',
              onTap: _currentIndex + 1 < _feed.length
                  ? () => _goToPage(_currentIndex + 1)
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSlimScrubber() {
    return ValueListenableBuilder<Duration>(
      valueListenable: _duration,
      builder: (context, dur, _) {
        final maxMs = dur.inMilliseconds.toDouble();
        final safeMax = maxMs > 0 ? maxMs : 1.0;
        return ValueListenableBuilder<Duration>(
          valueListenable: _position,
          builder: (context, pos, _) {
            final val = (_scrubbing
                    ? _scrubValueMs
                    : pos.inMilliseconds.toDouble())
                .clamp(0.0, safeMax);
            final displayPos = Duration(milliseconds: val.round());
            return Row(
              children: [
                Text(
                  FormatUtils.formatDurationObj(displayPos),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2.5,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 5,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 10,
                      ),
                      activeTrackColor: BiliTheme.biliPink,
                      inactiveTrackColor: Colors.white24,
                      thumbColor: Colors.white,
                    ),
                    child: Slider(
                      min: 0,
                      max: safeMax,
                      value: val,
                      onChangeStart: (v) {
                        setState(() {
                          _scrubbing = true;
                          _scrubValueMs = v;
                        });
                      },
                      onChanged: (v) {
                        setState(() => _scrubValueMs = v);
                      },
                      onChangeEnd: (v) {
                        setState(() {
                          _scrubbing = false;
                          _scrubValueMs = v;
                        });
                        _player.seek(Duration(milliseconds: v.round()));
                      },
                    ),
                  ),
                ),
                Text(
                  FormatUtils.formatDurationObj(dur),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _storyAction({
    required Widget iconWidget,
    required String label,
    Color labelColor = Colors.white,
    required VoidCallback onTap,
  }) {
    return BiliPressScale(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.38),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
              ),
            ),
            alignment: Alignment.center,
            child: iconWidget,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: labelColor,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
              shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _circleNavBtn({
    required bool up,
    required String tooltip,
    required VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: BiliPressScale(
        semanticLabel: tooltip,
        enabled: enabled,
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: enabled ? 0.42 : 0.18),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: enabled ? 0.18 : 0.06),
            ),
          ),
          alignment: Alignment.center,
          child: _StoryNavChevronIcon(
            up: up,
            color: enabled ? Colors.white : Colors.white30,
            size: 16,
          ),
        ),
      ),
    );
  }
}

class _LikeBurstEntry {
  final int id;
  final Offset offset;
  final double angle;

  const _LikeBurstEntry({
    required this.id,
    required this.offset,
    required this.angle,
  });
}

/// Authentic Bilibili Pink Thumbs-Up concurrent multi-tap burst with `BiliMotion.popOut`
/// spring pop + pink/blue mini sparks, honoring `reduceMotion` cleanly (fade-only).
class _BiliLikeBurst extends StatefulWidget {
  final _LikeBurstEntry entry;
  final VoidCallback onFinished;

  const _BiliLikeBurst({
    super.key,
    required this.entry,
    required this.onFinished,
  });

  @override
  State<_BiliLikeBurst> createState() => _BiliLikeBurstState();
}

class _BiliLikeBurstState extends State<_BiliLikeBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 540),
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onFinished();
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (BiliMotion.reduceMotion(context)) {
        _ctrl.duration = const Duration(milliseconds: 240);
      }
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = BiliMotion.reduceMotion(context);
    const boxSize = 128.0;
    return Positioned(
      left: widget.entry.offset.dx - boxSize / 2,
      top: widget.entry.offset.dy - boxSize / 2,
      width: boxSize,
      height: boxSize,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) {
              final t = _ctrl.value;
              if (reduce) {
                final opacity = t < 0.22
                    ? (t / 0.22)
                    : (t < 0.62
                        ? 1.0
                        : (1.0 - (t - 0.62) / 0.38).clamp(0.0, 1.0));
                return Center(
                  child: Opacity(
                    opacity: opacity.clamp(0.0, 1.0),
                    child: const BiliLikeVectorIcon(
                      active: true,
                      color: BiliTheme.biliPink,
                      size: 64,
                    ),
                  ),
                );
              }

              final double scale;
              if (t < 0.36) {
                final p = BiliMotion.popOut.transform((t / 0.36).clamp(0.0, 1.0));
                scale = 0.56 + p * 0.62;
              } else {
                final p = BiliMotion.easeOut
                    .transform(((t - 0.36) / 0.64).clamp(0.0, 1.0));
                scale = 1.18 - p * 0.14;
              }
              final opacity = t < 0.58
                  ? 1.0
                  : (1.0 - (t - 0.58) / 0.42).clamp(0.0, 1.0);
              final dy = -BiliMotion.easeOut.transform(t) * 32.0;

              return Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _LikeBurstSparksPainter(progress: t),
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(0, dy),
                    child: Transform.scale(
                      scale: scale,
                      child: Transform.rotate(
                        angle: widget.entry.angle,
                        child: Opacity(
                          opacity: opacity,
                          child: const BiliLikeVectorIcon(
                            active: true,
                            color: BiliTheme.biliPink,
                            size: 66,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Paints alternating Bilibili pink & blue mini sparks radiating from a thumbs-up burst.
class _LikeBurstSparksPainter extends CustomPainter {
  final double progress;

  const _LikeBurstSparksPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.clamp(0.0, 1.0);
    if (t <= 0.02 || t >= 0.96) return;
    final eased = BiliMotion.easeOut.transform(t);
    final alpha = t < 0.20
        ? (t / 0.20)
        : (1.0 - (t - 0.20) / 0.76).clamp(0.0, 1.0);
    final center = Offset(size.width / 2, size.height / 2);

    // Subtle soft pink ring pulse
    final ringR = 18.0 + eased * 36.0;
    canvas.drawCircle(
      center,
      ringR,
      Paint()
        ..color = BiliTheme.biliPink.withValues(alpha: alpha * 0.26)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (2.6 * (1.0 - eased)).clamp(0.6, 2.6),
    );

    const sparkCount = 8;
    for (int i = 0; i < sparkCount; i++) {
      final angle = -math.pi / 2 + i * (2 * math.pi / sparkCount) + 0.18;
      final dist = 20.0 + eased * (i.isEven ? 38.0 : 30.0);
      final r = ((i.isEven ? 3.4 : 2.6) * (1.0 - eased * 0.65)).clamp(0.9, 3.6);
      final color = i.isEven ? BiliTheme.biliPink : BiliTheme.biliBlue;
      final pos = Offset(
        center.dx + math.cos(angle) * dist,
        center.dy + math.sin(angle) * dist - eased * 12.0,
      );
      canvas.drawCircle(
        pos,
        r,
        Paint()..color = color.withValues(alpha: alpha * 0.95),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LikeBurstSparksPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _StoryNavChevronIcon extends StatelessWidget {
  final bool up;
  final Color color;
  final double size;

  const _StoryNavChevronIcon({
    required this.up,
    required this.color,
    this.size = 16,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _StoryNavChevronPainter(up: up, color: color),
    );
  }
}

class _StoryNavChevronPainter extends CustomPainter {
  final bool up;
  final Color color;

  const _StoryNavChevronPainter({required this.up, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    if (up) {
      path
        ..moveTo(s * 0.22, s * 0.62)
        ..lineTo(s * 0.50, s * 0.34)
        ..lineTo(s * 0.78, s * 0.62);
    } else {
      path
        ..moveTo(s * 0.22, s * 0.38)
        ..lineTo(s * 0.50, s * 0.66)
        ..lineTo(s * 0.78, s * 0.38);
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _StoryNavChevronPainter oldDelegate) =>
      oldDelegate.up != up || oldDelegate.color != color;
}

/// Decisive Apple-like critically-tuned vertical story snap physics.
class _BiliStoryScrollPhysics extends PageScrollPhysics {
  const _BiliStoryScrollPhysics({super.parent});

  @override
  _BiliStoryScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _BiliStoryScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  SpringDescription get spring => SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 320.0,
        ratio: 0.96,
      );
}

/// Preserves touch/mouse/trackpad drag on the vertical Story PageView while hiding scrollbars.
class _BiliStoryScrollBehavior extends MaterialScrollBehavior {
  const _BiliStoryScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      };

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      child;
}
