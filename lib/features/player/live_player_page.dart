import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';
import '../../core/api/bili_http_client.dart';
import '../../core/api/live_ws_client.dart';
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
import '../../widgets/bili_icons.dart';
import '../../widgets/bili_window_controls.dart';
import '../auth/qr_login_dialog.dart';
import 'bili_video_player.dart';
import 'danmaku_overlay.dart';

enum _LiveMsgKind { danmaku, gift, superChat, guard }

class _LiveChatMessage {
  final String key;
  final _LiveMsgKind kind;
  final String uname;
  final String text;
  final String timeline;
  final bool isSelf;
  final String medalName;
  final int medalLevel;
  final int priceCny;
  final int guardLevel;
  final Color? accentColor;

  const _LiveChatMessage({
    required this.key,
    this.kind = _LiveMsgKind.danmaku,
    required this.uname,
    required this.text,
    required this.timeline,
    this.isSelf = false,
    this.medalName = '',
    this.medalLevel = 0,
    this.priceCny = 0,
    this.guardLevel = 0,
    this.accentColor,
  });
}

class LivePlayerPage extends StatefulWidget {
  final LiveRoomItem room;

  const LivePlayerPage({super.key, required this.room});

  @override
  State<LivePlayerPage> createState() => _LivePlayerPageState();
}

class _LivePlayerPageState extends State<LivePlayerPage> {
  static const Map<String, String> _liveHeaders = {
    'Referer': 'https://live.bilibili.com/',
    'Origin': 'https://live.bilibili.com',
  };

  final GlobalKey<BiliVideoPlayerState> _playerKey = GlobalKey();
  final DanmakuController _liveDanmakuController = DanmakuController();
  final ScrollController _chatScrollCtrl = BiliScrollController();
  final TextEditingController _chatInput = TextEditingController();
  final FocusNode _chatFocusNode = FocusNode();

  final List<_LiveChatMessage> _messages = [];
  final ValueNotifier<List<_LiveChatMessage>> _messagesNotifier =
      ValueNotifier(const []);
  final List<_LiveChatMessage> _pendingChatBatch = [];
  Timer? _chatBatchTimer;
  final Set<String> _seenHistoryKeys = {};
  final List<({String text, DateTime sentAt})> _recentSelfSent = [];

  LiveWsClient? _wsClient;
  StreamSubscription<LiveDanmakuEvent>? _wsEventSub;
  StreamSubscription<bool>? _wsConnSub;
  bool _wsConnected = false;

  bool _loadingChat = true;
  bool _sendingChat = false;
  bool _chatSendHovered = false;
  bool _showChatPanel = true;

  LivePlayInfo? _liveInfo;
  int _realRoomId = 0;
  int _streamerUid = 0;
  int _currentQn = 10000;
  int _currentLineIndex = 0;

  String? _streamUrl;
  String _title = '';
  String _areaName = '';
  int _online = 0;
  bool _isOffline = false;
  bool _loading = true;
  String? _error;

  bool _followingStreamer = false;
  bool _followBusy = false;

  bool _isWidescreen = false;
  bool _isWebFullscreen = false;
  bool _isFullscreen = false;

  int _mediaSeq = 0;
  int _streamSeq = 0;
  int _wsSeq = 0;
  int _msgCounter = 0;

  @override
  void initState() {
    super.initState();
    _mediaSeq++;
    _realRoomId = widget.room.roomId;
    _streamerUid = widget.room.uid;
    _title = FormatUtils.safeText(widget.room.title, '直播间');
    _areaName = FormatUtils.safeText(widget.room.areaName, '');
    _online = widget.room.online;
    _loadStream(reconnectWs: true);
  }

  @override
  void dispose() {
    _mediaSeq++;
    _streamSeq++;
    _wsSeq++;
    _chatBatchTimer?.cancel();
    _chatBatchTimer = null;
    _pendingChatBatch.clear();
    _disposeWs();
    _messagesNotifier.dispose();
    _liveDanmakuController.dispose();
    _chatScrollCtrl.dispose();
    _chatInput.dispose();
    _chatFocusNode.dispose();
    super.dispose();
  }

  void _disposeWs() {
    _wsEventSub?.cancel();
    _wsEventSub = null;
    _wsConnSub?.cancel();
    _wsConnSub = null;
    _wsClient?.dispose();
    _wsClient = null;
    _wsConnected = false;
  }

  void _exitFullscreenModes() {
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
      });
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

  Future<void> _loadStream({int? targetQn, bool reconnectWs = false}) async {
    final sSeq = ++_streamSeq;
    final mSeq = _mediaSeq;
    final reqQn = targetQn ?? _currentQn;
    setState(() {
      _loading = true;
      _error = null;
      _isOffline = false;
    });
    try {
      final info = await VideoApi.fetchLivePlayDetail(
        widget.room.roomId,
        qn: reqQn,
      );
      if (!mounted || sSeq != _streamSeq) return;

      final resolvedRoomId =
          info.realRoomId > 0 ? info.realRoomId : widget.room.roomId;
      final resolvedUid = info.uid > 0 ? info.uid : widget.room.uid;
      final offline = info.liveStatus == 0;

      setState(() {
        _liveInfo = info;
        _realRoomId = resolvedRoomId;
        _streamerUid = resolvedUid;
        _currentQn = info.currentQn > 0 ? info.currentQn : reqQn;
        _currentLineIndex = 0;
        _streamUrl = info.streamUrl.isNotEmpty ? info.streamUrl : null;
        final nextTitle = FormatUtils.safeText(info.title, '');
        if (nextTitle.isNotEmpty) _title = nextTitle;
        final nextArea = FormatUtils.safeText(info.areaName, '');
        if (nextArea.isNotEmpty) _areaName = nextArea;
        if (info.online > 0) _online = info.online;
        _isOffline = offline;
        _loading = false;
        if (offline) {
          _error = '主播当前未开播，稍后再来看看吧';
        } else if (info.streamUrl.isEmpty) {
          _error = '当前直播间未返回可用播放流地址';
        }
      });

      if (resolvedUid > 0) {
        unawaited(_loadStreamerFollowStatus(resolvedUid, mSeq));
      }
      if (reconnectWs) {
        unawaited(_fetchInitialChatHistory(resolvedRoomId, mSeq));
        unawaited(_connectLiveWs(resolvedRoomId));
      }
    } catch (e) {
      if (!mounted || sSeq != _streamSeq) return;
      setState(() {
        _loading = false;
        _error = '直播流解析失败：${FormatUtils.friendlyError(e)}';
      });
    }
  }

  void _switchLiveQuality(int qn) {
    if (qn == _currentQn) return;
    _loadStream(targetQn: qn, reconnectWs: false);
  }

  Future<void> _loadStreamerFollowStatus(int uid, int mediaSeq) async {
    if (uid <= 0 || !await BiliHttpClient.instance.hasLoginCookie()) return;
    if (!mounted || mediaSeq != _mediaSeq) return;
    try {
      final res = await BiliHttpClient.instance.getJson(
        '${BiliConstants.apiBase}/x/relation',
        params: {'fid': uid},
      );
      if (!mounted || mediaSeq != _mediaSeq) return;
      final attr = (res['data']?['attribute'] as num?)?.toInt() ?? 0;
      setState(() => _followingStreamer = attr == 2 || attr == 6);
    } catch (_) {}
  }

  Future<void> _onToggleFollowStreamer() async {
    if (_followBusy || _streamerUid <= 0) return;
    if (!await _ensureLogin() || !mounted) return;
    final prev = _followingStreamer;
    final next = !prev;
    setState(() {
      _followingStreamer = next;
      _followBusy = true;
    });
    try {
      await VideoApi.modifyFollow(fid: _streamerUid, follow: next);
      if (mounted) {
        final uname = FormatUtils.safeText(widget.room.uname, '主播');
        _toast(next ? '已关注 $uname' : '已取消关注');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _followingStreamer = prev);
        _toast(
          FormatUtils.friendlyError(e, '关注操作失败，请稍后重试'),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  /// One-shot initial history backfill so chat starts populated immediately
  /// while the real-time WebSocket connects.
  Future<void> _fetchInitialChatHistory(int realRoomId, int mediaSeq) async {
    try {
      final json = await BiliHttpClient.instance.getJson(
        '${BiliConstants.liveApiBase}/xlive/web-room/v1/dM/gethistory',
        headers: _liveHeaders,
        params: {'roomid': realRoomId, 'room_type': 0},
      );
      if (!mounted || mediaSeq != _mediaSeq) return;
      final roomList = json['data']?['room'] as List? ?? const [];
      bool addedAny = false;
      for (final raw in roomList) {
        if (raw is! Map) continue;
        final text = FormatUtils.safeText(raw['text']?.toString(), '');
        if (text.isEmpty) continue;
        final uname = FormatUtils.safeText(raw['nickname']?.toString(), '观众');
        final timeline = FormatUtils.safeText(raw['timeline']?.toString(), '');
        final uid = raw['uid']?.toString() ?? '';
        final key = '$uid|$timeline|$text';
        if (_seenHistoryKeys.add(key)) {
          String medalName = '';
          int medalLevel = 0;
          final medal = raw['medal'];
          if (medal is List && medal.length >= 2) {
            medalLevel = (medal[0] as num?)?.toInt() ?? 0;
            medalName = FormatUtils.safeText(medal[1]?.toString(), '');
          }
          _messages.add(
            _LiveChatMessage(
              key: key,
              uname: uname,
              text: text,
              timeline: timeline,
              medalName: medalName,
              medalLevel: medalLevel,
            ),
          );
          addedAny = true;
        }
      }
      _trimChatBuffer();
      if (mounted) {
        if (addedAny) {
          _messagesNotifier.value = List<_LiveChatMessage>.of(_messages);
        }
        if (_loadingChat) {
          setState(() => _loadingChat = false);
        }
        if (addedAny) _scrollChatToBottomIfNear(force: true);
      }
    } catch (_) {
      if (mounted && _loadingChat) {
        setState(() => _loadingChat = false);
      }
    }
  }

  Future<void> _connectLiveWs(int realRoomId) async {
    final wsSeq = ++_wsSeq;
    _disposeWs();
    if (mounted) {
      setState(() {});
    }
    if (realRoomId <= 0) return;

    final dmInfo = await VideoApi.fetchLiveDanmuInfo(realRoomId);
    if (!mounted || wsSeq != _wsSeq) return;
    final buvid3 = await BiliHttpClient.instance.getCookieValue('buvid3') ?? '';
    if (!mounted || wsSeq != _wsSeq) return;

    // Dispose any prior client right before attaching the new one.
    _disposeWs();
    final client = LiveWsClient(
      roomId: realRoomId,
      uid: AppState.instance.currentMid,
      token: dmInfo.token,
      wsUrls: dmInfo.wsUrls,
      buvid3: buvid3,
    );
    _wsClient = client;

    _wsConnSub = client.connected.listen((isConn) {
      if (!mounted || wsSeq != _wsSeq) return;
      setState(() {
        _wsConnected = isConn;
        if (isConn) _loadingChat = false;
      });
    });

    _wsEventSub = client.events.listen((event) {
      if (!mounted || wsSeq != _wsSeq) return;
      _onWsEvent(event);
    });
    unawaited(client.connect());
  }

  void _enqueueChatMessage(_LiveChatMessage msg) {
    _pendingChatBatch.add(msg);
    _chatBatchTimer ??= Timer(const Duration(milliseconds: 80), _flushChatBatch);
  }

  void _flushChatBatch() {
    _chatBatchTimer = null;
    if (!mounted || _pendingChatBatch.isEmpty) return;
    _messages.addAll(_pendingChatBatch);
    _pendingChatBatch.clear();
    _trimChatBuffer();
    _messagesNotifier.value = List<_LiveChatMessage>.of(_messages);
    if (_loadingChat) {
      setState(() => _loadingChat = false);
    }
    _scrollChatToBottomIfNear();
  }

  void _onWsEvent(LiveDanmakuEvent event) {
    if (!mounted) return;
    final now = event.timestamp;
    final stamp =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    switch (event.type) {
      case LiveDanmakuEventType.onlineCount:
        if (event.onlineCount > 0 && event.onlineCount != _online) {
          setState(() => _online = event.onlineCount);
        }

      case LiveDanmakuEventType.danmaku:
        final text = event.text.trim();
        if (text.isEmpty) return;

        // Deduplicate self-sent messages echoed back from broadcastlv within 6s
        final cutoff = DateTime.now().subtract(const Duration(seconds: 6));
        _recentSelfSent.removeWhere((e) => e.sentAt.isBefore(cutoff));
        final myMid = AppState.instance.currentMid;
        final myName = AppState.instance.currentUser?.uname ?? '';
        final isMyEcho =
            (myMid > 0 && event.uid == myMid) ||
            (myName.isNotEmpty && event.uname == myName);
        if (isMyEcho) {
          final dupIdx = _recentSelfSent.indexWhere((e) => e.text == text);
          if (dupIdx >= 0) {
            _recentSelfSent.removeAt(dupIdx);
            return;
          }
        }

        final uname = FormatUtils.safeText(event.uname, '观众');
        final key = 'ws-dm-${++_msgCounter}';
        _enqueueChatMessage(
          _LiveChatMessage(
            key: key,
            kind: _LiveMsgKind.danmaku,
            uname: uname,
            text: text,
            timeline: stamp,
            isSelf: isMyEcho,
            medalName: event.fansMedalName,
            medalLevel: event.fansMedalLevel,
            guardLevel: event.guardLevel,
          ),
        );

        // Push immediately onto the live video canvas (normal & fullscreen)
        final posSec =
            (_playerKey.currentState?.currentPosition.inMilliseconds ?? 0) /
                1000.0;
        _liveDanmakuController.addInstantDanmaku(
          DanmakuItem(
            timeSec: posSec,
            mode: 1,
            fontSize: 25,
            color: event.color,
            text: text,
            isSelf: isMyEcho,
            weight: 10,
          ),
        );

      case LiveDanmakuEventType.gift:
        final uname = FormatUtils.safeText(event.uname, '观众');
        final giftLabel = event.text.isNotEmpty
            ? event.text
            : '投喂 ${event.giftName} ×${event.giftNum}';
        _enqueueChatMessage(
          _LiveChatMessage(
            key: 'ws-gift-${++_msgCounter}',
            kind: _LiveMsgKind.gift,
            uname: uname,
            text: giftLabel,
            timeline: stamp,
          ),
        );

      case LiveDanmakuEventType.superChat:
        final uname = FormatUtils.safeText(event.uname, '观众');
        _enqueueChatMessage(
          _LiveChatMessage(
            key: 'ws-sc-${++_msgCounter}',
            kind: _LiveMsgKind.superChat,
            uname: uname,
            text: event.text,
            timeline: stamp,
            priceCny: event.priceCny,
            accentColor: Color(event.color),
          ),
        );

      case LiveDanmakuEventType.guard:
        final uname = FormatUtils.safeText(event.uname, '观众');
        final guardText =
            event.text.isNotEmpty ? event.text : '开通了 ${event.giftName}';
        _enqueueChatMessage(
          _LiveChatMessage(
            key: 'ws-guard-${++_msgCounter}',
            kind: _LiveMsgKind.guard,
            uname: uname,
            text: guardText,
            timeline: stamp,
            guardLevel: event.guardLevel,
          ),
        );
    }
  }

  void _trimChatBuffer() {
    if (_messages.length > 240) {
      _messages.removeRange(0, _messages.length - 240);
    }
  }

  void _scrollChatToBottomIfNear({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_chatScrollCtrl.hasClients) return;
      final pos = _chatScrollCtrl.position;
      if (force || pos.maxScrollExtent - pos.pixels < 120) {
        unawaited(
          BiliSafeScroll.animateTo(
            context,
            _chatScrollCtrl,
            pos.maxScrollExtent,
            duration: BiliMotion.hover,
            curve: BiliMotion.easeOutExpo,
          ),
        );
      }
    });
  }

  Future<void> _sendLiveMessagePayload({
    required String text,
    int color = 0xFFFFFF,
    int mode = 1,
    bool showToastOnError = true,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw Exception('请输入弹幕内容');
    }
    if (!await _ensureLogin()) {
      throw Exception('请先登录哔哩哔哩账号后再发送直播弹幕');
    }
    if (!mounted) {
      throw Exception('页面已关闭');
    }

    try {
      final csrf = await BiliHttpClient.instance.getCsrf();
      if (!mounted) {
        throw Exception('页面已关闭');
      }
      if (csrf == null || csrf.isEmpty) {
        throw const BiliApiException(-101, '登录状态已失效，请重新登录');
      }
      final rgb = color & 0xFFFFFF;
      final roomId = _realRoomId > 0 ? _realRoomId : widget.room.roomId;
      await BiliHttpClient.instance.postForm(
        '${BiliConstants.liveApiBase}/msg/send',
        headers: _liveHeaders,
        data: {
          'bubble': 0,
          'msg': trimmed,
          'color': rgb,
          'mode': mode,
          'fontsize': 25,
          'rnd': DateTime.now().millisecondsSinceEpoch ~/ 1000,
          'roomid': roomId,
          'csrf': csrf,
          'csrf_token': csrf,
        },
      );
      if (!mounted) return;
      final myName = AppState.instance.currentUser?.uname ?? '我';
      final now = DateTime.now();
      final stamp =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

      _recentSelfSent.add((text: trimmed, sentAt: now));
      _messages.add(
        _LiveChatMessage(
          key: 'self-${++_msgCounter}',
          kind: _LiveMsgKind.danmaku,
          uname: myName,
          text: trimmed,
          timeline: stamp,
          isSelf: true,
        ),
      );
      _trimChatBuffer();
      _messagesNotifier.value = List<_LiveChatMessage>.of(_messages);
      _scrollChatToBottomIfNear(force: true);

      final posSec =
          (_playerKey.currentState?.currentPosition.inMilliseconds ?? 0) /
              1000.0;
      _liveDanmakuController.addInstantDanmaku(
        DanmakuItem(
          timeSec: posSec,
          mode: mode,
          fontSize: 25,
          color: 0xFF000000 | rgb,
          text: trimmed,
          isSelf: true,
          weight: 10,
        ),
      );
    } catch (e) {
      if (showToastOnError && mounted) {
        _toast(FormatUtils.friendlyError(e, '弹幕发送失败'), isError: true);
      }
      rethrow;
    }
  }

  Future<void> _sendLiveMessageFromSidebar() async {
    final text = _chatInput.text.trim();
    if (text.isEmpty || _sendingChat) return;
    setState(() => _sendingChat = true);
    try {
      await _sendLiveMessagePayload(text: text, showToastOnError: true);
      if (mounted) _chatInput.clear();
    } catch (_) {
      // Preserve input on login cancel or network failure
    } finally {
      if (mounted) setState(() => _sendingChat = false);
    }
  }

  Future<void> _sendLiveMessageFromPlayer(String text, int color, int mode) {
    return _sendLiveMessagePayload(
      text: text,
      color: color,
      mode: mode,
      showToastOnError: false,
    );
  }

  Widget _buildLivePlayer() {
    final info = _liveInfo;
    final allUrls = <String>[
      if (info != null && info.streamUrl.isNotEmpty) info.streamUrl,
      ...?info?.backupUrls.where((u) => u.isNotEmpty),
    ];
    final safeLineIdx =
        allUrls.isEmpty ? 0 : _currentLineIndex.clamp(0, allUrls.length - 1);
    final activeUrl = allUrls.isNotEmpty ? allUrls[safeLineIdx] : _streamUrl;
    final backupUrls = [
      for (int i = 0; i < allUrls.length; i++)
        if (i != safeLineIdx) allUrls[i],
    ];
    final qualityOptions = (info?.qualities ?? const [])
        .map((q) => VideoQualityOption(qn: q.qn, description: q.description))
        .toList();
    final lineLabels = List.generate(allUrls.length, (i) => '线路 ${i + 1}');

    return BiliVideoPlayer(
      key: _playerKey,
      mediaKey: 'live-$_realRoomId',
      title: _title,
      videoUrl: activeUrl,
      videoBackupUrls: backupUrls,
      isLive: true,
      loadingStream: _loading,
      streamError: _error,
      qualities: qualityOptions,
      currentQuality: _currentQn,
      onQualityChanged: _switchLiveQuality,
      liveLineLabels: lineLabels,
      currentLiveLineIndex: safeLineIdx,
      onSelectLiveLine: (idx) {
        if (idx >= 0 && idx < allUrls.length && idx != _currentLineIndex) {
          setState(() => _currentLineIndex = idx);
          _toast('已切换至线路 ${idx + 1}');
        }
      },
      danmakuController: _liveDanmakuController,
      onSendDanmaku: _sendLiveMessageFromPlayer,
      shareUrl: 'https://live.bilibili.com/$_realRoomId',
      onRetry: () => _loadStream(reconnectWs: false),
      isWidescreen: _isWidescreen,
      onToggleWidescreen: (w) => setState(() => _isWidescreen = w),
      isWebFullscreen: _isWebFullscreen,
      onToggleWebFullscreen: (wf) => setState(() {
        _isWebFullscreen = wf;
        if (wf) _isFullscreen = false;
      }),
      isFullscreen: _isFullscreen,
      onToggleFullscreen: (fs) => setState(() {
        _isFullscreen = fs;
        if (fs) {
          _isWebFullscreen = false;
        } else {
          _isWebFullscreen = false;
        }
      }),
    );
  }

  Widget _buildLiveBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _isOffline ? const Color(0xFF686E75) : BiliTheme.biliPink,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_isOffline) ...[
            const BiliLiveEqualizerIcon(color: Colors.white, size: 11),
            const SizedBox(width: 4),
          ],
          Text(
            _isOffline ? '未开播' : '直播中',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatRow(ThemeData theme, _LiveChatMessage msg) {
    final isDark = theme.brightness == Brightness.dark;

    switch (msg.kind) {
      case _LiveMsgKind.superChat:
        final base = msg.accentColor ?? const Color(0xFF2A60B2);
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: base.withValues(alpha: 0.75)),
            color: base.withValues(alpha: isDark ? 0.24 : 0.10),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                color: base,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        msg.uname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'SC ¥${msg.priceCny}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (msg.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Text(
                    msg.text,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
            ],
          ),
        );

      case _LiveMsgKind.guard:
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF6B4EFF), Color(0xFFD99B26)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '🚢 ${msg.uname} ${msg.text}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
        );

      case _LiveMsgKind.gift:
        return Container(
          margin: const EdgeInsets.only(bottom: 7),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: BiliTheme.biliGold.withValues(alpha: isDark ? 0.16 : 0.14),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '🎁 ${msg.uname} ${msg.text}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? const Color(0xFFFFD166)
                  : const Color(0xFFB56E00),
              height: 1.35,
            ),
          ),
        );

      case _LiveMsgKind.danmaku:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text.rich(
            TextSpan(
              style: TextStyle(
                fontFamily: BiliTheme.fontFamily,
                fontFamilyFallback: BiliTheme.fontFallback,
                fontSize: 12.5,
                height: 1.45,
                leadingDistribution: TextLeadingDistribution.even,
                color: theme.colorScheme.onSurface,
              ),
              children: [
                if (msg.medalName.isNotEmpty)
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Container(
                      margin: const EdgeInsets.only(right: 5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: BiliTheme.biliBlue.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: BiliTheme.biliBlue.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        '${msg.medalName} ${msg.medalLevel}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: BiliTheme.biliBlue,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                TextSpan(
                  text: '${msg.uname}：',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: msg.isSelf
                        ? BiliTheme.biliPink
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                TextSpan(text: msg.text),
              ],
            ),
          ),
        );
    }
  }

  Widget _buildChatPanel(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: 326,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          left: BorderSide(color: theme.dividerColor.withValues(alpha: 0.7)),
        ),
      ),
      child: Column(
        children: [
          // Panel Header with Room Cover + Real-time WebSocket Connection Dot
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: [
                if (widget.room.cover.isNotEmpty) ...[
                  BiliImage(
                    url: widget.room.cover,
                    width: 46,
                    height: 28,
                    thumbType: BiliThumbType.smallThumb,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '实时弹幕',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _wsConnected
                                  ? const Color(0xFF00C853)
                                  : BiliTheme.biliGold,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _wsConnected ? '实时弹幕已连接' : '弹幕连接中...',
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '重新连接弹幕',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  onPressed: () => _connectLiveWs(_realRoomId),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Live Chat List with dedicated ScrollController + Scrollbar + coalesced ValueNotifier
          Expanded(
            child: ValueListenableBuilder<List<_LiveChatMessage>>(
              valueListenable: _messagesNotifier,
              builder: (context, msgs, _) {
                if (_loadingChat && msgs.isEmpty) {
                  return const Center(
                    child: BiliTvLoadingIndicator(
                      size: 36,
                      label: '正在连接弹幕室...',
                    ),
                  );
                }
                if (msgs.isEmpty) {
                  return const BiliEmptyStateIllustration(
                    type: BiliEmptyIllustrationType.empty,
                    size: 56,
                    message: '暂无弹幕，发一条活跃气氛吧',
                  );
                }
                return Scrollbar(
                  controller: _chatScrollCtrl,
                  child: ListView.builder(
                    controller: _chatScrollCtrl,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    itemCount: msgs.length,
                    itemBuilder: (context, index) =>
                        _buildChatRow(theme, msgs[index]),
                  ),
                );
              },
            ),
          ),

          const Divider(height: 1),
          // Unified 8px Live Chat Input Capsule
          Container(
            padding: const EdgeInsets.all(10),
            color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: isDark ? BiliTheme.darkFill : BiliTheme.lightCanvas,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: theme.dividerColor.withValues(alpha: 0.7),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _chatInput,
                      focusNode: _chatFocusNode,
                      maxLength: 40,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendLiveMessageFromSidebar(),
                      style: const TextStyle(fontSize: 12.5),
                      decoration: const InputDecoration(
                        counterText: '',
                        hintText: '发个弹幕和主播互动吧~',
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
                  MouseRegion(
                    cursor: _sendingChat
                        ? SystemMouseCursors.basic
                        : SystemMouseCursors.click,
                    onEnter: (_) => setState(() => _chatSendHovered = true),
                    onExit: (_) => setState(() => _chatSendHovered = false),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _sendingChat ? null : _sendLiveMessageFromSidebar,
                      child: AnimatedContainer(
                        duration: BiliMotion.resolveDuration(
                          context,
                          BiliMotion.hover,
                        ),
                        curve: BiliMotion.easeOutExpo,
                        width: 58,
                        height: 36,
                        color: _sendingChat
                            ? BiliTheme.biliBlue.withValues(alpha: 0.6)
                            : (_chatSendHovered
                                ? BiliTheme.biliBlueHover
                                : BiliTheme.biliBlue),
                        alignment: Alignment.center,
                        child: Text(
                          _sendingChat ? '...' : '发送',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inFullscreen = _isFullscreen || _isWebFullscreen;
    if (inFullscreen) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _exitFullscreenModes();
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: _buildLivePlayer(),
        ),
      );
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final uname = FormatUtils.safeText(widget.room.uname, '主播');
    final metaParts = <String>[
      uname,
      if (_areaName.isNotEmpty) _areaName,
      '房间号 $_realRoomId',
    ];
    final showOfflineCard =
        !_loading && (_isOffline || (_error != null && _streamUrl == null));

    return PopScope(
      canPop: true,
      child: Scaffold(
      appBar: BiliWindowAppBar(
        title: Row(
          children: [
            _buildLiveBadge(),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _showChatPanel && !_isWidescreen ? '隐藏弹幕侧栏' : '展开弹幕侧栏',
            icon: BiliDanmakuToggleIcon(
              enabled: _showChatPanel && !_isWidescreen,
              color: (_showChatPanel && !_isWidescreen)
                  ? theme.colorScheme.onSurface
                  : theme.colorScheme.onSurfaceVariant,
              size: 20,
            ),
            onPressed: () {
              setState(() {
                if (_isWidescreen) {
                  _isWidescreen = false;
                  _showChatPanel = true;
                } else {
                  _showChatPanel = !_showChatPanel;
                }
              });
            },
          ),
          IconButton(
            tooltip: '刷新直播流',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _loadStream(reconnectWs: !_wsConnected),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final showSideChat =
              _showChatPanel && !_isWidescreen && constraints.maxWidth >= 860;
          return Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: showOfflineCard
                              ? Container(
                                  color: isDark
                                      ? BiliTheme.darkCard
                                      : BiliTheme.lightBg,
                                  child: BiliEmptyStateIllustration(
                                    type: _isOffline
                                        ? BiliEmptyIllustrationType.empty
                                        : BiliEmptyIllustrationType
                                            .networkError,
                                    message: _error ?? '主播当前未开播',
                                    subtitle: _isOffline
                                        ? '可以留在弹幕室等待开播或点击刷新状态'
                                        : null,
                                    actionLabel: '重新加载直播流',
                                    onAction: () =>
                                        _loadStream(reconnectWs: false),
                                  ),
                                )
                              : _buildLivePlayer(),
                        ),
                      ),
                    ),
                    // Streamer Info Bar with `+ 关注主播` / `已关注` & Live Popularity
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        border: Border(
                          top: BorderSide(
                            color: theme.dividerColor.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          BiliAvatar(
                            url: widget.room.face,
                            radius: 22,
                            onTap: () => AppNavigator.openSpace(
                              context,
                              _streamerUid,
                              uname: uname,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  metaParts.join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: BiliTheme.biliPink.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const BiliLiveEqualizerIcon(
                                  color: BiliTheme.biliPink,
                                  size: 12,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '人气 ${FormatUtils.formatCount(_online)}',
                                  style: const TextStyle(
                                    color: BiliTheme.biliPink,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_streamerUid > 0) ...[
                            const SizedBox(width: 10),
                            BiliPressScale(
                              child: FilledButton(
                                onPressed: _followBusy
                                    ? null
                                    : _onToggleFollowStreamer,
                                style: FilledButton.styleFrom(
                                  backgroundColor: _followingStreamer
                                      ? (isDark
                                          ? BiliTheme.darkFill
                                          : const Color(0xFFE3E5E7))
                                      : BiliTheme.biliBlue,
                                  foregroundColor: _followingStreamer
                                      ? theme.colorScheme.onSurfaceVariant
                                      : Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  minimumSize: const Size(88, 32),
                                ),
                                child: Text(
                                  _followingStreamer ? '已关注' : '+ 关注主播',
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              ClipRect(
                child: AnimatedContainer(
                  duration: BiliMotion.resolveDuration(
                    context,
                    const Duration(milliseconds: 210),
                  ),
                  curve: BiliMotion.easeOutExpo,
                  width: showSideChat ? 326 : 0,
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: 326,
                    maxWidth: 326,
                    minHeight: constraints.maxHeight,
                    maxHeight: constraints.maxHeight,
                    child: ExcludeFocus(
                      excluding: !showSideChat,
                      child: IgnorePointer(
                        ignoring: !showSideChat,
                        child: AnimatedOpacity(
                          duration: BiliMotion.resolveDuration(
                            context,
                            const Duration(milliseconds: 180),
                          ),
                          curve: showSideChat
                              ? BiliMotion.easeOutExpo
                              : BiliMotion.easeOutExit,
                          opacity: showSideChat ? 1.0 : 0.0,
                          child: _buildChatPanel(theme),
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
      ),
    );
  }
}
