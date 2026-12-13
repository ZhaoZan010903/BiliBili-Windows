import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';
import '../../core/api/bili_http_client.dart';
import '../../core/api/video_api.dart';
import '../../core/constants/bili_constants.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_scroll.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_comment_section.dart';
import '../../widgets/bili_icons.dart';
import '../../widgets/bili_window_controls.dart';
import '../auth/qr_login_dialog.dart';
import 'bili_video_player.dart';
import 'danmaku_overlay.dart';
import 'danmaku_timeline.dart';

class BangumiDetailPage extends StatefulWidget {
  final int seasonId;
  final int? initialEpisodeId;
  final Duration? initialPosition;
  final String? initialTitle;
  final String? initialCover;

  const BangumiDetailPage({
    super.key,
    required this.seasonId,
    this.initialEpisodeId,
    this.initialPosition,
    this.initialTitle,
    this.initialCover,
  });

  @override
  State<BangumiDetailPage> createState() => _BangumiDetailPageState();
}

class _BangumiDetailPageState extends State<BangumiDetailPage> {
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
  Duration? _linkPosition;
  final ScrollController _mainScrollCtrl = BiliScrollController();
  final ScrollController _epScrollCtrl = BiliScrollController();
  final TextEditingController _danmakuInput = TextEditingController();
  final FocusNode _danmakuFocus = FocusNode();

  BangumiDetail? _detail;
  BangumiEpisode? _activeEp;
  bool _loading = true;
  String? _error;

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
  List<double> _highEnergyCurve = const [];
  VideoShotData? _videoShot;
  PlayerV2Info _playerV2 = const PlayerV2Info();

  // Danmaku send style synced bidirectionally with BiliVideoPlayer
  int _dmSendColor = 0xFFFFFF;
  int _dmSendMode = 1;
  int _dmSendFontSize = 25;
  bool _sendingDanmaku = false;

  // Bangumi follow, comments, cinema & OP/ED skip
  bool _followed = false;
  bool _followBusy = false;
  bool _commentsExpanded = true;
  bool _isWidescreen = false;
  bool _lightsOff = false;
  bool _isWebFullscreen = false;
  bool _isFullscreen = false;
  bool _skipOpEdEnabled = false;

  int _lastHeartbeatSec = 0;
  int _activeEpDurationSec = 0;
  int _opSkippedEpId = -1;
  int _edPromptedEpId = -1;
  BangumiEpisode? _edPendingNextEp;
  String _lastEdPromptLabel = '';
  Timer? _edSkipTimer;

  int _seasonSeq = 0;
  int _mediaSeq = 0;
  int _streamSeq = 0;

  @override
  void initState() {
    super.initState();
    _currentQn = AppState.instance.defaultQuality;
    _selectedCodec = AppState.instance.preferredCodec;
    _loadSeason();
  }

  @override
  void dispose() {
    _seasonSeq++;
    _timeline?.dispose();
    _mediaSeq++;
    _streamSeq++;
    _edSkipTimer?.cancel();
    _danmakuController.dispose();
    _mainScrollCtrl.dispose();
    _epScrollCtrl.dispose();
    _danmakuInput.dispose();
    _danmakuFocus.dispose();
    super.dispose();
  }

  void _exitCinemaModes() {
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
      });
    }
  }

  void _cancelPendingEdSkip() {
    _edSkipTimer?.cancel();
    _edSkipTimer = null;
    if (_edPendingNextEp != null && mounted) {
      setState(() => _edPendingNextEp = null);
    }
  }

  Future<bool> _ensureLogin() async {
    if (AppState.instance.isLoggedIn) return true;
    final ok = await QrLoginDialog.show(context);
    return ok == true;
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    BiliToast.show(context, msg, isError: isError);
  }

  Future<void> _loadSeason() async {
    final seq = ++_seasonSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await VideoApi.fetchBangumiDetail(widget.seasonId, episodeId: widget.initialEpisodeId);
      if (!mounted || seq != _seasonSeq) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
      unawaited(_loadFollowStatus(seq));
      if (detail.episodes.isNotEmpty) {
        final requested = widget.initialEpisodeId;
        final episode = requested == null
            ? detail.episodes.first
            : detail.episodes.where((e) => e.epId == requested).firstOrNull;
        if (episode != null) {
          _loadEpisode(episode, linkPosition: widget.initialPosition);
        } else {
          setState(() {
            _loadingStream = false;
            _streamError = '未找到分享的剧集，请在选集中选择可观看的内容';
          });
        }
      } else {
        setState(() {
          _loadingStream = false;
          _streamError = '该剧集暂无正片列表';
        });
      }
    } catch (e) {
      if (!mounted || seq != _seasonSeq) return;
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e, '番剧详情加载失败，请稍后重试');
      });
    }
  }

  Future<void> _loadFollowStatus(int seq) async {
    final season = _detail?.seasonId ?? 0;
    if (season <= 0) return;
    if (!await BiliHttpClient.instance.hasLoginCookie()) return;
    if (!mounted || seq != _seasonSeq) return;
    try {
      final json = await BiliHttpClient.instance.getJson(
        '${BiliConstants.apiBase}/pgc/view/web/season/user/status',
        params: {'season_id': season},
      );
      if (!mounted || seq != _seasonSeq) return;
      final body = json['result'] ?? json['data'];
      final follow =
          body is Map ? ((body['follow'] as num?)?.toInt() ?? 0) : 0;
      setState(() => _followed = follow == 1);
    } catch (_) {}
  }

  Future<void> _onToggleFollowSeason() async {
    final season = _detail?.seasonId ?? 0;
    if (season <= 0) return;
    if (_followBusy) return;
    if (!await _ensureLogin() || !mounted) return;
    final prev = _followed;
    final next = !prev;
    setState(() {
      _followed = next;
      _followBusy = true;
    });
    try {
      await BiliHttpClient.instance.postForm(
        '${BiliConstants.apiBase}/pgc/web/follow/${next ? 'add' : 'del'}',
        data: {'season_id': season},
      );
      if (mounted) {
        _toast(next ? '已加入追番列表' : '已取消追番');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _followed = prev);
        _toast(
          FormatUtils.friendlyError(e, '追番操作失败，请稍后重试'),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Future<void> _loadEpisode(BangumiEpisode ep, {Duration? linkPosition}) async {
    _linkPosition = linkPosition;
    final mSeq = ++_mediaSeq;
    final sSeq = ++_streamSeq;
    _edSkipTimer?.cancel();
    _edSkipTimer = null;

    // Immediately clear stream URLs so switching episodes never carries over
    // the previous episode's playback position or plays stale audio.
    setState(() {
      _activeEp = ep;
      _playInfo = null;
      _activeVideoStream = null;
      _activeAudioStream = null;
      _videoUrl = null;
      _audioUrl = null;
      _loadingStream = true;
      _streamError = null;
      _danmakus = const [];
      _highEnergyCurve = const [];
      _videoShot = null;
      _playerV2 = const PlayerV2Info();
      _lastHeartbeatSec = 0;
      _activeEpDurationSec = 0;
      _opSkippedEpId = linkPosition == null ? -1 : ep.epId;
      _edPromptedEpId = -1;
      _edPendingNextEp = null;
    });

    // Fire stream, segmented protobuf danmaku, PBP curve, sprite shots, and v2 metadata in parallel.
    final playFuture = VideoApi.fetchPgcPlayUrl(
      epId: ep.epId,
      cid: ep.cid,
      qn: _currentQn,
    );

    _timeline?.dispose();
    _timeline = DanmakuTimeline.forVideo(
      aid: ep.aid,
      cid: ep.cid,
      onBatch: (dms) {
        if (mounted && mSeq == _mediaSeq) {
          setState(() => _danmakus = DanmakuTimeline.merge(_danmakus, dms));
        }
      },
    )..follow(linkPosition ?? Duration.zero);

    unawaited(
      VideoApi.fetchHighEnergyCurve(bvid: ep.bvid, cid: ep.cid).then((curve) {
        if (mounted && mSeq == _mediaSeq) {
          setState(() => _highEnergyCurve = curve);
        }
      }),
    );

    if (ep.bvid.isNotEmpty) {
      unawaited(
        VideoApi.fetchVideoShot(bvid: ep.bvid, cid: ep.cid).then((shot) {
          if (mounted && mSeq == _mediaSeq) {
            setState(() {
              _videoShot = shot;
              if (shot != null &&
                  shot.index.isNotEmpty &&
                  shot.index.last > _activeEpDurationSec) {
                _activeEpDurationSec = shot.index.last;
              }
            });
          }
        }),
      );
      unawaited(
        VideoApi.fetchPlayerV2(bvid: ep.bvid, cid: ep.cid).then((v2) {
          if (mounted && mSeq == _mediaSeq) {
            setState(() => _playerV2 = v2);
          }
        }),
      );
    }

    // Best-effort duration lookup for accurate OP/ED skip timing
    if (ep.bvid.isNotEmpty || ep.aid > 0) {
      unawaited(
        VideoApi.fetchVideoDetail(
          bvid: ep.bvid.isNotEmpty ? ep.bvid : null,
          aid: ep.bvid.isEmpty ? ep.aid : null,
        ).then((vd) {
          if (mounted && mSeq == _mediaSeq && vd.duration > 0) {
            _activeEpDurationSec = vd.duration;
          }
        }).catchError((_) {}),
      );
    }

    try {
      final info = await playFuture;
      if (!mounted || sSeq != _streamSeq || _activeEp?.epId != ep.epId) return;
      _applyStreams(info, _currentQn);
    } catch (e) {
      if (!mounted || sSeq != _streamSeq || _activeEp?.epId != ep.epId) return;
      setState(() {
        _loadingStream = false;
        _streamError =
            '播放地址获取失败（大会员专享请先登录）：${FormatUtils.friendlyError(e)}';
      });
    }
  }

  Future<void> _reloadQuality(int qn) async {
    final ep = _activeEp;
    if (ep == null) return;
    AppState.instance.setDefaultQuality(qn);
    final cached = _playInfo;
    if (cached != null && cached.dashVideos.any((v) => v.id == qn)) {
      _applyStreams(cached, qn);
      return;
    }
    final sSeq = ++_streamSeq;
    final targetEpId = ep.epId;
    setState(() {
      _loadingStream = true;
      _streamError = null;
    });
    try {
      final info = await VideoApi.fetchPgcPlayUrl(
        epId: ep.epId,
        cid: ep.cid,
        qn: qn,
      );
      if (!mounted || sSeq != _streamSeq || _activeEp?.epId != targetEpId) {
        return;
      }
      _applyStreams(info, qn);
    } catch (e) {
      if (!mounted || sSeq != _streamSeq || _activeEp?.epId != targetEpId) {
        return;
      }
      setState(() {
        _loadingStream = false;
        _streamError = FormatUtils.friendlyError(e, '清晰度切换失败，请稍后重试');
      });
    }
  }

  Future<void> _onQualityBlocked(VideoQualityOption opt) async {
    if (opt.needLogin && !AppState.instance.isLoggedIn) {
      final targetEpId = _activeEp?.epId;
      final ok = await _ensureLogin();
      if (ok && mounted && targetEpId == _activeEp?.epId) {
        await _reloadQuality(opt.qn);
      }
      return;
    }
    if (opt.needVip) {
      _toast('${opt.description} 需要哔哩哔哩大会员权限');
      return;
    }
    _toast('当前账号暂不支持切换到 ${opt.description}');
  }

  void _applyStreams(PlayUrlResult info, int qn) {
    final dashVideo = info.pickVideoStream(qn, preferredCodec: _selectedCodec);
    final dashAudio = info.pickAudioStream(preferredAudioId: _selectedAudioId);
    final vUrl = dashVideo?.baseUrl.isNotEmpty == true
        ? dashVideo!.baseUrl
        : info.fallbackDurl;

    if (vUrl == null || vUrl.isEmpty) {
      setState(() {
        _loadingStream = false;
        _streamError = '当前剧集需要相应账号权限或暂不可播放';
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

  Future<void> _sendDanmakuPayload({
    required String text,
    required int color,
    required int mode,
    int? fontSize,
    bool showToastOnResult = true,
  }) async {
    final ep = _activeEp;
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw Exception('请输入弹幕内容');
    }
    if (ep == null || ep.cid <= 0) {
      throw Exception('当前剧集暂不支持发送弹幕');
    }
    final targetEpId = ep.epId;
    final targetCid = ep.cid;
    if (!await _ensureLogin()) {
      throw Exception('请先登录哔哩哔哩账号后再发送弹幕');
    }
    if (!mounted) {
      throw Exception('页面已关闭');
    }
    if (_activeEp?.epId != targetEpId || _activeEp?.cid != targetCid) {
      throw Exception('剧集已切换，请重新发送');
    }

    final posMs =
        _playerKey.currentState?.currentPosition.inMilliseconds ?? 0;
    final resolvedSize = fontSize ?? _dmSendFontSize;
    final rgb = color & 0xFFFFFF;
    try {
      await VideoApi.sendDanmaku(
        oid: targetCid,
        bvid: ep.bvid,
        msg: trimmed,
        progressMs: posMs,
        mode: mode,
        color: rgb,
        fontsize: resolvedSize,
      );
      if (!mounted || _activeEp?.epId != targetEpId || _activeEp?.cid != targetCid) {
        return;
      }
      final newItem = DanmakuItem(
        timeSec: posMs / 1000.0,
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
        final next = List<DanmakuItem>.from(_danmakus)..add(newItem);
        next.sort((a, b) => a.timeSec.compareTo(b.timeSec));
        _danmakus = next;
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
      if (mounted) _danmakuInput.clear();
    } catch (_) {
      // Keep user input intact on login cancel / failure
    } finally {
      if (mounted) setState(() => _sendingDanmaku = false);
    }
  }

  Future<void> _onLikeDanmaku(DanmakuItem item) async {
    final ep = _activeEp;
    if (ep == null || item.dmid <= 0) return;
    final targetEpId = ep.epId;
    final targetCid = ep.cid;
    if (!await _ensureLogin()) return;
    if (!mounted || _activeEp?.epId != targetEpId) return;
    try {
      await VideoApi.likeDanmaku(cid: targetCid, dmid: item.dmid, like: true);
      if (!mounted) return;
      _toast('已点赞弹幕');
    } catch (e) {
      if (mounted) {
        _toast(FormatUtils.friendlyError(e, '弹幕点赞失败'), isError: true);
      }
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

  void _onPositionTick(Duration pos) {
    if (!mounted) return;
    final ep = _activeEp;
    if (ep == null) return;
    _timeline?.follow(pos, duration: _activeEpDurationSec);
    final sec = pos.inSeconds;

    // 1. Progress Heartbeat (supports both forward play & backward seeks)
    if (ep.aid > 0 && ep.cid > 0 && (sec - _lastHeartbeatSec).abs() >= 15) {
      _lastHeartbeatSec = sec;
      VideoApi.reportHeartbeat(
        aid: ep.aid,
        cid: ep.cid,
        playedTimeSec: sec,
      );
    }

    // 2. Skip OP / ED automation when enabled (only for full-length > 4 min episodes!)
    if (_skipOpEdEnabled && _activeEpDurationSec > 240) {
      // Auto-skip OP (first 88 seconds) when entering 1..5s
      if (sec >= 1 && sec <= 5 && _opSkippedEpId != ep.epId) {
        _opSkippedEpId = ep.epId;
        _playerKey.currentState?.seekTo(const Duration(seconds: 88));
        _toast('已为您自动跳过片头 (01:28)');
      }

      // Prompt & auto-advance in final 85s ED when episode is full-length (> 4 min)
      final eps = _detail?.episodes ?? const [];
      final idx = _activeEpIndex;
      final hasNext = idx >= 0 && idx + 1 < eps.length;
      if (hasNext &&
          !(_playerKey.currentState?.preventsAutoNext ?? false) &&
          sec >= _activeEpDurationSec - 85 &&
          sec < _activeEpDurationSec - 4 &&
          _edPromptedEpId != ep.epId &&
          (_playerKey.currentState?.isPlaying ?? false)) {
        _edPromptedEpId = ep.epId;
        final nextEp = eps[idx + 1];
        _edSkipTimer?.cancel();
        setState(() {
          _edPendingNextEp = nextEp;
          _lastEdPromptLabel = _formatEpisodeHeading(nextEp);
        });
        _edSkipTimer = Timer(const Duration(seconds: 3), () {
          if (!mounted) return;
          final stillPlaying = _playerKey.currentState?.isPlaying ?? false;
          if (_edPendingNextEp != null) {
            setState(() => _edPendingNextEp = null);
          }
          if (_activeEp?.epId == ep.epId && _skipOpEdEnabled && stillPlaying &&
              !(_playerKey.currentState?.preventsAutoNext ?? false)) {
            _loadEpisode(nextEp);
          }
        });
      }
    }
  }

  Future<void> _showDanmakuStyleDialog() async {
    await showBiliDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('弹幕发送样式', style: TextStyle(fontSize: 16)),
          content: SizedBox(
            width: 310,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '模式',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('滚动弹幕'),
                      selected: _dmSendMode == 1,
                      onSelected: (_) {
                        setState(() => _dmSendMode = 1);
                        setLocal(() {});
                      },
                    ),
                    ChoiceChip(
                      label: const Text('顶部弹幕'),
                      selected: _dmSendMode == 5,
                      onSelected: (_) {
                        setState(() => _dmSendMode = 5);
                        setLocal(() {});
                      },
                    ),
                    ChoiceChip(
                      label: const Text('底部弹幕'),
                      selected: _dmSendMode == 4,
                      onSelected: (_) {
                        setState(() => _dmSendMode = 4);
                        setLocal(() {});
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  '字号',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('小字号'),
                      selected: _dmSendFontSize == 18,
                      onSelected: (_) {
                        setState(() => _dmSendFontSize = 18);
                        setLocal(() {});
                      },
                    ),
                    ChoiceChip(
                      label: const Text('标准字号'),
                      selected: _dmSendFontSize == 25,
                      onSelected: (_) {
                        setState(() => _dmSendFontSize = 25);
                        setLocal(() {});
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  '颜色',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _biliDmColors.map((hex) {
                    final selected = _dmSendColor == hex;
                    return MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() => _dmSendColor = hex);
                          setLocal(() {});
                        },
                        child: Container(
                          width: 24,
                          height: 24,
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
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
  }

  int get _activeEpIndex {
    final eps = _detail?.episodes ?? const [];
    if (_activeEp == null) return -1;
    return eps.indexWhere((e) => e.epId == _activeEp!.epId);
  }

  String? get _nextEpisodeTitle {
    final eps = _detail?.episodes ?? const [];
    final idx = _activeEpIndex;
    if (idx >= 0 && idx + 1 < eps.length) {
      return _formatEpisodeHeading(eps[idx + 1]);
    }
    return null;
  }

  String _formatEpisodeHeading(BangumiEpisode ep) {
    final numPart = FormatUtils.safeText(ep.title, '');
    final longPart = FormatUtils.safeText(ep.longTitle, '');
    if (numPart.isEmpty && longPart.isEmpty) return '正片';
    if (numPart.isEmpty) return longPart;
    final prefix = RegExp(r'^\d+$').hasMatch(numPart) ? '第 $numPart 话' : numPart;
    return longPart.isEmpty ? prefix : '$prefix $longPart';
  }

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
                                  '点击暗处开灯',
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

  Widget _buildPlayer(String epTitle) {
    final eps = _detail?.episodes ?? const [];
    final idx = _activeEpIndex;
    final resumeMs = _linkPosition == null && _playerV2.lastPlayCid == (_activeEp?.cid ?? -1)
        ? _playerV2.lastPlayTimeMs
        : 0;
    final epEntries = eps
        .map(
          (e) => (
            title: RegExp(r'^\d+$').hasMatch(e.title.trim())
                ? '第 ${e.title.trim()} 话'
                : FormatUtils.safeText(e.title, '正片'),
            subtitle: FormatUtils.safeText(e.longTitle, ''),
          ),
        )
        .toList();

    return BiliVideoPlayer(
      key: _playerKey,
      mediaKey: 'ep-${_activeEp?.epId ?? 0}-${_activeEp?.cid ?? 0}',
      initialPosition: _linkPosition ?? Duration.zero,
      title: epTitle,
      videoUrl: _videoUrl,
      videoBackupUrls: _activeVideoStream?.backupUrls ?? const [],
      audioUrl: _audioUrl,
      audioBackupUrls: _activeAudioStream?.backupUrls ?? const [],
      loadingStream: _loadingStream,
      streamError: _streamError,
      qualities: _playInfo?.qualities ?? const [],
      currentQuality: _currentQn,
      onQualityChanged: _reloadQuality,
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
        if (_playInfo != null) _applyStreams(_playInfo!, _currentQn);
      },
      audioOptions: _playInfo?.sortedAudios ?? const [],
      currentAudioId: _activeAudioStream?.id,
      onAudioChanged: (audioId) {
        setState(() => _selectedAudioId = audioId);
        if (_playInfo != null) _applyStreams(_playInfo!, _currentQn);
      },
      onRetry: () {
        if (_activeEp != null) _loadEpisode(_activeEp!, linkPosition: _linkPosition);
      },
      danmakus: _danmakus,
      danmakuController: _danmakuController,
      danmakuCount: _danmakus.length,
      videoShot: _videoShot,
      chapters: _playerV2.chapters,
      highEnergyCurve: _highEnergyCurve,
      subtitleTracks: _playerV2.subtitles,
      resumeTimeMs: resumeMs,
      onPositionTick: _onPositionTick,
      onPreventAutoNext: _cancelPendingEdSkip,
      shareUrl: _activeEp != null
          ? 'https://www.bilibili.com/bangumi/play/ep${_activeEp!.epId}'
          : null,
      hasPrevEpisode: idx > 0,
      hasNextEpisode: idx >= 0 && idx + 1 < eps.length,
      onPrevEpisode: idx > 0 ? () => _loadEpisode(eps[idx - 1]) : null,
      onNextEpisode: idx >= 0 && idx + 1 < eps.length
          ? () => _loadEpisode(eps[idx + 1])
          : null,
      nextEpisodeTitle: _nextEpisodeTitle,
      episodes: epEntries,
      currentEpisodeIndex: idx >= 0 ? idx : 0,
      onSelectEpisode: (i) {
        if (i >= 0 && i < eps.length) {
          _loadEpisode(eps[i]);
        }
      },
      onSendDanmaku: _activeEp != null && _activeEp!.cid > 0
          ? (text, color, mode) => _sendDanmakuPayload(
                text: text,
                color: color,
                mode: mode,
                fontSize: _dmSendFontSize,
                showToastOnResult: false,
              )
          : null,
      onSendDanmakuEx: _activeEp != null && _activeEp!.cid > 0
          ? (text, color, mode, fontSize) => _sendDanmakuPayload(
                text: text,
                color: color,
                mode: mode,
                fontSize: fontSize,
                showToastOnResult: false,
              )
          : null,
      danmakuSendColor: _dmSendColor,
      danmakuSendMode: _dmSendMode,
      danmakuSendFontSize: _dmSendFontSize,
      onDanmakuSendStyleChanged: (c, m, fs) {
        if (!mounted) return;
        setState(() {
          _dmSendColor = c;
          _dmSendMode = m;
          _dmSendFontSize = fs;
        });
      },
      onLikeDanmaku: _onLikeDanmaku,
      onBlockDanmakuSender: _onBlockDanmakuSender,
      onVideoCompleted: () {
        if (AppState.instance.autoNextPart &&
            idx >= 0 &&
            idx + 1 < eps.length) {
          _loadEpisode(eps[idx + 1]);
        }
      },
      isWidescreen: _isWidescreen,
      onToggleWidescreen: (w) => setState(() => _isWidescreen = w),
      lightsOff: _lightsOff,
      onToggleLightsOff: () => setState(() => _lightsOff = !_lightsOff),
      skipOpEdEnabled: _skipOpEdEnabled,
      onToggleSkipOpEd: (v) {
        setState(() => _skipOpEdEnabled = v);
        if (!v) _cancelPendingEdSkip();
        _toast(v ? '已开启自动跳过片头/片尾' : '已关闭跳过片头/片尾');
      },
      isWebFullscreen: _isWebFullscreen,
      onToggleWebFullscreen: (wf) => setState(() {
        _isWebFullscreen = wf;
        if (wf) {
          _isFullscreen = false;
          _lightsOff = false;
        }
      }),
      isFullscreen: _isFullscreen,
      onToggleFullscreen: (fs) => setState(() {
        _isFullscreen = fs;
        if (fs) {
          _isWebFullscreen = false;
          _lightsOff = false;
        } else {
          _isWebFullscreen = false;
        }
      }),
    );
  }

  Widget _buildDanmakuBar(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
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
      child: Row(
        children: [
          Text(
            '已装填 ${_danmakus.length} 条弹幕',
            style: TextStyle(
              fontSize: 12.5,
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 12),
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
                  Tooltip(
                    message: '弹幕样式（模式 / 字号 / 颜色）',
                    child: InkWell(
                      onTap: _showDanmakuStyleDialog,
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
                  _BangumiSendCapButton(
                    loading: _sendingDanmaku,
                    onTap: _onSendDanmakuBar,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSeasonInfoAndComments(
    ThemeData theme,
    BangumiDetail detail,
    String seasonTitle,
  ) {
    final isDark = theme.brightness == Brightness.dark;
    final scoreText = FormatUtils.formatScore(detail.score);
    final newEpDesc = FormatUtils.safeText(detail.newEpDesc, '');
    final evaluate = FormatUtils.safeText(detail.evaluate, '');
    final ep = _activeEp;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BiliImage(
              url: detail.cover,
              width: 108,
              height: 146,
              thumbType: BiliThumbType.poster,
              borderRadius: BorderRadius.circular(6),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          seasonTitle,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (scoreText.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        Text(
                          scoreText,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFF9800),
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                      const SizedBox(width: 12),
                      BiliPressScale(
                        child: FilledButton.icon(
                          onPressed: _followBusy ? null : _onToggleFollowSeason,
                          icon: Icon(
                            _followed
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 16,
                          ),
                          label: Text(_followed ? '已追番' : '追番'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _followed
                                ? (isDark
                                    ? BiliTheme.darkFill
                                    : const Color(0xFFE3E5E7))
                                : BiliTheme.biliPink,
                            foregroundColor: _followed
                                ? theme.colorScheme.onSurfaceVariant
                                : Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            minimumSize: const Size(86, 34),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (newEpDesc.isNotEmpty)
                        Text(
                          newEpDesc,
                          style: const TextStyle(
                            color: BiliTheme.biliPink,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      FilterChip(
                        label: const Text(
                          '跳过片头/片尾',
                          style: TextStyle(fontSize: 11.5),
                        ),
                        selected: _skipOpEdEnabled,
                        visualDensity: VisualDensity.compact,
                        onSelected: (v) {
                          setState(() => _skipOpEdEnabled = v);
                          if (!v) _cancelPendingEdSkip();
                          _toast(v ? '已开启自动跳过片头/片尾' : '已关闭跳过片头/片尾');
                        },
                      ),
                    ],
                  ),
                  if (detail.styles.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: detail.styles
                          .where((s) => s.trim().isNotEmpty)
                          .map(
                            (s) => Chip(
                              label: Text(
                                s,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  if (evaluate.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      evaluate,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        // Expandable Episode Comment Section (`BiliCommentSection(oid: ep.aid)`)
        if (ep != null && ep.aid > 0) ...[
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(
              color: isDark ? BiliTheme.darkCard : BiliTheme.lightCanvas,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: theme.dividerColor.withValues(alpha: 0.75),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                InkWell(
                  onTap: () =>
                      setState(() => _commentsExpanded = !_commentsExpanded),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        BiliCommentVectorIcon(
                          color: theme.colorScheme.onSurface,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '本集评论区 · ${_formatEpisodeHeading(ep)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          _commentsExpanded ? '收起' : '展开',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          _commentsExpanded
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedCrossFade(
                  duration: BiliMotion.resolveDuration(
                    context,
                    BiliMotion.panel,
                  ),
                  firstCurve: BiliMotion.easeOutExpo,
                  secondCurve: BiliMotion.easeOutExit,
                  sizeCurve: BiliMotion.easeOutExpo,
                  crossFadeState: _commentsExpanded
                      ? CrossFadeState.showFirst
                      : CrossFadeState.showSecond,
                  firstChild: _commentsExpanded
                      ? Column(
                          children: [
                            const Divider(height: 1),
                            SizedBox(
                              height: 520,
                              child: BiliCommentSection(
                                currentPosition: () => _playerKey.currentState?.currentPosition ?? Duration.zero,
                                key: ValueKey('bangumi-comments-${ep.aid}'),
                                oid: ep.aid,
                                onSeekTimestamp: (target) {
                                  _playerKey.currentState?.seekTo(target);
                                  _toast(
                                    '已跳转至 ${FormatUtils.formatDurationObj(target)}',
                                  );
                                },
                                onRequireLogin: _ensureLogin,
                              ),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                  secondChild: const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEpisodeRail(ThemeData theme, BangumiDetail detail) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Text(
                '正片选集 (${detail.episodes.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: Scrollbar(
            controller: _epScrollCtrl,
            child: ListView.builder(
              controller: _epScrollCtrl,
              padding: const EdgeInsets.symmetric(vertical: 6),
              itemCount: detail.episodes.length,
              itemBuilder: (context, index) {
                final ep = detail.episodes[index];
                final selected = ep.epId == _activeEp?.epId;
                return InkWell(
                  onTap: () => _loadEpisode(ep),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    color: selected
                        ? BiliTheme.biliPink.withValues(alpha: 0.10)
                        : Colors.transparent,
                    child: Row(
                      children: [
                        if (ep.cover.isNotEmpty) ...[
                          Stack(
                            children: [
                              BiliImage(
                                url: ep.cover,
                                width: 72,
                                height: 44,
                                thumbType: BiliThumbType.smallThumb,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              if (selected)
                                Positioned(
                                  left: 4,
                                  bottom: 4,
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.black.withValues(alpha: 0.65),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const BiliLiveEqualizerIcon(
                                      color: BiliTheme.biliPink,
                                      size: 10,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: Text(
                            _formatEpisodeHeading(ep),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                              color: selected
                                  ? BiliTheme.biliPink
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (ep.badge.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: BiliTheme.biliPink,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              ep.badge,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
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
      ],
    );
  }

  Widget _buildEdSkipPromptBanner() {
    final nextEp = _edPendingNextEp;
    final epLabel = nextEp != null
        ? _formatEpisodeHeading(nextEp)
        : _lastEdPromptLabel;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 24,
      child: Center(
        child: BiliOriginPopover(
          visible: nextEp != null,
          origin: Alignment.bottomCenter,
          builder: (_) {
            if (epLabel.isEmpty) return const SizedBox.shrink();
            return Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 460),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xF018191C),
                  borderRadius: BorderRadius.circular(BiliTheme.rMd),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.36),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.skip_next_rounded,
                      size: 17,
                      color: BiliTheme.biliPink,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '进入片尾，3秒后自动播放下一集：$epLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BiliTheme.textStyle(
                          fontSize: 12.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    BiliPressScale(
                      onTap: _cancelPendingEdSkip,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(BiliTheme.rSm),
                        ),
                        child: Text(
                          '取消',
                          style: BiliTheme.textStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final seasonTitle =
        FormatUtils.safeText(detail?.title ?? widget.initialTitle, '番剧详情');
    final epTitle = _activeEp == null
        ? seasonTitle
        : '$seasonTitle - ${_formatEpisodeHeading(_activeEp!)}';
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
          body: Stack(
            fit: StackFit.expand,
            children: [
              _buildPlayer(epTitle),
              _buildEdSkipPromptBanner(),
            ],
          ),
        ),
      );
    }

    final theme = Theme.of(context);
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
                title: Text(
                  seasonTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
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
        body: _loading
            ? const Center(
                child: BiliTvLoadingIndicator(size: 46, label: '正在加载番剧信息...'),
              )
            : _error != null || detail == null
                ? BiliEmptyStateIllustration(
                    type: BiliEmptyIllustrationType.networkError,
                    message: _error ?? '番剧信息加载失败',
                    actionLabel: '重试',
                    onAction: _loadSeason,
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 980;
                      final playerStage = Container(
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
                            child: _buildPlayer(epTitle),
                          ),
                        ),
                      );

                      Widget content;
                      if (!isWide) {
                        content = Scrollbar(
                          controller: _mainScrollCtrl,
                          child: SingleChildScrollView(
                            controller: _mainScrollCtrl,
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                playerStage,
                                _wrapLightsOffScrim(
                                  showLightsOnPill: true,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildDanmakuBar(theme),
                                      const SizedBox(height: 12),
                                      Container(
                                        height: 360,
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.surface,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: theme.dividerColor,
                                          ),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: _buildEpisodeRail(theme, detail),
                                      ),
                                      _buildSeasonInfoAndComments(
                                        theme,
                                        detail,
                                        seasonTitle,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      } else if (_isWidescreen) {
                        final maxStageH =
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
                                      maxHeight: maxStageH,
                                    ),
                                    child: playerStage,
                                  ),
                                ),
                                _wrapLightsOffScrim(
                                  showLightsOnPill: true,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildDanmakuBar(theme),
                                      const SizedBox(height: 10),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            flex: 7,
                                            child: _buildSeasonInfoAndComments(
                                              theme,
                                              detail,
                                              seasonTitle,
                                            ),
                                          ),
                                          const SizedBox(width: 20),
                                          SizedBox(
                                            width: 340,
                                            height: 620,
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color:
                                                    theme.colorScheme.surface,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: theme.dividerColor,
                                                ),
                                              ),
                                              clipBehavior: Clip.antiAlias,
                                              child: _buildEpisodeRail(
                                                theme,
                                                detail,
                                              ),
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
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      playerStage,
                                      _wrapLightsOffScrim(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            _buildDanmakuBar(theme),
                                            _buildSeasonInfoAndComments(
                                              theme,
                                              detail,
                                              seasonTitle,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            // Episode selector rail
                            SizedBox(
                              width: 340,
                              child: _wrapLightsOffScrim(
                                showLightsOnPill: true,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surface,
                                    border: Border(
                                      left: BorderSide(
                                        color: theme.dividerColor
                                            .withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ),
                                  child: _buildEpisodeRail(theme, detail),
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
                              bottom: 24,
                              child: BiliBackToTopButton(
                                controller: _mainScrollCtrl,
                              ),
                            ),
                          _buildEdSkipPromptBanner(),
                        ],
                      );
                    },
                  ),
      ),
    );
  }
}

class _BangumiSendCapButton extends StatefulWidget {
  final bool loading;
  final VoidCallback onTap;

  const _BangumiSendCapButton({required this.loading, required this.onTap});

  @override
  State<_BangumiSendCapButton> createState() => _BangumiSendCapButtonState();
}

class _BangumiSendCapButtonState extends State<_BangumiSendCapButton> {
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
          curve: BiliMotion.easeOutExpo,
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
