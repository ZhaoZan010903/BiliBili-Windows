import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';
import '../../app.dart';
import '../../core/api/video_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_scroll.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../core/utils/video_link.dart';
import '../../models/user_models.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_comment_section.dart';
import '../../widgets/bili_icons.dart';
import '../../widgets/bili_window_controls.dart';
import '../auth/qr_login_dialog.dart';
import 'bili_video_player.dart';
import 'danmaku_overlay.dart';
import 'danmaku_timeline.dart';

enum _DmSortField { time, text, ctime }

class VideoDetailPage extends StatefulWidget {
  final String bvid;
  final int? initialAid;
  final int? initialCid;
  final VideoCue initialCue;
  final String? initialTitle;
  final String? initialCover;
  final int? targetRpid;
  final int? targetRootRpid;

  const VideoDetailPage({
    super.key,
    required this.bvid,
    this.initialAid,
    this.initialCid,
    this.initialCue = const VideoCue(),
    this.initialTitle,
    this.initialCover,
    this.targetRpid,
    this.targetRootRpid,
  });

  @override
  State<VideoDetailPage> createState() => _VideoDetailPageState();
}

class _VideoDetailPageState extends State<VideoDetailPage>
    with TickerProviderStateMixin, RouteAware {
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

  final GlobalKey<BiliVideoPlayerState> _playerKey = GlobalKey();
  final DanmakuController _danmakuController = DanmakuController();
  DanmakuTimeline? _timeline;
  DanmakuItem? _locatedDanmaku;
  bool _refreshingDanmaku = false;
  final TextEditingController _danmakuInput = TextEditingController();
  final FocusNode _danmakuFocus = FocusNode();
  final TextEditingController _dmSearchCtrl = TextEditingController();
  final FocusNode _dmSearchFocus = FocusNode();

  final ScrollController _mainScrollCtrl = BiliScrollController();
  final ScrollController _relatedScrollCtrl = BiliScrollController();
  final ScrollController _pagesScrollCtrl = BiliScrollController();
  final ScrollController _seasonScrollCtrl = BiliScrollController();
  final ScrollController _danmakuListScrollCtrl = BiliScrollController();

  final ValueNotifier<double> _tripleHoldProgressNotifier = ValueNotifier(0.0);
  final LayerLink _dmStyleLayerLink = LayerLink();
  OverlayEntry? _dmStyleOverlayEntry;
  final GlobalKey<_DmStylePopoverOverlayState> _dmStyleOverlayKey = GlobalKey();
  PageRoute<dynamic>? _subscribedRoute;
  bool _disposed = false;

  late final TabController _sideTabController;
  final _sidePanelKey = GlobalKey();
  int? _targetRpid;
  Timer? _dmSearchDebounce;
  final _votingDanmakus = <int>{};
  late final BiliTripleActionController _tripleCtrl;

  // Apple WWDC 2D Fluid PiP Spring Physics + Reveal Animation
  late final AnimationController _miniSpringX;
  late final AnimationController _miniSpringY;
  late final Listenable _miniSpringListenable;
  late final AnimationController _miniRevealCtrl;
  late final CurvedAnimation _miniRevealCurved;
  bool _miniSpringInitialized = false;
  bool _miniDragging = false;
  Offset _miniRawDragPos = Offset.zero;
  bool _wasFloatingMini = false;
  double _stageHeight = 460.0;

  late String _bvid;
  int? _fallbackAid;
  int _activeCid = 0;
  VideoCue _cue = const VideoCue();
  Duration? _initialPosition;
  String get _shareUrl {
    final part = _detail?.pages.where((p) => p.cid == _activeCid).firstOrNull?.page;
    return VideoCue.share(
      _bvid.isNotEmpty ? _bvid : 'av$_fallbackAid',
      part: part ?? _cue.part,
    );
  }
  VideoDetail? _detail;
  bool _loadingDetail = true;
  String? _detailError;

  PlayUrlResult? _playInfo;
  DashMediaStream? _activeVideoStream;
  DashMediaStream? _activeAudioStream;
  String? _videoUrl;
  String? _audioUrl;
  int _currentQn = 80;
  String _selectedCodec = 'AUTO';
  int? _selectedAudioId;
  bool _loadingStream = true;
  String? _streamError;

  List<DanmakuItem> _danmakus = const [];
  List<DanmakuItem> _filteredDanmakus = const [];
  String _dmSearchQuery = '';
  _DmSortField _dmSortField = _DmSortField.time;
  bool _dmSortAsc = true;
  final Set<int> _likedDmIds = {};

  List<double> _highEnergyCurve = const [];
  VideoShotData? _videoShot;
  PlayerV2Info _playerV2 = const PlayerV2Info();
  String _onlineTotal = '';

  // Monotonic async race-condition guards:
  // - _detailSeq guards video detail & relation fetches
  // - _mediaSeq increments ONLY on bvid/cid/part change (guards danmaku, shot, playerV2, curve, online)
  // - _streamSeq increments on stream/quality/retry fetches so quality swaps never drop danmaku/subtitles
  int _detailSeq = 0;
  int _mediaSeq = 0;
  int _streamSeq = 0;

  // Danmaku send style (bidirectionally synced with BiliVideoPlayer)
  int _dmSendMode = 1; // 1=scroll, 5=top, 4=bottom
  int _dmSendFontSize = 25; // 18=small, 25=standard
  int _dmSendColor = 0xFFFFFF;
  bool _sendingDanmaku = false;

  // Interactions
  bool _liked = false;
  int _coins = 0;
  bool _favored = false;
  bool _following = false;
  bool _watchLaterAdded = false;
  int _likeDelta = 0;
  int _coinDelta = 0;
  int _favDelta = 0;
  int _followDelta = 0;
  int _commentTotal = 0;
  bool _descExpanded = false;

  // Stage & Cinema Modes
  bool _isWidescreen = false;
  bool _isWebFullscreen = false;
  bool _isFullscreen = false;
  bool _lightsOff = false;
  bool _isPipMode = false;
  bool _scrolledPastPlayer = false;
  bool _miniPlayerDismissed = false;

  int _lastHeartbeatSec = 0;

  bool get _isFloatingMini =>
      !_isFullscreen &&
      !_isWebFullscreen &&
      !_lightsOff &&
      (_isPipMode || (_scrolledPastPlayer && !_miniPlayerDismissed));

  @override
  void initState() {
    super.initState();
    _bvid = widget.bvid;
    _fallbackAid = widget.initialAid;
    _activeCid = widget.initialCid ?? 0;
    _currentQn = AppState.instance.defaultQuality;
    _selectedCodec = AppState.instance.preferredCodec;
    _targetRpid = widget.targetRpid;
    _sideTabController = TabController(
      initialIndex: _targetRpid == null ? 0 : 1,
      length: 3,
      vsync: this,
      animationDuration: const Duration(milliseconds: 200),
    );
    _tripleCtrl = BiliTripleActionController(
      vsync: this,
      onShortTapLike: _onToggleLike,
      onTripleTriggered: _executeTripleLike,
      isAlreadyTripled: () => _liked && _coins > 0 && _favored,
    )..addListener(_onTripleCtrlChanged);

    _miniSpringX = AnimationController.unbounded(vsync: this);
    _miniSpringY = AnimationController.unbounded(vsync: this);
    _miniSpringListenable = Listenable.merge([_miniSpringX, _miniSpringY]);
    _miniRevealCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _miniRevealCurved = CurvedAnimation(
      parent: _miniRevealCtrl,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );

    _mainScrollCtrl.addListener(_onMainScroll);
    _dmSearchCtrl.addListener(_onDmSearchChanged);

    _cue = widget.initialCue;
    _loadVideo(_bvid, preferredCid: _activeCid, fallbackAid: _fallbackAid);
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
  void didPushNext() {
    _removeDmStyleOverlay();
  }

  @override
  void dispose() {
    _disposed = true;
    _timeline?.dispose();
    _detailSeq++;
    _mediaSeq++;
    _streamSeq++;
    if (_subscribedRoute != null) {
      appRouteObserver.unsubscribe(this);
      _subscribedRoute = null;
    }
    _removeDmStyleOverlay();
    _tripleCtrl.removeListener(_onTripleCtrlChanged);
    _mainScrollCtrl.removeListener(_onMainScroll);
    _dmSearchDebounce?.cancel();
    _dmSearchCtrl.removeListener(_onDmSearchChanged);
    _miniSpringX.dispose();
    _miniSpringY.dispose();
    _miniRevealCurved.dispose();
    _miniRevealCtrl.dispose();
    _tripleHoldProgressNotifier.dispose();
    _tripleCtrl.dispose();
    _sideTabController.dispose();
    _danmakuController.dispose();
    _danmakuInput.dispose();
    _danmakuFocus.dispose();
    _dmSearchCtrl.dispose();
    _dmSearchFocus.dispose();
    _mainScrollCtrl.dispose();
    _relatedScrollCtrl.dispose();
    _pagesScrollCtrl.dispose();
    _seasonScrollCtrl.dispose();
    _danmakuListScrollCtrl.dispose();
    super.dispose();
  }

  void _exitCinemaModes() {
    _removeDmStyleOverlay();
    if (_isFullscreen) {
      try {
        final win = WindowManager.instance.getCurrent();
        if (win != null && win.isFullScreen) {
          win.isFullScreen = false;
        }
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _isFullscreen = false;
        _isWebFullscreen = false;
        _lightsOff = false;
        _scrolledPastPlayer = false;
      });
    }
  }

  void _onTripleCtrlChanged() {
    final p = _tripleCtrl.holdProgress;
    if (_tripleHoldProgressNotifier.value != p) {
      _tripleHoldProgressNotifier.value = p;
    }
  }

  void _onMainScroll() {
    if (_dmStyleOverlayEntry != null) {
      _removeDmStyleOverlay();
    }
    if (!_mainScrollCtrl.hasClients || _isFullscreen || _isWebFullscreen) {
      return;
    }
    final offset = _mainScrollCtrl.offset;
    final enterThreshold = (_stageHeight * 0.88).clamp(240.0, 620.0);
    final exitThreshold =
        (enterThreshold - 72.0).clamp(160.0, enterThreshold - 24.0);
    if (!_scrolledPastPlayer && offset > enterThreshold) {
      setState(() => _scrolledPastPlayer = true);
    } else if (_scrolledPastPlayer && offset < exitThreshold) {
      setState(() {
        _scrolledPastPlayer = false;
        _miniPlayerDismissed = false;
      });
    }
  }

  void _onDmSearchChanged() {
    final q = _dmSearchCtrl.text.trim();
    _dmSearchDebounce?.cancel();
    if (q == _dmSearchQuery) return;
    void update() {
      if (!mounted) return;
      setState(() {
        _dmSearchQuery = q;
        _rebuildFilteredDanmakus();
      });
    }
    if (q.isEmpty || _danmakus.length < 500) {
      update();
    } else {
      _dmSearchDebounce = Timer(const Duration(milliseconds: 120), update);
    }
  }

  void _rebuildFilteredDanmakus() {
    final lower = _dmSearchQuery.toLowerCase();
    // VideoApi delivers time-ordered segments. Reuse them until a different
    // filter or order is requested, without sorting again on every refresh.
    if (lower.isEmpty && _dmSortField == _DmSortField.time && _dmSortAsc) {
      _filteredDanmakus = _danmakus;
      return;
    }
    final list = lower.isEmpty
        ? List<DanmakuItem>.from(_danmakus)
        : _danmakus
            .where((d) => d.text.toLowerCase().contains(lower))
            .toList();
    if (_dmSortField == _DmSortField.time) {
      _filteredDanmakus = _dmSortAsc ? list : list.reversed.toList();
      return;
    }
    list.sort((a, b) {
      final cmp = switch (_dmSortField) {
        _DmSortField.time => a.timeSec.compareTo(b.timeSec),
        _DmSortField.text => a.text.compareTo(b.text),
        _DmSortField.ctime => a.ctime.compareTo(b.ctime),
      };
      return _dmSortAsc ? cmp : -cmp;
    });
    _filteredDanmakus = list;
  }

  void _toggleDmSort(_DmSortField field) {
    setState(() {
      if (_dmSortField == field) {
        _dmSortAsc = !_dmSortAsc;
      } else {
        _dmSortField = field;
        _dmSortAsc = field != _DmSortField.ctime;
      }
      _rebuildFilteredDanmakus();
    });
  }

  void _switchVideo(String bvid, {int? aid, int? cid}) {
    _targetRpid = null;
    _cue = const VideoCue();
    _loadVideo(bvid, preferredCid: cid, fallbackAid: aid);
    if (_mainScrollCtrl.hasClients && _mainScrollCtrl.offset > 0) {
      unawaited(
        BiliSafeScroll.animateTo(
          context,
          _mainScrollCtrl,
          0,
          duration: const Duration(milliseconds: 220),
          curve: BiliMotion.easeOutExpo,
        ),
      );
    }
  }

  Future<void> _loadVideo(
    String bvid, {
    int? preferredCid,
    int? fallbackAid,
  }) async {
    final dSeq = ++_detailSeq;
    final mSeq = ++_mediaSeq;
    final sSeq = ++_streamSeq;
    _timeline?.dispose();
    _timeline = null;
    _locatedDanmaku = null;
    _refreshingDanmaku = false;
    _removeDmStyleOverlay();

    // Immediately clear stream URLs & PBP curve so BiliVideoPlayer never treats
    // a new video/episode as `sameMedia` or seeks to the old playback position.
    setState(() {
      _bvid = bvid;
      _initialPosition = null;
      _fallbackAid = fallbackAid;
      _detail = null;
      _loadingDetail = true;
      _detailError = null;
      _loadingStream = true;
      _streamError = null;
      _videoUrl = null;
      _audioUrl = null;
      _playInfo = null;
      _activeVideoStream = null;
      _activeAudioStream = null;
      _danmakus = const [];
      _filteredDanmakus = const [];
      _likedDmIds.clear();
      _votingDanmakus.clear();
      _highEnergyCurve = const [];
      _videoShot = null;
      _playerV2 = const PlayerV2Info();
      _onlineTotal = '';
      _liked = false;
      _coins = 0;
      _favored = false;
      _following = false;
      _watchLaterAdded = false;
      _likeDelta = 0;
      _coinDelta = 0;
      _favDelta = 0;
      _followDelta = 0;
      _commentTotal = 0;
      _descExpanded = false;
      _lastHeartbeatSec = 0;
    });

    try {
      final detail = await VideoApi.fetchVideoDetail(
        bvid: bvid.isNotEmpty ? bvid : null,
        aid: bvid.isEmpty ? (fallbackAid ?? widget.initialAid) : null,
      );
      if (!mounted || dSeq != _detailSeq) return;
      final selection = _cue.resolve(
        pages: detail.pages, defaultCid: detail.cid, duration: detail.duration,
      );
      final explicitCid = preferredCid != null && preferredCid > 0;
      final cid = explicitCid ? preferredCid : selection.cid;
      final part = detail.pages.where((p) => p.cid == cid).firstOrNull;

      setState(() {
        _bvid = detail.bvid;
        _detail = detail;
        _activeCid = cid;
        _initialPosition = explicitCid ? null : selection.start;
        _commentTotal = detail.replyCount;
        _loadingDetail = false;
      });

      if (selection.missingPart && !explicitCid) {
        _toast('未找到链接中的分 P，已打开默认分 P');
      }
      if (_targetRpid != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || dSeq != _detailSeq || _targetRpid == null) return;
          final panel = _sidePanelKey.currentContext;
          // In compact layouts the tabs live below the video. Keep that
          // first jump free of the automatic floating player.
          if (panel == null || Scrollable.maybeOf(panel, axis: Axis.vertical) == null) return;
          _miniPlayerDismissed = true;
          Scrollable.ensureVisible(panel,
              duration: BiliMotion.resolveDuration(context, BiliMotion.drawer),
              curve: BiliMotion.easeOutExpo);
        });
      }
      _loadDanmaku(
        aid: detail.aid,
        cid: cid,
        durationSec: part?.duration ?? selection.duration,
        mediaSeq: mSeq,
      );
      await Future.wait([
        _loadStream(detail.bvid, cid, _currentQn, streamSeq: sSeq),
        _loadPlayerExtras(detail.bvid, cid, mediaSeq: mSeq),
        _loadRelationStatus(detail, seq: dSeq),
      ]);
    } catch (e) {
      if (!mounted || dSeq != _detailSeq) return;
      setState(() {
        _loadingDetail = false;
        _loadingStream = false;
        _detailError = FormatUtils.friendlyError(e, '视频信息加载失败，请稍后重试');
      });
    }
  }

  Future<void> _loadStream(
    String bvid,
    int cid,
    int qn, {
    int? streamSeq,
  }) async {
    final sSeq = streamSeq ?? ++_streamSeq;
    setState(() {
      _loadingStream = true;
      _streamError = null;
    });
    try {
      final info = await VideoApi.fetchPlayUrl(bvid: bvid, cid: cid, qn: qn);
      if (!mounted || sSeq != _streamSeq || bvid != _bvid || cid != _activeCid) {
        return;
      }
      _applySelectedStreams(info, qn);
    } catch (e) {
      if (!mounted || sSeq != _streamSeq || bvid != _bvid || cid != _activeCid) {
        return;
      }
      setState(() {
        _loadingStream = false;
        _streamError = FormatUtils.friendlyError(e, '获取视频流失败，请稍后重试');
      });
    }
  }

  void _onSelectQuality(int qn) {
    AppState.instance.setDefaultQuality(qn);
    final info = _playInfo;
    if (info != null && info.dashVideos.any((v) => v.id == qn)) {
      _applySelectedStreams(info, qn);
      return;
    }
    _loadStream(_bvid, _activeCid, qn);
  }

  Future<void> _onQualityBlocked(VideoQualityOption opt) async {
    if (opt.needLogin && !AppState.instance.isLoggedIn) {
      final targetBvid = _bvid;
      final targetCid = _activeCid;
      final ok = await _ensureLogin();
      if (ok && mounted && _bvid == targetBvid && _activeCid == targetCid) {
        AppState.instance.setDefaultQuality(opt.qn);
        _loadStream(targetBvid, targetCid, opt.qn);
      }
      return;
    }
    if (opt.needVip) {
      _toast('${opt.description} 需要哔哩哔哩大会员权限');
      return;
    }
    _toast('当前账号暂不支持切换到 ${opt.description}');
  }

  void _applySelectedStreams(PlayUrlResult info, int targetQn) {
    final dashVideo = info.pickVideoStream(
      targetQn,
      preferredCodec: _selectedCodec,
    );
    final dashAudio = info.pickAudioStream(preferredAudioId: _selectedAudioId);
    final vUrl = dashVideo?.baseUrl.isNotEmpty == true
        ? dashVideo!.baseUrl
        : info.fallbackDurl;

    if (vUrl == null || vUrl.isEmpty) {
      setState(() {
        _loadingStream = false;
        _streamError = '未获取到可用视频播放流（可能需要登录或切换画质）';
      });
      return;
    }

    setState(() {
      _playInfo = info;
      _activeVideoStream = dashVideo;
      _activeAudioStream = dashAudio;
      _currentQn = dashVideo?.id ?? info.currentQuality;
      _videoUrl = vUrl;
      _audioUrl = dashVideo != null ? dashAudio?.baseUrl : null;
      _loadingStream = false;
      _streamError = null;
    });
  }

  Future<void> _loadPlayerExtras(
    String bvid,
    int cid, {
    required int mediaSeq,
  }) async {
    await Future.wait([
      VideoApi.fetchVideoShot(bvid: bvid, cid: cid).then((shot) {
        if (mounted && mediaSeq == _mediaSeq) {
          setState(() => _videoShot = shot);
        }
      }),
      VideoApi.fetchPlayerV2(bvid: bvid, cid: cid).then((v2) {
        if (mounted && mediaSeq == _mediaSeq) {
          setState(() => _playerV2 = v2);
        }
      }),
      VideoApi.fetchOnlineTotal(bvid: bvid, cid: cid).then((online) {
        if (mounted && mediaSeq == _mediaSeq) {
          setState(() => _onlineTotal = online);
        }
      }),
      VideoApi.fetchHighEnergyCurve(bvid: bvid, cid: cid).then((curve) {
        if (mounted && mediaSeq == _mediaSeq) {
          setState(() => _highEnergyCurve = curve);
        }
      }),
    ]);
  }

  void _loadDanmaku({
    required int aid,
    required int cid,
    required int durationSec,
    required int mediaSeq,
  }) {
    _timeline?.dispose();
    _locatedDanmaku = null;
    _refreshingDanmaku = false;
    _timeline = DanmakuTimeline.forVideo(
      aid: aid,
      cid: cid,
      onBatch: (items) {
        if (!mounted || mediaSeq != _mediaSeq) return;
        setState(() {
          _danmakus = DanmakuTimeline.merge(_danmakus, items);
          _rebuildFilteredDanmakus();
        });
      },
    );
    _timeline!.follow(_initialPosition ?? Duration.zero, duration: durationSec);
  }

  Future<void> _refreshCurrentDanmaku() async {
    final timeline = _timeline;
    if (timeline == null || _refreshingDanmaku) return;
    setState(() => _refreshingDanmaku = true);
    final count = await timeline.refresh(_playerKey.currentState?.currentPosition ?? Duration.zero);
    if (!mounted || timeline != _timeline) return;
    setState(() => _refreshingDanmaku = false);
    _toast(count == 0 ? '未获取到弹幕，已保留列表' : '已更新当前时段弹幕');
  }

  void _locateDanmaku() {
    final position = _playerKey.currentState?.currentPosition ?? Duration.zero;
    if (_dmSortField != _DmSortField.time || !_dmSortAsc) {
      _dmSortField = _DmSortField.time;
      _dmSortAsc = true;
      _rebuildFilteredDanmakus();
    }
    final index = DanmakuTimeline.nearest(_filteredDanmakus, position);
    final item = index < 0 ? null : _filteredDanmakus[index];
    if (item == null || (item.timeSec - position.inSeconds).abs() > 15) {
      setState(() => _locatedDanmaku = null);
      _toast(_dmSearchQuery.isEmpty ? '当前时间点暂无弹幕' : '当前时间点没有匹配的弹幕');
      return;
    }
    setState(() => _locatedDanmaku = item);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_danmakuListScrollCtrl.hasClients || item != _locatedDanmaku) return;
      final scroll = _danmakuListScrollCtrl.position;
      final offset = (index * 34.0 + 17 - scroll.viewportDimension / 2)
          .clamp(0.0, scroll.maxScrollExtent);
      if (BiliMotion.reduceMotion(context)) {
        _danmakuListScrollCtrl.jumpTo(offset);
      } else {
        _danmakuListScrollCtrl.animateTo(offset, duration: BiliMotion.panel, curve: BiliMotion.easeOutExpo);
      }
    });
  }

  Future<void> _loadRelationStatus(
    VideoDetail detail, {
    required int seq,
  }) async {
    final rel = await VideoApi.fetchVideoRelationStatus(
      bvid: detail.bvid,
      aid: detail.aid,
      ownerMid: detail.ownerMid,
    );
    if (mounted && seq == _detailSeq) {
      setState(() {
        _liked = rel.liked;
        _coins = rel.coins;
        _favored = rel.favored;
        _following = rel.following;
      });
    }
  }

  Future<bool> _ensureLogin() async {
    if (AppState.instance.isLoggedIn) return true;
    final ok = await QrLoginDialog.show(context);
    return ok == true;
  }

  Future<void> _onToggleLike() async {
    final detail = _detail;
    if (detail == null) return;
    final targetBvid = detail.bvid;
    if (!await _ensureLogin()) return;
    if (!mounted || _bvid != targetBvid) return;
    final next = !_liked;
    final prevLiked = _liked;
    final prevDelta = _likeDelta;
    setState(() {
      _liked = next;
      _likeDelta += next ? 1 : -1;
    });
    try {
      await VideoApi.toggleLike(bvid: targetBvid, like: next);
    } catch (e) {
      if (!mounted) return;
      if (_bvid == targetBvid) {
        setState(() {
          _liked = prevLiked;
          _likeDelta = prevDelta;
        });
      }
      _toast(FormatUtils.friendlyError(e, '点赞操作失败，请稍后重试'), isError: true);
    }
  }

  /// Authentic Bilibili 1:1 One-Click Triple (`一键三连`) via official atomic API.
  Future<void> _executeTripleLike() async {
    final detail = _detail;
    if (_tripleCtrl.busy || detail == null) return;
    final targetBvid = detail.bvid;
    if (!await _ensureLogin()) return;
    if (!mounted || _bvid != targetBvid) return;

    _tripleCtrl.busy = true;

    final prevLiked = _liked;
    final prevCoins = _coins;
    final prevFavored = _favored;
    final prevLikeDelta = _likeDelta;
    final prevCoinDelta = _coinDelta;
    final prevFavDelta = _favDelta;

    final optimisticCoins = math.max(_coins, 2);
    setState(() {
      if (!_liked) {
        _liked = true;
        _likeDelta += 1;
      }
      if (optimisticCoins > _coins) {
        _coinDelta += optimisticCoins - _coins;
        _coins = optimisticCoins;
      }
      if (!_favored) {
        _favored = true;
        _favDelta += 1;
      }
    });

    try {
      final res = await VideoApi.tripleLike(bvid: targetBvid);
      if (!mounted || _bvid != targetBvid) return;
      final finalLiked = prevLiked || res.like;
      final finalCoins = math.max(
        prevCoins,
        res.coin ? math.max(res.multiply, 1) : prevCoins,
      );
      final finalFavored = prevFavored || res.fav;
      setState(() {
        _liked = finalLiked;
        _likeDelta = prevLikeDelta + (finalLiked && !prevLiked ? 1 : 0);
        _coins = finalCoins;
        _coinDelta = prevCoinDelta + (finalCoins - prevCoins);
        _favored = finalFavored;
        _favDelta = prevFavDelta + (finalFavored && !prevFavored ? 1 : 0);
      });
      _toast('一键三连成功！感谢支持 UP 主');
    } catch (e) {
      if (!mounted) return;
      if (_bvid == targetBvid) {
        setState(() {
          _liked = prevLiked;
          _coins = prevCoins;
          _favored = prevFavored;
          _likeDelta = prevLikeDelta;
          _coinDelta = prevCoinDelta;
          _favDelta = prevFavDelta;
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

  Future<void> _onCoinDialog() async {
    final detail = _detail;
    if (detail == null) return;
    final targetBvid = detail.bvid;
    if (!await _ensureLogin()) return;
    if (!mounted || _bvid != targetBvid) return;
    if (_coins >= 2) {
      _toast('该视频已投满 2 枚硬币');
      return;
    }
    int count = 1;
    bool alsoLike = true;
    final confirmed = await showBiliDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('给 UP 主投币支持'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ChoiceChip(
                    label: const Text('投 1 枚硬币'),
                    selected: count == 1,
                    onSelected: (_) => setLocal(() => count = 1),
                  ),
                  const SizedBox(width: 12),
                  ChoiceChip(
                    label: const Text('投 2 枚硬币'),
                    selected: count == 2,
                    onSelected: _coins == 0
                        ? (_) => setLocal(() => count = 2)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                dense: true,
                value: alsoLike,
                title: const Text('同时点赞该视频'),
                onChanged: (v) => setLocal(() => alsoLike = v ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认投币'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted || _bvid != targetBvid) return;
    try {
      await VideoApi.addCoin(
        bvid: targetBvid,
        multiply: count,
        alsoLike: alsoLike,
      );
      if (!mounted || _bvid != targetBvid) return;
      setState(() {
        _coins += count;
        _coinDelta += count;
        if (alsoLike && !_liked) {
          _liked = true;
          _likeDelta += 1;
        }
      });
      _toast('投币成功！');
    } catch (e) {
      if (mounted) {
        _toast(FormatUtils.friendlyError(e, '投币失败，请稍后重试'), isError: true);
      }
    }
  }

  Future<void> _onFavoriteDialog() async {
    final detail = _detail;
    if (detail == null) return;
    final targetBvid = detail.bvid;
    final targetAid = detail.aid;
    if (!await _ensureLogin()) return;
    if (!mounted || _bvid != targetBvid) return;
    final user = AppState.instance.currentUser;
    if (user == null) return;

    final favScrollCtrl = BiliScrollController();
    try {
      final folders = await VideoApi.fetchFavFoldersForVideo(
        mid: user.mid,
        aid: targetAid,
      );
      if (!mounted || _bvid != targetBvid) return;
      final selected =
          folders.where((f) => f.favState).map((f) => f.id).toSet();
      final initial = Set<int>.from(selected);

      final saved = await showBiliDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setLocal) => AlertDialog(
            title: const Text('添加到收藏夹'),
            content: SizedBox(
              width: 340,
              child: folders.isEmpty
                  ? const Text('暂无可用收藏夹')
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 340),
                      child: Scrollbar(
                        controller: favScrollCtrl,
                        thumbVisibility: folders.length > 5,
                        child: ListView.builder(
                          controller: favScrollCtrl,
                          shrinkWrap: true,
                          itemCount: folders.length,
                          itemBuilder: (context, index) {
                            final FavFolder f = folders[index];
                            return CheckboxListTile(
                              value: selected.contains(f.id),
                              title: Text(f.title),
                              subtitle: Text('${f.mediaCount} 个内容'),
                              onChanged: (v) {
                                setLocal(() {
                                  if (v == true) {
                                    selected.add(f.id);
                                  } else {
                                    selected.remove(f.id);
                                  }
                                });
                              },
                            );
                          },
                        ),
                      ),
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('保存'),
              ),
            ],
          ),
        ),
      );

      if (saved != true || !mounted || _bvid != targetBvid) return;
      final addIds = selected.difference(initial).toList();
      final delIds = initial.difference(selected).toList();
      if (addIds.isNotEmpty || delIds.isNotEmpty) {
        await VideoApi.dealFavorite(
          aid: targetAid,
          addFolderIds: addIds,
          delFolderIds: delIds,
        );
        if (!mounted || _bvid != targetBvid) return;
        final nextFav = selected.isNotEmpty;
        setState(() {
          if (nextFav != _favored) {
            _favDelta += nextFav ? 1 : -1;
          }
          _favored = nextFav;
        });
        _toast('收藏夹已更新');
      }
    } catch (e) {
      if (mounted) {
        _toast(
          FormatUtils.friendlyError(e, '获取收藏夹失败，请稍后重试'),
          isError: true,
        );
      }
    } finally {
      favScrollCtrl.dispose();
    }
  }

  Future<void> _onChargeDialog(VideoDetail detail) async {
    final action = await showBiliDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const BiliChargeVectorIcon(color: BiliTheme.biliPink, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '为 ${FormatUtils.safeText(detail.ownerName, 'UP 主')} 充电',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '桌面客户端暂不支持直接发起电池支付，你可以通过免费投币、一键三连或前往网页端个人空间支持 TA 的创作！',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: BiliTheme.biliPink.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    BiliAvatar(url: detail.ownerFace, radius: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            FormatUtils.safeText(detail.ownerName, 'UP 主'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            '${FormatUtils.formatCount((detail.ownerFans + _followDelta).clamp(0, 999999999))} 粉丝',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'copy'),
            child: const Text('复制充电主页链接'),
          ),
          if (_coins < 2)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'coin'),
              child: const Text('去投币支持'),
            )
          else
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('知道了'),
            ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'coin') {
      await _onCoinDialog();
    } else if (action == 'copy') {
      Clipboard.setData(
        ClipboardData(text: 'https://space.bilibili.com/${detail.ownerMid}'),
      );
      _toast('已复制 UP 主空间链接');
    }
  }

  Future<void> _onSetFollow(bool next) async {
    final detail = _detail;
    if (detail == null) return;
    final targetBvid = detail.bvid;
    final targetMid = detail.ownerMid;
    final ownerName = detail.ownerName;
    if (!await _ensureLogin()) return;
    if (!mounted || _bvid != targetBvid) return;
    final prev = _following;
    if (prev == next) return;
    setState(() {
      _following = next;
      _followDelta += next ? 1 : -1;
    });
    try {
      await VideoApi.modifyFollow(fid: targetMid, follow: next);
      if (!mounted) return;
      if (_bvid == targetBvid) {
        _toast(next ? '已关注 $ownerName' : '已取消关注');
      }
    } catch (e) {
      if (!mounted) return;
      if (_bvid == targetBvid) {
        setState(() {
          _following = prev;
          _followDelta += next ? -1 : 1;
        });
      }
      _toast(FormatUtils.friendlyError(e, '关注操作失败，请稍后重试'), isError: true);
    }
  }

  Future<void> _onLikeDanmaku(DanmakuItem item) async {
    if (item.dmid <= 0) {
      _toast('该弹幕暂不支持点赞');
      return;
    }
    final targetBvid = _bvid;
    final targetCid = _activeCid;
    if (!await _ensureLogin()) return;
    if (!mounted || _bvid != targetBvid || _activeCid != targetCid) return;
    if (!_votingDanmakus.add(item.dmid)) return;
    final seq = _mediaSeq;
    final nextLiked = !_likedDmIds.contains(item.dmid);
    void setLiked(bool liked) {
      setState(() {
        if (liked) {
          _likedDmIds.add(item.dmid);
        } else {
          _likedDmIds.remove(item.dmid);
        }
      });
    }

    setLiked(nextLiked);
    try {
      await VideoApi.likeDanmaku(cid: targetCid, dmid: item.dmid, like: nextLiked);
      if (mounted && seq == _mediaSeq) {
        _toast(nextLiked ? '已点赞弹幕' : '已取消弹幕点赞');
      }
    } catch (e) {
      if (!mounted || seq != _mediaSeq) return;
      setLiked(!nextLiked);
      _toast(FormatUtils.friendlyError(e, '弹幕点赞失败'), isError: true);
    } finally {
      if (seq == _mediaSeq) _votingDanmakus.remove(item.dmid);
    }
  }

  void _onBlockDanmakuSender(String midHash) {
    final trimmed = midHash.trim();
    if (trimmed.isEmpty) return;
    final cur = AppState.instance.danmakuSettings;
    if (!cur.blockedMidHashes.contains(trimmed)) {
      AppState.instance.updateDanmakuSettings(
        cur.copyWith(blockedMidHashes: [...cur.blockedMidHashes, trimmed]),
      );
    }
    _toast('已屏蔽该发送者的弹幕');
  }

  Future<void> _sendDanmakuPayload({
    required String text,
    required int color,
    required int mode,
    int? fontSize,
    bool showToastOnResult = true,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw Exception('请输入弹幕内容');
    }
    final detail = _detail;
    final targetCid = _activeCid;
    if (detail == null || targetCid <= 0) {
      throw Exception('当前视频暂不支持发送弹幕');
    }
    final targetBvid = detail.bvid;
    if (!await _ensureLogin()) {
      throw Exception('请先登录哔哩哔哩账号后再发送弹幕');
    }
    if (!mounted) {
      throw Exception('页面已关闭');
    }
    if (_bvid != targetBvid || _activeCid != targetCid) {
      throw Exception('视频已切换，请重新发送');
    }

    final pos = _playerKey.currentState?.currentPosition ?? Duration.zero;
    final resolvedSize = fontSize ?? _dmSendFontSize;
    final rgb = color & 0xFFFFFF;
    try {
      await VideoApi.sendDanmaku(
        oid: targetCid,
        bvid: targetBvid,
        msg: trimmed,
        progressMs: pos.inMilliseconds,
        mode: mode,
        color: rgb,
        fontsize: resolvedSize,
      );
      if (!mounted || _bvid != targetBvid || _activeCid != targetCid) return;
      final newItem = DanmakuItem(
        timeSec: pos.inMilliseconds / 1000.0,
        mode: mode,
        fontSize: resolvedSize.toDouble(),
        color: 0xFF000000 | rgb,
        text: trimmed,
        isSelf: true,
        weight: 10,
        ctime: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      );
      _danmakuController.addInstantDanmaku(newItem);
      setState(() {
        // The list is already ordered. Insert after equal timestamps.
        var low = 0;
        var high = _danmakus.length;
        while (low < high) {
          final mid = (low + high) ~/ 2;
          if (_danmakus[mid].timeSec <= newItem.timeSec) {
            low = mid + 1;
          } else {
            high = mid;
          }
        }
        _danmakus = List<DanmakuItem>.of(_danmakus)..insert(low, newItem);
        _rebuildFilteredDanmakus();
      });
      if (showToastOnResult) {
        _toast('弹幕发送成功');
      }
    } catch (e) {
      if (showToastOnResult && mounted) {
        _toast(
          FormatUtils.friendlyError(e, '发送弹幕失败，请稍后重试'),
          isError: true,
        );
      }
      rethrow;
    }
  }

  Future<void> _onSendDanmakuBar() async {
    final text = _danmakuInput.text.trim();
    if (text.isEmpty || _sendingDanmaku) return;
    setState(() => _sendingDanmaku = true);
    try {
      await _sendDanmakuPayload(
        text: text,
        color: _dmSendColor,
        mode: _dmSendMode,
        fontSize: _dmSendFontSize,
        showToastOnResult: true,
      );
      if (mounted && _danmakuInput.text.trim() == text) _danmakuInput.clear();
    } catch (_) {
      // Preserve user input on login cancel or API error!
    } finally {
      if (mounted) setState(() => _sendingDanmaku = false);
    }
  }

  Future<void> _sendDanmakuFromPlayer(String text, int color, int mode) {
    return _sendDanmakuPayload(
      text: text,
      color: color,
      mode: mode,
      fontSize: _dmSendFontSize,
      showToastOnResult: false,
    );
  }

  Future<void> _sendDanmakuFromPlayerEx(
    String text,
    int color,
    int mode,
    int fontSize,
  ) {
    return _sendDanmakuPayload(
      text: text,
      color: color,
      mode: mode,
      fontSize: fontSize,
      showToastOnResult: false,
    );
  }

  void _onPositionTick(Duration pos) {
    final detail = _detail;
    if (detail == null) return;
    _timeline?.follow(pos);
    final sec = pos.inSeconds;
    if ((sec - _lastHeartbeatSec).abs() >= 15) {
      _lastHeartbeatSec = sec;
      VideoApi.reportHeartbeat(
        aid: detail.aid,
        cid: _activeCid,
        playedTimeSec: sec,
      );
    }
  }

  ({
    List<({String title, String subtitle})> episodes,
    int currentIndex,
    ValueChanged<int>? onSelect,
  }) _resolvePlayerEpisodes() {
    final detail = _detail;
    if (detail == null) {
      return (episodes: const [], currentIndex: 0, onSelect: null);
    }
    if (detail.pages.length > 1) {
      final idx = detail.pages.indexWhere((p) => p.cid == _activeCid);
      return (
        episodes: detail.pages
            .map(
              (p) => (
                title: 'P${p.page} ${p.part}',
                subtitle: FormatUtils.formatDuration(p.duration),
              ),
            )
            .toList(),
        currentIndex: idx < 0 ? 0 : idx,
        onSelect: (i) {
          if (i >= 0 && i < detail.pages.length) {
            _switchPart(detail.pages[i]);
          }
        },
      );
    }
    final season = detail.ugcSeason;
    if (season != null && season.episodes.length > 1) {
      final idx = season.episodes.indexWhere((e) => e.bvid == _bvid);
      return (
        episodes: season.episodes
            .map(
              (ep) => (
                title: ep.title,
                subtitle: FormatUtils.formatDuration(ep.duration),
              ),
            )
            .toList(),
        currentIndex: idx < 0 ? 0 : idx,
        onSelect: (i) {
          if (i >= 0 && i < season.episodes.length) {
            final ep = season.episodes[i];
            if (ep.bvid.isNotEmpty && ep.bvid != _bvid) {
              _switchVideo(ep.bvid, aid: ep.aid, cid: ep.cid);
            }
          }
        },
      );
    }
    return (episodes: const [], currentIndex: 0, onSelect: null);
  }

  bool get _hasPrevEpisode {
    final detail = _detail;
    if (detail == null) return false;
    if (detail.pages.length > 1) {
      final idx = detail.pages.indexWhere((p) => p.cid == _activeCid);
      if (idx > 0) return true;
    }
    final season = detail.ugcSeason;
    if (season != null && season.episodes.length > 1) {
      final idx = season.episodes.indexWhere((e) => e.bvid == _bvid);
      if (idx > 0) return true;
    }
    return false;
  }

  String? get _nextEpisodeTitle {
    final detail = _detail;
    if (detail == null) return null;
    if (detail.pages.length > 1) {
      final idx = detail.pages.indexWhere((p) => p.cid == _activeCid);
      if (idx >= 0 && idx + 1 < detail.pages.length) {
        final next = detail.pages[idx + 1];
        return 'P${next.page} ${next.part}';
      }
    }
    final season = detail.ugcSeason;
    if (season != null && season.episodes.length > 1) {
      final idx = season.episodes.indexWhere((e) => e.bvid == _bvid);
      if (idx >= 0 && idx + 1 < season.episodes.length) {
        return season.episodes[idx + 1].title;
      }
    }
    if (detail.related.isNotEmpty) {
      return detail.related.first.title;
    }
    return null;
  }

  bool get _hasNextEpisode => _nextEpisodeTitle != null;

  void _goPrevEpisode() {
    final detail = _detail;
    if (detail == null) return;
    if (detail.pages.length > 1) {
      final idx = detail.pages.indexWhere((p) => p.cid == _activeCid);
      if (idx > 0) {
        _switchPart(detail.pages[idx - 1]);
        return;
      }
    }
    final season = detail.ugcSeason;
    if (season != null && season.episodes.length > 1) {
      final idx = season.episodes.indexWhere((e) => e.bvid == _bvid);
      if (idx > 0) {
        final ep = season.episodes[idx - 1];
        _switchVideo(ep.bvid, aid: ep.aid, cid: ep.cid);
      }
    }
  }

  void _goNextEpisode() {
    final detail = _detail;
    if (detail == null) return;
    if (detail.pages.length > 1) {
      final idx = detail.pages.indexWhere((p) => p.cid == _activeCid);
      if (idx >= 0 && idx + 1 < detail.pages.length) {
        _switchPart(detail.pages[idx + 1]);
        return;
      }
    }
    final season = detail.ugcSeason;
    if (season != null && season.episodes.length > 1) {
      final idx = season.episodes.indexWhere((e) => e.bvid == _bvid);
      if (idx >= 0 && idx + 1 < season.episodes.length) {
        final ep = season.episodes[idx + 1];
        _switchVideo(ep.bvid, aid: ep.aid, cid: ep.cid);
        return;
      }
    }
    if (detail.related.isNotEmpty) {
      final next = detail.related.first;
      _switchVideo(next.bvid, aid: next.aid, cid: next.cid);
    }
  }

  void _onVideoCompleted() {
    if (!AppState.instance.autoNextPart) return;
    if (_hasNextEpisode) {
      _goNextEpisode();
    }
  }

  void _switchPart(VideoPage page) {
    if (page.cid == _activeCid) return;
    _cue = const VideoCue();
    _initialPosition = null;
    final mSeq = ++_mediaSeq;
    final sSeq = ++_streamSeq;
    _removeDmStyleOverlay();

    // Clear URLs & PBP immediately so BiliVideoPlayer never reuses old stream timestamp
    setState(() {
      _activeCid = page.cid;
      _videoUrl = null;
      _audioUrl = null;
      _playInfo = null;
      _activeVideoStream = null;
      _activeAudioStream = null;
      _highEnergyCurve = const [];
      _videoShot = null;
      _playerV2 = const PlayerV2Info();
      _danmakus = const [];
      _filteredDanmakus = const [];
      _likedDmIds.clear();
      _votingDanmakus.clear();
      _lastHeartbeatSec = 0;
    });
    _loadStream(_bvid, page.cid, _currentQn, streamSeq: sSeq);
    _loadDanmaku(
      aid: _detail?.aid ?? 0,
      cid: page.cid,
      durationSec: page.duration,
      mediaSeq: mSeq,
    );
    _loadPlayerExtras(_bvid, page.cid, mediaSeq: mSeq);
  }

  void _togglePipMode() {
    _removeDmStyleOverlay();
    if (_isFloatingMini) {
      _restoreFromMiniPlayer();
    } else {
      setState(() {
        _isPipMode = true;
        _miniPlayerDismissed = false;
        _lightsOff = false;
      });
    }
  }

  void _restoreFromMiniPlayer() {
    setState(() {
      _isPipMode = false;
      if (_scrolledPastPlayer) {
        _miniPlayerDismissed = true;
      }
    });
    if (_mainScrollCtrl.hasClients && _mainScrollCtrl.offset > 0) {
      unawaited(
        BiliSafeScroll.animateTo(
          context,
          _mainScrollCtrl,
          0,
          duration: const Duration(milliseconds: 240),
          curve: BiliMotion.easeOutExpo,
        ),
      );
    }
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    BiliToast.show(context, msg, isError: isError);
  }

  // ---------------------------------------------------------------------------
  // Inline Anchored Danmaku Style Popover (A) — 165ms easeOutExpo + Esc dismiss
  // ---------------------------------------------------------------------------
  void _removeDmStyleOverlay() {
    final e = _dmStyleOverlayEntry;
    _dmStyleOverlayEntry = null;
    e?.remove();
  }

  void _dismissDmStyleOverlayAnimated() {
    final state = _dmStyleOverlayKey.currentState;
    if (state != null) {
      state.dismissAnimated(_removeDmStyleOverlay);
    } else {
      _removeDmStyleOverlay();
    }
  }

  void _toggleDmStylePopover() {
    if (_dmStyleOverlayEntry != null) {
      _dismissDmStyleOverlayAnimated();
      return;
    }
    final overlay = Overlay.of(context);
    final entry = OverlayEntry(
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        return _DmStylePopoverOverlay(
          key: _dmStyleOverlayKey,
          link: _dmStyleLayerLink,
          onDismiss: _dismissDmStyleOverlayAnimated,
          child: Container(
            width: 288,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xF5212328) : Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isDark
                    ? BiliTheme.darkDivider
                    : BiliTheme.lightDivider,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '字号',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _styleOptionChip(
                      label: '小',
                      selected: _dmSendFontSize == 18,
                      onTap: () {
                        setState(() => _dmSendFontSize = 18);
                        _dmStyleOverlayEntry?.markNeedsBuild();
                      },
                    ),
                    const SizedBox(width: 8),
                    _styleOptionChip(
                      label: '标准',
                      selected: _dmSendFontSize == 25,
                      onTap: () {
                        setState(() => _dmSendFontSize = 25);
                        _dmStyleOverlayEntry?.markNeedsBuild();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  '模式',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    _styleOptionChip(
                      label: '滚动',
                      selected: _dmSendMode == 1,
                      onTap: () {
                        setState(() => _dmSendMode = 1);
                        _dmStyleOverlayEntry?.markNeedsBuild();
                      },
                    ),
                    _styleOptionChip(
                      label: '顶部',
                      selected: _dmSendMode == 5,
                      onTap: () {
                        setState(() => _dmSendMode = 5);
                        _dmStyleOverlayEntry?.markNeedsBuild();
                      },
                    ),
                    _styleOptionChip(
                      label: '底部',
                      selected: _dmSendMode == 4,
                      onTap: () {
                        setState(() => _dmSendMode = 4);
                        _dmStyleOverlayEntry?.markNeedsBuild();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  '颜色',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  children: _biliDmColors.map((hex) {
                    final selected = _dmSendColor == hex;
                    return MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() => _dmSendColor = hex);
                          _dmStyleOverlayEntry?.markNeedsBuild();
                        },
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: Color(0xFF000000 | hex),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? BiliTheme.biliBlue
                                  : Colors.grey.withValues(alpha: 0.45),
                              width: selected ? 2.4 : 1,
                            ),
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
      },
    );
    _dmStyleOverlayEntry = entry;
    overlay.insert(entry);
  }

  Widget _styleOptionChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? BiliTheme.biliBlue
                : (isDark ? BiliTheme.darkFill : BiliTheme.lightFill),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected
                  ? Colors.white
                  : Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Lights-Off Scrim Helper (keeps BiliVideoPlayer bright!)
  // ---------------------------------------------------------------------------
  Widget _wrapLightsOffScrim({
    required Widget child,
    bool showLightsOnPill = false,
  }) {
    final dur = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 200),
    );
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !_lightsOff,
            child: AnimatedOpacity(
              opacity: _lightsOff ? 1.0 : 0.0,
              duration: dur,
              curve: BiliMotion.easeOutExpo,
              child: MouseRegion(
                cursor: _lightsOff
                    ? SystemMouseCursors.click
                    : MouseCursor.defer,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _lightsOff = false),
                  child: Container(
                    color: const Color(0xD808090B),
                    alignment: showLightsOnPill ? Alignment.topRight : null,
                    padding: showLightsOnPill ? const EdgeInsets.all(16) : null,
                    child: showLightsOnPill
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.18),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.wb_sunny_outlined,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  '点击任意暗处开灯',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMiniPlayerPlaceholder(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141518) : const Color(0xFF18191C),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BiliPipIcon(active: true, color: BiliTheme.biliBlue, size: 32),
            const SizedBox(height: 10),
            const Text(
              '正在小窗播放中',
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            BiliPressScale(
              child: FilledButton(
                onPressed: _restoreFromMiniPlayer,
                style: FilledButton.styleFrom(
                  backgroundColor: BiliTheme.biliBlue,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  minimumSize: const Size(0, 32),
                ),
                child: const Text('恢复大屏播放'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _snapMiniPlayerToCorner(
    Velocity velocity, {
    required double minX,
    required double maxX,
    required double minY,
    required double maxY,
  }) {
    final vel = velocity.pixelsPerSecond;
    final curX = _miniSpringX.value;
    final curY = _miniSpringY.value;
    final projected = Offset(
      curX + BiliMotion.projectMomentum(vel.dx),
      curY + BiliMotion.projectMomentum(vel.dy),
    );
    final corners = [
      Offset(minX, minY),
      Offset(maxX, minY),
      Offset(minX, maxY),
      Offset(maxX, maxY),
    ];
    Offset target = corners.last;
    double bestDistSq = double.infinity;
    for (final c in corners) {
      final d = (c - projected).distanceSquared;
      if (d < bestDistSq) {
        bestDistSq = d;
        target = c;
      }
    }

    if (BiliMotion.reduceMotion(context)) {
      _miniSpringX.value = target.dx;
      _miniSpringY.value = target.dy;
      return;
    }

    _miniSpringX.animateWith(
      SpringSimulation(
        BiliMotion.springFluid,
        curX,
        target.dx,
        vel.dx.clamp(-3200.0, 3200.0),
      ),
    );
    _miniSpringY.animateWith(
      SpringSimulation(
        BiliMotion.springFluid,
        curY,
        target.dy,
        vel.dy.clamp(-3200.0, 3200.0),
      ),
    );
  }

  Widget _buildFloatingMiniWindow(BoxConstraints viewport) {
    const double winW = 356;
    const double headerH = 28;
    const double videoH = 200;
    const double winH = headerH + videoH;
    const double margin = 16.0;
    final minX = margin;
    final minY = margin;
    final maxX = math.max(margin, viewport.maxWidth - winW - margin);
    final maxY = math.max(margin, viewport.maxHeight - winH - margin);

    if (!_miniSpringInitialized) {
      _miniSpringX.value = maxX;
      _miniSpringY.value = maxY;
      _miniSpringInitialized = true;
    } else if (!_miniDragging &&
        !_miniSpringX.isAnimating &&
        !_miniSpringY.isAnimating) {
      final clampedX = _miniSpringX.value.clamp(minX, maxX);
      final clampedY = _miniSpringY.value.clamp(minY, maxY);
      if (_miniSpringX.value != clampedX) _miniSpringX.value = clampedX;
      if (_miniSpringY.value != clampedY) _miniSpringY.value = clampedY;
    }

    final reduce = BiliMotion.reduceMotion(context);
    double applyBounds(double raw, double lo, double hi, double dim) {
      if (raw < lo) return lo + BiliMotion.rubberband(raw - lo, dim);
      if (raw > hi) return hi + BiliMotion.rubberband(raw - hi, dim);
      return raw;
    }

    final miniCard = RepaintBoundary(
      child: AnimatedBuilder(
        animation: _miniRevealCurved,
        builder: (context, child) {
          final t = _miniRevealCurved.value.clamp(0.0, 1.0);
          return Opacity(
            opacity: t,
            child: reduce
                ? child
                : Transform.scale(
                    scale: 0.93 + 0.07 * t,
                    alignment: Alignment.bottomRight,
                    child: child,
                  ),
          );
        },
        child: Material(
          color: Colors.transparent,
          elevation: 14,
          borderRadius: BorderRadius.circular(8),
          shadowColor: Colors.black.withValues(alpha: 0.48),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF141518),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              ),
              child: Column(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (_) {
                      _miniSpringX.stop();
                      _miniSpringY.stop();
                      _miniRawDragPos = Offset(
                        _miniSpringX.value,
                        _miniSpringY.value,
                      );
                      setState(() => _miniDragging = true);
                    },
                    onPanUpdate: (details) {
                      _miniRawDragPos += details.delta;
                      _miniSpringX.value = applyBounds(
                        _miniRawDragPos.dx,
                        minX,
                        maxX,
                        winW,
                      );
                      _miniSpringY.value = applyBounds(
                        _miniRawDragPos.dy,
                        minY,
                        maxY,
                        winH,
                      );
                    },
                    onPanEnd: (details) {
                      setState(() => _miniDragging = false);
                      _snapMiniPlayerToCorner(
                        details.velocity,
                        minX: minX,
                        maxX: maxX,
                        minY: minY,
                        maxY: maxY,
                      );
                    },
                    onPanCancel: () {
                      setState(() => _miniDragging = false);
                      _snapMiniPlayerToCorner(
                        Velocity.zero,
                        minX: minX,
                        maxX: maxX,
                        minY: minY,
                        maxY: maxY,
                      );
                    },
                    child: MouseRegion(
                      cursor: _miniDragging
                          ? SystemMouseCursors.grabbing
                          : SystemMouseCursors.grab,
                      child: Container(
                        height: headerH,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        color: const Color(0xFF1B1D22),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.drag_indicator_rounded,
                              size: 14,
                              color: Colors.white54,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                FormatUtils.safeText(
                                  _detail?.title ?? widget.initialTitle,
                                  '小窗播放',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Tooltip(
                              message: '回到大屏',
                              child: InkWell(
                                onTap: _restoreFromMiniPlayer,
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.open_in_full_rounded,
                                    size: 14,
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Tooltip(
                              message: '关闭小窗',
                              child: InkWell(
                                onTap: () => setState(() {
                                  _isPipMode = false;
                                  if (_scrolledPastPlayer) {
                                    _miniPlayerDismissed = true;
                                  }
                                }),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: winW,
                    height: videoH,
                    child: _buildPlayer(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _miniSpringListenable,
      builder: (context, child) {
        return Positioned(
          left: _miniSpringX.value,
          top: _miniSpringY.value,
          width: winW,
          height: winH,
          child: child!,
        );
      },
      child: miniCard,
    );
  }

  Widget _buildStagePlayerSlot(ThemeData theme) {
    final child = _isFloatingMini
        ? _buildMiniPlayerPlaceholder(theme)
        : _buildPlayer();
    return Container(
      decoration: _lightsOff
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.72),
                  blurRadius: 32,
                  spreadRadius: 4,
                ),
              ],
            )
          : null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = _detail;
    final floatingNow = _isFloatingMini;
    if (floatingNow != _wasFloatingMini) {
      _wasFloatingMini = floatingNow;
      if (floatingNow) {
        if (BiliMotion.reduceMotion(context)) {
          _miniRevealCtrl.value = 1.0;
        } else {
          _miniRevealCtrl.forward(from: 0.0);
        }
      } else {
        _miniRevealCtrl.value = 0.0;
      }
    }

    final inCinemaMode = _isFullscreen || _isWebFullscreen || _lightsOff;
    if (_isFullscreen || _isWebFullscreen) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _exitCinemaModes();
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: _buildPlayer(),
        ),
      );
    }

    final cinemaDur = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 200),
    );

    return PopScope(
      canPop: !inCinemaMode,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _exitCinemaModes();
      },
      child: Scaffold(
        backgroundColor: _lightsOff
            ? const Color(0xFF0A0B0E)
            : theme.scaffoldBackgroundColor,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight),
          child: Stack(
            children: [
              BiliWindowAppBar(
                titleSpacing: 0,
                title: Text(
                  FormatUtils.safeText(
                    detail?.title ?? widget.initialTitle ?? _bvid,
                    _bvid,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                actions: [
                  IconButton(
                    tooltip: '复制视频链接',
                    icon: const Icon(Icons.link_rounded, size: 20),
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(
                          text: _shareUrl,
                        ),
                      );
                      _toast('已复制视频链接');
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ),
              Positioned.fill(
                right: BiliWindowControls.width,
                child: IgnorePointer(
                  ignoring: !_lightsOff,
                  child: AnimatedOpacity(
                    opacity: _lightsOff ? 1.0 : 0.0,
                    duration: cinemaDur,
                    curve: BiliMotion.easeOutExpo,
                    child: MouseRegion(
                      cursor: _lightsOff
                          ? SystemMouseCursors.click
                          : MouseCursor.defer,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _lightsOff = false),
                        child: Container(color: const Color(0xD808090B)),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        body: _loadingDetail && detail == null
            ? const Center(
                child: BiliTvLoadingIndicator(size: 46, label: '正在加载视频详情...'),
              )
            : _detailError != null && detail == null
                ? BiliEmptyStateIllustration(
                    type: BiliEmptyIllustrationType.networkError,
                    message: _detailError!,
                    actionLabel: '重试',
                    onAction: () => _loadVideo(_bvid, fallbackAid: _fallbackAid),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 980;
                      final panelWidth = (constraints.maxWidth * 0.315).clamp(402.0, 496.0);
                      if (!isWide) {
                        _stageHeight =
                            (constraints.maxWidth * 9 / 16).clamp(220.0, 620.0);
                      } else if (_isWidescreen) {
                        final maxStageHeight =
                            (constraints.maxHeight * 0.72).clamp(360.0, 680.0);
                        _stageHeight = math
                            .min(
                              maxStageHeight,
                              math.max(320.0, constraints.maxWidth - 40) *
                                  9 /
                                  16,
                            )
                            .clamp(280.0, 680.0);
                      } else {
                        final leftW =
                            math.max(320.0, constraints.maxWidth - panelWidth - 36);
                        _stageHeight = (leftW * 9 / 16).clamp(260.0, 680.0);
                      }

                      Widget content;

                    if (!isWide) {
                      content = Scrollbar(
                        controller: _mainScrollCtrl,
                        child: SingleChildScrollView(
                          controller: _mainScrollCtrl,
                          padding: const EdgeInsets.only(bottom: 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              AspectRatio(
                                aspectRatio: 16 / 9,
                                child: _isFloatingMini
                                    ? _buildMiniPlayerPlaceholder(theme)
                                    : _buildPlayer(),
                              ),
                              _wrapLightsOffScrim(
                                showLightsOnPill: true,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      child: _buildDanmakuSendBar(theme),
                                    ),
                                    if (detail != null)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                        ),
                                        child: _buildVideoMetaSection(
                                          theme,
                                          detail,
                                        ),
                                      ),
                                    const SizedBox(height: 12),
                                    SizedBox(
                                      height: 580,
                                      child: _buildSidePanel(theme, detail),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    } else if (_isWidescreen) {
                      // Official Bilibili Web Widescreen Theater Mode (T)
                      final maxStageHeight =
                          (constraints.maxHeight * 0.72).clamp(360.0, 680.0);
                      content = Scrollbar(
                        controller: _mainScrollCtrl,
                        child: SingleChildScrollView(
                          controller: _mainScrollCtrl,
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: maxStageHeight,
                                  ),
                                  child: _buildStagePlayerSlot(theme),
                                ),
                              ),
                              _wrapLightsOffScrim(
                                showLightsOnPill: true,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _buildDanmakuSendBar(theme),
                                    const SizedBox(height: 12),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          flex: 7,
                                          child: detail != null
                                              ? _buildVideoMetaSection(
                                                  theme,
                                                  detail,
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                        const SizedBox(width: 20),
                                        SizedBox(
                                          width: 400,
                                          height: 660,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: theme.colorScheme.surface,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: theme.dividerColor,
                                              ),
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child:
                                                _buildSidePanel(theme, detail),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    } else {
                      content = Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 7,
                            child: Scrollbar(
                              controller: _mainScrollCtrl,
                              child: SingleChildScrollView(
                                controller: _mainScrollCtrl,
                                padding:
                                    const EdgeInsets.fromLTRB(20, 12, 16, 28),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _buildStagePlayerSlot(theme),
                                    _wrapLightsOffScrim(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          _buildDanmakuSendBar(theme),
                                          if (detail != null)
                                            _buildVideoMetaSection(
                                              theme,
                                              detail,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: panelWidth,
                            child: _wrapLightsOffScrim(
                              showLightsOnPill: true,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surface,
                                  border: Border(
                                    left: BorderSide(color: theme.dividerColor),
                                  ),
                                ),
                                child: _buildSidePanel(theme, detail),
                              ),
                            ),
                          ),
                        ],
                      );
                    }

                    return Stack(
                      children: [
                        content,
                        if (!_lightsOff)
                          Positioned(
                            right: 20,
                            bottom: _isFloatingMini ? 258 : 24,
                            child: BiliBackToTopButton(
                              controller: _mainScrollCtrl,
                            ),
                          ),
                        if (_isFloatingMini)
                          _buildFloatingMiniWindow(constraints),
                      ],
                    );
                  },
                ),
      ),
    );
  }

  Widget _buildPlayer() {
    final resumeMs = _initialPosition == null && _playerV2.lastPlayCid == _activeCid
        ? _playerV2.lastPlayTimeMs
        : 0;
    final epInfo = _resolvePlayerEpisodes();

    return BiliVideoPlayer(
      key: _playerKey,
      mediaKey: '$_bvid-$_activeCid',
      initialPosition: _initialPosition ?? Duration.zero,
      title: _detail?.title ?? widget.initialTitle ?? _bvid,
      videoUrl: _videoUrl,
      videoBackupUrls: _activeVideoStream?.backupUrls ?? const [],
      audioUrl: _audioUrl,
      audioBackupUrls: _activeAudioStream?.backupUrls ?? const [],
      loadingStream: _loadingStream,
      streamError: _streamError,
      qualities: _playInfo?.qualities ?? const [],
      currentQuality: _currentQn,
      onQualityChanged: _onSelectQuality,
      onQualityBlocked: _onQualityBlocked,
      availableCodecs:
          _playInfo?.availableCodecsForQuality(_currentQn) ?? const [],
      currentCodec: _selectedCodec,
      activeCodecDetail: _activeVideoStream?.codecs,
      activeVideoBitrate: _activeVideoStream?.bandwidth,
      activeVideoFps: _activeVideoStream?.frameRate,
      onCodecChanged: (codec) {
        setState(() => _selectedCodec = codec);
        AppState.instance.setPreferredCodec(codec);
        if (_playInfo != null) {
          _applySelectedStreams(_playInfo!, _currentQn);
        }
      },
      audioOptions: _playInfo?.sortedAudios ?? const [],
      currentAudioId: _activeAudioStream?.id,
      onAudioChanged: (audioId) {
        setState(() => _selectedAudioId = audioId);
        if (_playInfo != null) {
          _applySelectedStreams(_playInfo!, _currentQn);
        }
      },
      onRetry: () => _loadStream(_bvid, _activeCid, _currentQn),
      danmakus: _danmakus,
      danmakuController: _danmakuController,
      videoShot: _videoShot,
      chapters: _playerV2.chapters,
      subtitleTracks: _playerV2.subtitles,
      onlineTotal: _onlineTotal,
      resumeTimeMs: resumeMs,
      shareUrl: _shareUrl,
      hasPrevEpisode: _hasPrevEpisode,
      hasNextEpisode: _hasNextEpisode,
      onPrevEpisode: _goPrevEpisode,
      onNextEpisode: _goNextEpisode,
      nextEpisodeTitle: _nextEpisodeTitle,
      relatedVideos: _detail?.related ?? const [],
      onSelectRelatedVideo: (v) => _switchVideo(v.bvid, aid: v.aid, cid: v.cid),
      onPositionTick: _onPositionTick,
      onVideoCompleted: _onVideoCompleted,
      isWidescreen: _isWidescreen,
      onToggleWidescreen: (w) {
        _removeDmStyleOverlay();
        setState(() => _isWidescreen = w);
      },
      isWebFullscreen: _isWebFullscreen,
      onToggleWebFullscreen: (wf) {
        _removeDmStyleOverlay();
        setState(() {
          _isWebFullscreen = wf;
          _scrolledPastPlayer = false;
          if (wf) {
            _isFullscreen = false;
            _lightsOff = false;
          }
        });
      },
      isFullscreen: _isFullscreen,
      onToggleFullscreen: (fs) {
        _removeDmStyleOverlay();
        setState(() {
          _isFullscreen = fs;
          _scrolledPastPlayer = false;
          if (fs) {
            _isWebFullscreen = false;
            _lightsOff = false;
          } else {
            _isWebFullscreen = false;
          }
        });
      },
      isPipMode: _isFloatingMini,
      onTogglePip: _togglePipMode,
      lightsOff: _lightsOff,
      onToggleLightsOff: () {
        _removeDmStyleOverlay();
        setState(() {
          _lightsOff = !_lightsOff;
          if (_lightsOff) {
            _isPipMode = false;
          }
        });
      },
      highEnergyCurve: _highEnergyCurve,
      episodes: epInfo.episodes,
      currentEpisodeIndex: epInfo.currentIndex,
      onSelectEpisode: epInfo.onSelect,
      onSendDanmaku: _sendDanmakuFromPlayer,
      onSendDanmakuEx: _sendDanmakuFromPlayerEx,
      danmakuSendColor: _dmSendColor,
      danmakuSendMode: _dmSendMode,
      danmakuSendFontSize: _dmSendFontSize,
      onDanmakuSendStyleChanged: (color, mode, fontSize) {
        if (!mounted) return;
        setState(() {
          _dmSendColor = color;
          _dmSendMode = mode;
          _dmSendFontSize = fontSize;
        });
      },
      onLikeDanmaku: _onLikeDanmaku,
      likedDanmakuIds: _likedDmIds,
      onBlockDanmakuSender: _onBlockDanmakuSender,
      tripleHoldProgressNotifier: _tripleHoldProgressNotifier,
      onTripleShortcutStart: () => _tripleCtrl.startHold(fromKeyboard: true),
      onTripleShortcutEnd: () =>
          _tripleCtrl.endHold(isTapUp: false, fromKeyboard: true),
      danmakuCount: _detail?.danmakuCount ?? _danmakus.length,
    );
  }

  Widget _buildDanmakuSendBar(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final statusText = _onlineTotal.isNotEmpty
        ? '$_onlineTotal 人正在看，已装填 ${_danmakus.length} 条弹幕'
        : '已装填 ${_danmakus.length} 条弹幕';

    Widget buildUnifiedCapsule() {
      return Row(
        children: [
          ValueListenableBuilder<DanmakuSettings>(
            valueListenable: AppState.instance.danmakuNotifier,
            builder: (context, dmSettings, _) {
              return Tooltip(
                message: dmSettings.enabled ? '关闭弹幕 (D)' : '开启弹幕 (D)',
                child: BiliPressScale(
                  semanticLabel: dmSettings.enabled ? '关闭弹幕' : '开启弹幕',
                  onTap: () {
                    AppState.instance.updateDanmakuSettings(
                      dmSettings.copyWith(enabled: !dmSettings.enabled),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: BiliDanmakuToggleIcon(
                      enabled: dmSettings.enabled,
                      color: dmSettings.enabled
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                      size: 20,
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 34,
              decoration: BoxDecoration(
                color: isDark ? BiliTheme.darkFill : BiliTheme.lightFill,
                borderRadius: BorderRadius.circular(8),
              ),
              clipBehavior: Clip.antiAlias,
              child: Row(
                children: [
                  CompositedTransformTarget(
                    link: _dmStyleLayerLink,
                    child: Tooltip(
                      message: '弹幕样式（模式 / 字号 / 颜色）',
                      child: InkWell(
                        onTap: _toggleDmStylePopover,
                        child: SizedBox(
                          width: 34,
                          height: 34,
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'A',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.0,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Container(
                                  width: 14,
                                  height: 2.5,
                                  decoration: BoxDecoration(
                                    color: _dmSendColor == 0xFFFFFF
                                        ? BiliTheme.biliBlue
                                        : Color(0xFF000000 | _dmSendColor),
                                    borderRadius: BorderRadius.circular(1.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 16,
                    color: theme.dividerColor.withValues(alpha: 0.7),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _danmakuInput,
                      focusNode: _danmakuFocus,
                      onSubmitted: (_) => _onSendDanmakuBar(),
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        hintText: '发个友善的弹幕见证当下',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ),
                  _BlueSendCapButton(
                    loading: _sendingDanmaku,
                    onTap: _onSendDanmakuBar,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: isDark ? BiliTheme.darkCard : BiliTheme.lightCanvas,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: theme.dividerColor.withValues(alpha: 0.75),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 540;
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 6),
                buildUnifiedCapsule(),
              ],
            );
          }
          return Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 230),
                child: Text(
                  statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(child: buildUnifiedCapsule()),
            ],
          );
        },
      ),
    );
  }

  Widget _buildVideoMetaSection(ThemeData theme, VideoDetail detail) {
    final primary = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurfaceVariant;
    final pubTime = FormatUtils.formatFullDateTime(detail.pubdate);

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            FormatUtils.safeText(detail.title, detail.bvid),
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _metaWidgetItem(
                BiliPlayCountIcon(color: muted, size: 15),
                FormatUtils.formatCount(detail.viewCount),
                theme,
              ),
              _metaWidgetItem(
                BiliDanmakuCountIcon(color: muted, size: 15),
                FormatUtils.formatCount(detail.danmakuCount),
                theme,
              ),
              if (pubTime.isNotEmpty)
                _metaWidgetItem(
                  Icon(Icons.schedule_outlined, size: 14, color: muted),
                  pubTime,
                  theme,
                ),
              if (detail.bvid.isNotEmpty)
                _metaWidgetItem(
                  Icon(Icons.tag_rounded, size: 14, color: muted),
                  detail.bvid,
                  theme,
                ),
              if (detail.tname.isNotEmpty)
                _metaWidgetItem(
                  Icon(Icons.category_outlined, size: 14, color: muted),
                  detail.tname,
                  theme,
                ),
            ],
          ),
          const SizedBox(height: 12),
          // 1:1 Official Borderless Bilibili Action Toolbar
          LayoutBuilder(
            builder: (context, constraints) {
              final tripleItems = [
                BiliTripleSyncButton(
                  tripleController: _tripleCtrl,
                  role: BiliTripleRole.like,
                  isPrimaryTrigger: true,
                  active: _liked,
                  countLabel: FormatUtils.formatCount(
                    (detail.likeCount + _likeDelta).clamp(0, 999999999),
                  ),
                  activeColor: primary,
                  tooltip: '单击点赞 · 长按一键三连 (Q)',
                  onTap: _onToggleLike,
                  iconBuilder: (active, color, _) => BiliLikeVectorIcon(
                    active: active,
                    color: color,
                    size: 25,
                  ),
                ),
                BiliTripleSyncButton(
                  tripleController: _tripleCtrl,
                  role: BiliTripleRole.coin,
                  active: _coins > 0,
                  countLabel: FormatUtils.formatCount(
                    (detail.coinCount + _coinDelta).clamp(0, 999999999),
                  ),
                  activeColor: primary,
                  tooltip: '给 UP 主投币',
                  onTap: _onCoinDialog,
                  iconBuilder: (active, color, flip) => BiliCoinVectorIcon(
                    active: active,
                    color: color,
                    size: 25,
                    flipAngle: flip,
                  ),
                ),
                BiliTripleSyncButton(
                  tripleController: _tripleCtrl,
                  role: BiliTripleRole.favorite,
                  active: _favored,
                  countLabel: FormatUtils.formatCount(
                    (detail.favoriteCount + _favDelta).clamp(0, 999999999),
                  ),
                  activeColor: primary,
                  tooltip: '收藏到收藏夹',
                  onTap: _onFavoriteDialog,
                  iconBuilder: (active, color, _) => BiliStarVectorIcon(
                    active: active,
                    color: color,
                    size: 25,
                  ),
                ),
                _BorderlessActionButton(
                  label: FormatUtils.formatCount(detail.shareCount),
                  tooltip: '复制分享链接',
                  iconBuilder: (color) => BiliShareVectorIcon(
                    color: color,
                    size: 24,
                  ),
                  onTap: () {
                    Clipboard.setData(
                      ClipboardData(
                        text: _shareUrl,
                      ),
                    );
                    _toast('视频链接已复制到剪贴板');
                  },
                ),
              ];

              final watchLaterBtn = _BorderlessActionButton(
                label: _watchLaterAdded ? '已加入稍后再看' : '稍后再看',
                active: _watchLaterAdded,
                activeColor: primary,
                tooltip: '添加到稍后再看',
                iconBuilder: (color) => BiliWatchLaterIcon(
                  color: color,
                  size: 23,
                  added: _watchLaterAdded,
                ),
                onTap: () async {
                  final targetBvid = detail.bvid;
                  if (!await _ensureLogin()) return;
                  if (!mounted || _bvid != targetBvid) return;
                  try {
                    await VideoApi.addWatchLater(bvid: targetBvid);
                    if (!mounted) return;
                    if (_bvid == targetBvid) {
                      setState(() => _watchLaterAdded = true);
                    }
                    _toast('已添加到稍后再看');
                  } catch (e) {
                    if (mounted) {
                      _toast(
                        FormatUtils.friendlyError(e, '添加稍后再看失败'),
                        isError: true,
                      );
                    }
                  }
                },
              );

              if (constraints.maxWidth >= 580 * MediaQuery.textScalerOf(context).scale(1)) {
                return Row(
                  children: [
                    for (int i = 0; i < tripleItems.length; i++) ...[
                      tripleItems[i],
                      if (i + 1 < tripleItems.length) const SizedBox(width: 14),
                    ],
                    const Spacer(),
                    watchLaterBtn,
                  ],
                );
              }
              return Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [...tripleItems, watchLaterBtn],
              );
            },
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            color: theme.dividerColor.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 12),
          if (detail.desc.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: AnimatedSize(
                duration: BiliMotion.resolveDuration(
                  context,
                  const Duration(milliseconds: 200),
                ),
                curve: BiliMotion.easeOut,
                alignment: Alignment.topLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(
                      detail.desc,
                      maxLines: _descExpanded ? null : 3,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
                    ),
                    if (detail.desc.length > 60 || '\n'.allMatches(detail.desc).length >= 3)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () =>
                              setState(() => _descExpanded = !_descExpanded),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.only(top: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(_descExpanded ? '收起简介' : '展开更多'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (detail.tags.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: detail.tags
                  .take(12)
                  .map(
                    (tag) => ActionChip(
                      label: Text(tag, style: const TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => AppNavigator.openSearch(
                        context,
                        initialKeyword: tag,
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metaWidgetItem(Widget iconWidget, String text, ThemeData theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        iconWidget,
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _buildSidePanel(ThemeData theme, VideoDetail? detail) {
    final replyCount = _commentTotal;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 16;
    return Column(
      children: [
        TabBar(
          key: _sidePanelKey,
          controller: _sideTabController,
          isScrollable: largeText,
          tabAlignment: largeText ? TabAlignment.center : TabAlignment.fill,
          labelPadding: const EdgeInsets.symmetric(horizontal: 6),
          labelStyle: BiliTheme.textStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          unselectedLabelStyle: BiliTheme.textStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w400,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          tabs: [
            const Tab(text: '简介与推荐'),
            Tab(
              text: replyCount > 0
                  ? '评论 ${FormatUtils.formatCount(replyCount)}'
                  : '评论',
            ),
            Tab(
              text: _danmakus.isNotEmpty
                  ? '弹幕 (${FormatUtils.formatCount(_danmakus.length)})'
                  : '弹幕列表',
            ),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: TabBarView(
            controller: _sideTabController,
            children: [
              _buildRelatedAndPartsTab(theme, detail),
              detail != null
                  ? BiliCommentSection(
                      key: ValueKey('video-comments-${detail.aid}'),
                      currentPosition: () => _playerKey.currentState?.currentPosition ?? Duration.zero,
                      oid: detail.aid,
                      targetRpid: _targetRpid,
                      targetRootRpid: _targetRpid == null ? null : widget.targetRootRpid,
                      onTargetDismissed: () => setState(() => _targetRpid = null),
                      ownerMid: detail.ownerMid,
                      ownerName: detail.ownerName,
                      ownerFace: detail.ownerFace,
                      totalHint: replyCount,
                      onSeekTimestamp: (target) {
                        _playerKey.currentState?.seekTo(target);
                        _toast('已跳转至 ${FormatUtils.formatDurationObj(target)}');
                      },
                      onRequireLogin: _ensureLogin,
                      onTotalChanged: (total) {
                        if (mounted && detail.aid == _detail?.aid && total != _commentTotal) {
                          setState(() => _commentTotal = total);
                        }
                      },
                    )
                  : const Center(
                      child: BiliTvLoadingIndicator(
                        size: 36,
                        label: '正在加载评论...',
                      ),
                    ),
              _buildDanmakuListTab(theme),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildUpCard(ThemeData theme, VideoDetail detail) {
    final isDark = theme.brightness == Brightness.dark;
    final fansCount = (detail.ownerFans + _followDelta).clamp(0, 999999999);
    final fansLabel = FormatUtils.formatCount(fansCount);
    final signText = FormatUtils.safeText(detail.ownerSign, '');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BiliAvatar(
            url: detail.ownerFace,
            radius: 23,
            onTap: () => AppNavigator.openSpace(
              context,
              detail.ownerMid,
              uname: detail.ownerName,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: BiliHoverLink(
                        text: FormatUtils.safeText(detail.ownerName, '未知 UP 主'),
                        onTap: () {
                          _removeDmStyleOverlay();
                          AppNavigator.openSpace(
                            context,
                            detail.ownerMid,
                            uname: detail.ownerName,
                          );
                        },
                        style: BiliTheme.textStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _UpMessageButton(
                      onTap: () async {
                        _removeDmStyleOverlay();
                        if (!await _ensureLogin() || !mounted) return;
                        AppNavigator.openDirectChat(
                          context,
                          mid: detail.ownerMid,
                          name: detail.ownerName,
                          avatar: detail.ownerFace,
                        );
                      },
                    ),
                  ],
                ),
                if (signText.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    signText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 9),
                Row(
                  children: [
                    // Official Pink-Outlined Charge Button (`⚡ 充电`) with crisp hover state
                    _UpChargeButton(
                      isDark: isDark,
                      onTap: () => _onChargeDialog(detail),
                    ),
                    const SizedBox(width: 8),
                    // Official `#00AEEC` Follow Pill / Origin-Anchored Followed Menu
                    Expanded(
                      child: _following
                          ? BiliOriginMenuButton<String>(
                              tooltip: '已关注操作',
                              minWidth: 132,
                              items: const [
                                BiliOriginMenuItem<String>(
                                  value: 'unfollow',
                                  label: '取消关注',
                                  icon: Icons.person_remove_outlined,
                                  destructive: true,
                                ),
                              ],
                              onSelected: (val) {
                                if (val == 'unfollow') {
                                  _onSetFollow(false);
                                }
                              },
                              child: _UpFollowedPill(
                                isDark: isDark,
                                fansLabel: fansLabel,
                              ),
                            )
                          : _UpFollowButton(
                              fansLabel: fansLabel,
                              onTap: () => _onSetFollow(true),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRelatedAndPartsTab(ThemeData theme, VideoDetail? detail) {
    if (detail == null) return const SizedBox.shrink();
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Scrollbar(
      controller: _relatedScrollCtrl,
      child: ListView(
        controller: _relatedScrollCtrl,
        padding: const EdgeInsets.all(14),
        children: [
          _buildUpCard(theme, detail),

          if (detail.pages.length > 1) ...[
            const SizedBox(height: 16),
            Text(
              '视频选集 (${detail.pages.length})',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              decoration: BoxDecoration(
                color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Scrollbar(
                controller: _pagesScrollCtrl,
                child: ListView.builder(
                  controller: _pagesScrollCtrl,
                  shrinkWrap: true,
                  itemCount: detail.pages.length,
                  itemBuilder: (context, index) {
                    final p = detail.pages[index];
                    final active = p.cid == _activeCid;
                    return ListTile(
                      dense: true,
                      selected: active,
                      selectedColor: primary,
                      leading: Text(
                        'P${p.page}',
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      title: Text(
                        p.part,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                      trailing: Text(
                        FormatUtils.formatDuration(p.duration),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      onTap: () => _switchPart(p),
                    );
                  },
                ),
              ),
            ),
          ],

          if (detail.ugcSeason != null) ...[
            const SizedBox(height: 16),
            Text(
              '合集 · ${detail.ugcSeason!.title}',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              decoration: BoxDecoration(
                color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Scrollbar(
                controller: _seasonScrollCtrl,
                child: ListView.builder(
                  controller: _seasonScrollCtrl,
                  shrinkWrap: true,
                  itemCount: detail.ugcSeason!.episodes.length,
                  itemBuilder: (context, index) {
                    final ep = detail.ugcSeason!.episodes[index];
                    final active = ep.bvid == detail.bvid;
                    return ListTile(
                      dense: true,
                      selected: active,
                      selectedColor: primary,
                      title: Text(
                        ep.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                      trailing: Text(
                        FormatUtils.formatDuration(ep.duration),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      onTap: () {
                        if (!active && ep.bvid.isNotEmpty) {
                          _switchVideo(ep.bvid, aid: ep.aid, cid: ep.cid);
                        }
                      },
                    );
                  },
                ),
              ),
            ),
          ],

          const SizedBox(height: 16),
          const Text(
            '接下来播放',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          for (final rel in detail.related)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _RelatedVideoCard(
                item: rel,
                onTap: () => _switchVideo(rel.bvid, aid: rel.aid, cid: rel.cid),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3rd Sidebar Tab: Authentic 1:1 Bilibili `弹幕列表`
  // ---------------------------------------------------------------------------
  Widget _buildDanmakuListTab(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurfaceVariant;

    Widget sortHeaderCell({
      required String label,
      required _DmSortField field,
      double? width,
      Alignment alignment = Alignment.centerLeft,
    }) {
      final active = _dmSortField == field;
      final indicator = active ? (_dmSortAsc ? ' ▲' : ' ▼') : '';
      final child = MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _toggleDmSort(field),
          child: Align(
            alignment: alignment,
            child: Text(
              '$label$indicator',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? BiliTheme.biliBlue : muted,
              ),
            ),
          ),
        ),
      );
      if (width != null) {
        return SizedBox(width: width, child: child);
      }
      return Expanded(child: child);
    }

    return Column(
      children: [
        // Search filter bar
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 32,
                  child: TextField(
                    controller: _dmSearchCtrl,
                    focusNode: _dmSearchFocus,
                    style: const TextStyle(fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: '搜索弹幕内容',
                      prefixIcon: Padding(
                        padding: const EdgeInsets.all(8),
                        child: BiliSearchVectorIcon(color: muted, size: 14),
                      ),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 30,
                        minHeight: 30,
                      ),
                      suffixIcon: _dmSearchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: '清空搜索',
                              icon: const Icon(Icons.close_rounded, size: 14),
                              padding: EdgeInsets.zero,
                              onPressed: () {
                                _dmSearchCtrl.clear();
                                _onDmSearchChanged();
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: '定位当前时间点的弹幕',
                icon: const Icon(Icons.my_location_rounded, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: _locateDanmaku,
              ),
              IconButton(
                tooltip: '更新当前时段弹幕',
                icon: _refreshingDanmaku
                    ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded, size: 19),
                visualDensity: VisualDensity.compact,
                onPressed: _refreshingDanmaku ? null : _refreshCurrentDanmaku,
              ),
              Text(
                '${_filteredDanmakus.length} 条',
                style: TextStyle(
                  fontSize: 12.5,
                  color: muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        // Sortable header
        Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
          child: Row(
            children: [
              sortHeaderCell(label: '时间', field: _DmSortField.time, width: 54),
              sortHeaderCell(label: '弹幕内容', field: _DmSortField.text),
              sortHeaderCell(
                label: '发送时间',
                field: _DmSortField.ctime,
                width: 84,
                alignment: Alignment.centerRight,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _filteredDanmakus.isEmpty
              ? BiliEmptyStateIllustration(
                  type: _dmSearchQuery.isNotEmpty
                      ? BiliEmptyIllustrationType.searchEmpty
                      : BiliEmptyIllustrationType.empty,
                  size: 58,
                  message: _dmSearchQuery.isNotEmpty
                      ? '没有匹配的弹幕内容'
                      : '当前时段暂无弹幕',
                )
              : Scrollbar(
                  controller: _danmakuListScrollCtrl,
                  child: ListView.builder(
                    controller: _danmakuListScrollCtrl,
                    itemExtent: 34,
                    itemCount: _filteredDanmakus.length,
                    itemBuilder: (context, index) {
                      final original = _filteredDanmakus[index];
                      final item = _likedDmIds.contains(original.dmid)
                          ? original.copyWith(likeCount: original.likeCount + 1)
                          : original;
                      final isLiked =
                          item.dmid > 0 && _likedDmIds.contains(item.dmid);
                      return _DanmakuListRow(
                        item: item,
                        located: identical(original, _locatedDanmaku),
                        liked: isLiked,
                        onSeek: () {
                          final target = Duration(
                            milliseconds: (item.timeSec * 1000).round(),
                          );
                          _playerKey.currentState?.seekTo(target);
                          _toast(
                            '已跳转至 ${FormatUtils.formatDurationObj(target)}',
                          );
                        },
                        onLike: () => _onLikeDanmaku(item),
                        onCopy: () {
                          Clipboard.setData(ClipboardData(text: item.text));
                          _toast('已复制弹幕内容');
                        },
                        onBlock: () {
                          if (item.midHash.isNotEmpty) {
                            _onBlockDanmakuSender(item.midHash);
                          } else {
                            final cur = AppState.instance.danmakuSettings;
                            if (!cur.blockedKeywords.contains(item.text)) {
                              AppState.instance.updateDanmakuSettings(
                                cur.copyWith(
                                  blockedKeywords: [
                                    ...cur.blockedKeywords,
                                    item.text,
                                  ],
                                ),
                              );
                            }
                            _toast('已屏蔽该弹幕关键词');
                          }
                        },
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

// =============================================================================
// SUB-WIDGETS: Borderless Toolbar Action, Blue Send Cap, Related Card, DM Row
// =============================================================================

class _BorderlessActionButton extends StatefulWidget {
  final String label;
  final bool active;
  final Color? activeColor;
  final String? tooltip;
  final Widget Function(Color color) iconBuilder;
  final VoidCallback onTap;

  const _BorderlessActionButton({
    required this.label,
    required this.iconBuilder,
    required this.onTap,
    this.active = false,
    this.activeColor,
    this.tooltip,
  });

  @override
  State<_BorderlessActionButton> createState() =>
      _BorderlessActionButtonState();
}

class _BorderlessActionButtonState extends State<_BorderlessActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hoverBlue = theme.brightness == Brightness.dark
        ? const Color(0xFF3CC4FF)
        : BiliTheme.biliBlue;
    final activeCol = widget.activeColor ?? theme.colorScheme.primary;
    final color = widget.active
        ? activeCol
        : (_hovered ? hoverBlue : theme.colorScheme.onSurfaceVariant);

    Widget btn = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: BiliPressScale(
        semanticLabel: widget.tooltip ?? widget.label,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
                curve: BiliMotion.easeOut,
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.active
                      ? activeCol.withValues(alpha: 0.10)
                      : (_hovered
                          ? hoverBlue.withValues(alpha: 0.09)
                          : Colors.transparent),
                ),
                alignment: Alignment.center,
                child: widget.iconBuilder(color),
              ),
              const SizedBox(width: 4),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      btn = Tooltip(
        message: widget.tooltip!,
        excludeFromSemantics: true,
        child: btn,
      );
    }
    return btn;
  }
}

class _BlueSendCapButton extends StatefulWidget {
  final bool loading;
  final VoidCallback onTap;

  const _BlueSendCapButton({required this.loading, required this.onTap});

  @override
  State<_BlueSendCapButton> createState() => _BlueSendCapButtonState();
}

class _BlueSendCapButtonState extends State<_BlueSendCapButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.loading
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.loading ? null : widget.onTap,
        child: AnimatedContainer(
          duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
          curve: BiliMotion.easeOut,
          width: 62,
          height: 34,
          color: widget.loading
              ? BiliTheme.biliBlue.withValues(alpha: 0.6)
              : (_hovered ? BiliTheme.biliBlueHover : BiliTheme.biliBlue),
          alignment: Alignment.center,
          child: Text(
            widget.loading ? '...' : '发送',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _RelatedVideoCard extends StatefulWidget {
  final VideoItem item;
  final VoidCallback onTap;

  const _RelatedVideoCard({required this.item, required this.onTap});

  @override
  State<_RelatedVideoCard> createState() => _RelatedVideoCardState();
}

class _RelatedVideoCardState extends State<_RelatedVideoCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final reduce = BiliMotion.reduceMotion(context);
    final rel = widget.item;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 140,
                height: 80,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedScale(
                      scale: (_hovered && !reduce) ? 1.04 : 1.0,
                      duration: BiliMotion.resolveDuration(
                        context,
                        BiliMotion.hover,
                      ),
                      curve: BiliMotion.easeOut,
                      child: BiliImage(
                        url: rel.cover,
                        width: 140,
                        height: 80,
                        thumbType: BiliThumbType.smallThumb,
                      ),
                    ),
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          FormatUtils.formatDuration(rel.duration),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    FormatUtils.safeText(rel.title, rel.bvid),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.32,
                      color: _hovered
                          ? BiliTheme.biliBlue
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    FormatUtils.safeText(rel.ownerName, '未知 UP 主'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: muted),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      BiliPlayCountIcon(color: muted, size: 12.5),
                      const SizedBox(width: 3),
                      Text(
                        FormatUtils.formatCount(rel.viewCount),
                        style: TextStyle(
                          fontSize: 12,
                          color: muted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 10),
                      BiliDanmakuCountIcon(color: muted, size: 12.5),
                      const SizedBox(width: 3),
                      Text(
                        FormatUtils.formatCount(rel.danmakuCount),
                        style: TextStyle(
                          fontSize: 12,
                          color: muted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DanmakuListRow extends StatefulWidget {
  final DanmakuItem item;
  final bool located;
  final bool liked;
  final VoidCallback onSeek;
  final VoidCallback onLike;
  final VoidCallback onCopy;
  final VoidCallback onBlock;

  const _DanmakuListRow({
    required this.item,
    required this.located,
    required this.liked,
    required this.onSeek,
    required this.onLike,
    required this.onCopy,
    required this.onBlock,
  });

  @override
  State<_DanmakuListRow> createState() => _DanmakuListRowState();
}

class _DanmakuListRowState extends State<_DanmakuListRow> {
  bool _hovered = false;

  String _formatCtime(int unixSec) {
    if (unixSec <= 0) return '--';
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000);
    final mm = dt.month.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$mm-$dd $hh:$mi';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurfaceVariant;
    final item = widget.item;
    final rgb = item.color & 0xFFFFFF;
    final isColored = rgb != 0xFFFFFF && rgb != 0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onSeek,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          color: widget.located
              ? BiliTheme.biliBlue.withValues(alpha: isDark ? 0.22 : 0.10)
              : _hovered
              ? (isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : BiliTheme.lightBg)
              : Colors.transparent,
          child: Row(
            children: [
              SizedBox(
                width: 54,
                child: Text(
                  FormatUtils.formatDuration(item.timeSec.floor()),
                  style: TextStyle(
                    fontSize: 12,
                    color: _hovered ? BiliTheme.biliBlue : muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (isColored) ...[
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.only(right: 5),
                  decoration: BoxDecoration(
                    color: Color(0xFF000000 | rgb),
                    shape: BoxShape.circle,
                  ),
                ),
              ],
              Expanded(
                child: Tooltip(
                  message: item.text,
                  waitDuration: const Duration(milliseconds: 500),
                  child: Text(
                    item.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: item.isSelf
                          ? BiliTheme.biliPink
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (_hovered)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: '点赞弹幕',
                      child: InkWell(
                        onTap: widget.onLike,
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BiliLikeVectorIcon(
                                active: widget.liked,
                                color: widget.liked
                                    ? BiliTheme.biliPink
                                    : muted,
                                size: 13,
                              ),
                              if (item.likeCount > 0) ...[
                                const SizedBox(width: 2),
                                Text(
                                  FormatUtils.formatCount(item.likeCount),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: widget.liked
                                        ? BiliTheme.biliPink
                                        : muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    Tooltip(
                      message: '复制弹幕',
                      child: InkWell(
                        onTap: widget.onCopy,
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.copy_rounded,
                            size: 13,
                            color: muted,
                          ),
                        ),
                      ),
                    ),
                    Tooltip(
                      message: '屏蔽该发送者',
                      child: InkWell(
                        onTap: widget.onBlock,
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.block_rounded,
                            size: 13,
                            color: muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              else
                SizedBox(
                  width: 84,
                  child: Text(
                    _formatCtime(item.ctime),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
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

/// Animated origin-aware inline Danmaku Style popover (`165ms easeOutExpo` scale `0.95 -> 1.0`
/// + opacity + `Esc` dismiss).
class _DmStylePopoverOverlay extends StatefulWidget {
  final LayerLink link;
  final VoidCallback onDismiss;
  final Widget child;

  const _DmStylePopoverOverlay({
    super.key,
    required this.link,
    required this.onDismiss,
    required this.child,
  });

  @override
  State<_DmStylePopoverOverlay> createState() => _DmStylePopoverOverlayState();
}

class _DmStylePopoverOverlayState extends State<_DmStylePopoverOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final CurvedAnimation _curved;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 165),
      reverseDuration: const Duration(milliseconds: 115),
    );
    _curved = CurvedAnimation(
      parent: _ctrl,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ctrl.status == AnimationStatus.dismissed && !_closing) {
      if (BiliMotion.reduceMotion(context)) {
        _ctrl.value = 1.0;
      } else {
        _ctrl.forward();
      }
    }
  }

  Future<void> dismissAnimated(VoidCallback onRemove) async {
    if (_closing) return;
    _closing = true;
    if (!mounted || BiliMotion.reduceMotion(context)) {
      onRemove();
      return;
    }
    await _ctrl.reverse();
    onRemove();
  }

  @override
  void dispose() {
    _curved.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = BiliMotion.reduceMotion(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onDismiss,
      },
      child: Focus(
        autofocus: true,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: widget.onDismiss,
              ),
            ),
            CompositedTransformFollower(
              link: widget.link,
              showWhenUnlinked: false,
              targetAnchor: Alignment.topLeft,
              followerAnchor: Alignment.bottomLeft,
              offset: const Offset(0, -8),
              child: AnimatedBuilder(
                animation: _curved,
                builder: (context, child) {
                  final t = _curved.value.clamp(0.0, 1.0);
                  return Opacity(
                    opacity: t,
                    child: reduce
                        ? child
                        : Transform.translate(
                            offset: Offset(0, (1.0 - t) * 4.0),
                            child: Transform.scale(
                              scale: 0.95 + 0.05 * t,
                              alignment: Alignment.bottomLeft,
                              child: child,
                            ),
                          ),
                  );
                },
                child: Material(
                  color: Colors.transparent,
                  child: widget.child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpMessageButton extends StatefulWidget {
  final VoidCallback onTap;
  const _UpMessageButton({required this.onTap});

  @override
  State<_UpMessageButton> createState() => _UpMessageButtonState();
}

class _UpMessageButtonState extends State<_UpMessageButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final linkColor = BiliTheme.linkColorFor(theme.brightness);
    final fg = _hovered ? linkColor : theme.colorScheme.onSurfaceVariant;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
          curve: BiliMotion.easeOutExpo,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: _hovered
                ? linkColor.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(BiliTheme.rXs),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              BiliMessageEnvelopeIcon(color: fg, size: 13),
              const SizedBox(width: 3),
              Text(
                '发消息',
                style: BiliTheme.textStyle(fontSize: 12.5, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpChargeButton extends StatefulWidget {
  final bool isDark;
  final VoidCallback onTap;

  const _UpChargeButton({required this.isDark, required this.onTap});

  @override
  State<_UpChargeButton> createState() => _UpChargeButtonState();
}

class _UpChargeButtonState extends State<_UpChargeButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark
        ? BiliTheme.biliPink.withValues(alpha: _hovered ? 0.22 : 0.12)
        : BiliTheme.biliPinkSoft.withValues(alpha: _hovered ? 0.95 : 0.55);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: BiliPressScale(
        semanticLabel: '充电',
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
          curve: BiliMotion.easeOutExpo,
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: BiliTheme.biliPink.withValues(alpha: _hovered ? 1.0 : 0.85),
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              BiliChargeVectorIcon(color: BiliTheme.biliPink, size: 13),
              SizedBox(width: 4),
              Text(
                '充电',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: BiliTheme.biliPink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpFollowButton extends StatefulWidget {
  final String fansLabel;
  final VoidCallback onTap;

  const _UpFollowButton({required this.fansLabel, required this.onTap});

  @override
  State<_UpFollowButton> createState() => _UpFollowButtonState();
}

class _UpFollowButtonState extends State<_UpFollowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: BiliPressScale(
        semanticLabel: '关注 UP 主',
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
          curve: BiliMotion.easeOutExpo,
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? BiliTheme.biliBlueHover : BiliTheme.biliBlue,
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: Text(
            '+ 关注 ${widget.fansLabel}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

class _UpFollowedPill extends StatefulWidget {
  final bool isDark;
  final String fansLabel;

  const _UpFollowedPill({required this.isDark, required this.fansLabel});

  @override
  State<_UpFollowedPill> createState() => _UpFollowedPillState();
}

class _UpFollowedPillState extends State<_UpFollowedPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseColor =
        widget.isDark ? BiliTheme.darkFill : const Color(0xFFE3E5E7);
    final hoverColor =
        widget.isDark ? const Color(0xFF353840) : const Color(0xFFD6D9DE);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
        curve: BiliMotion.easeOutExpo,
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: _hovered ? hoverColor : baseColor,
          borderRadius: BorderRadius.circular(6),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                '已关注 ${widget.fansLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BiliTheme.textStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
