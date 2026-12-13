import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/message_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_scroll.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/message_models.dart';
import '../../models/user_models.dart';
import '../../widgets/bili_icons.dart';
import '../../widgets/bili_window_controls.dart';
import '../../widgets/bili_skeleton.dart';
import '../auth/qr_login_dialog.dart';

class MessagesPage extends StatefulWidget {
  final WhisperSession? initialDirectSession;

  const MessagesPage({super.key, this.initialDirectSession});

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  int _section = 0; // 0: 我的私信, 1: 回复我的, 2: @ 我的, 3: 收到的赞
  int _lastMid = 0;
  int _sectionLoadSeq = 0;
  int _chatLoadSeq = 0;

  List<WhisperSession> _sessions = [];
  WhisperSession? _activeSession;
  List<WhisperMessage> _chatMessages = [];
  bool _loadingSessions = false;
  bool _loadingChat = false;
  bool _sending = false;
  final Map<int, TextEditingValue> _drafts = {};
  final TextEditingController _msgInput = TextEditingController();
  late final FocusNode _msgFocusNode;

  final ScrollController _sessionsScroll = BiliScrollController();
  final ScrollController _chatScroll = BiliScrollController();
  final ScrollController _repliesScroll = BiliScrollController();
  final ScrollController _atsScroll = BiliScrollController();
  final ScrollController _likesScroll = BiliScrollController();

  List<ReplyMessageItem> _replies = [];
  List<AtMessageItem> _ats = [];
  List<LikeMessageItem> _likes = [];
  bool _loadingFeed = false;
  bool _loadingMore = false;
  MessageCursor? _cursor;
  String? _error;

  @override
  void initState() {
    super.initState();
    _msgFocusNode = FocusNode(onKeyEvent: _handleComposerKey);
    _lastMid = AppState.instance.currentMid;
    // Listen strictly to authNotifier so refreshUnread() never re-triggers _loadSection()!
    AppState.instance.authNotifier.addListener(_onAuthChanged);
    if (AppState.instance.isLoggedIn) {
      _loadSection(0);
    }
  }

  @override
  void dispose() {
    AppState.instance.authNotifier.removeListener(_onAuthChanged);
    _msgInput.dispose();
    _msgFocusNode.dispose();
    _sessionsScroll.dispose();
    _chatScroll.dispose();
    _repliesScroll.dispose();
    _atsScroll.dispose();
    _likesScroll.dispose();
    super.dispose();
  }

  KeyEventResult _handleComposerKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      // Allow IME candidate selection Enter without prematurely sending
      final composing = _msgInput.value.composing;
      if (composing.isValid && !composing.isCollapsed) {
        return KeyEventResult.ignored;
      }
      final keys = HardwareKeyboard.instance.logicalKeysPressed;
      final shiftDown = keys.contains(LogicalKeyboardKey.shiftLeft) ||
          keys.contains(LogicalKeyboardKey.shiftRight);
      if (!shiftDown) {
        _sendMessage();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _onAuthChanged() {
    final nextMid = AppState.instance.currentMid;
    if (nextMid == _lastMid) return;
    _lastMid = nextMid;
    _sectionLoadSeq++;
    _chatLoadSeq++;

    _drafts.clear();
    _msgInput.clear();
    // Wipe all previous account private DMs & notifications immediately
    setState(() {
      _sessions = [];
      _activeSession = null;
      _chatMessages = [];
      _replies = [];
      _ats = [];
      _likes = [];
      _loadingSessions = false;
      _loadingChat = false;
      _loadingFeed = false;
      _loadingMore = false;
      _cursor = null;
      _sending = false;
      _error = null;
    });

    if (nextMid > 0) {
      _loadSection(_section);
    }
  }

  Future<void> _loadSection(int index) async {
    final seq = ++_sectionLoadSeq;
    setState(() {
      _section = index;
      _error = null;
      _loadingMore = false;
      _cursor = null;
    });
    if (!AppState.instance.isLoggedIn) return;

    try {
      if (index == 0) {
        setState(() => _loadingSessions = true);
        final list = await MessageApi.fetchWhisperSessions();
        if (!mounted || seq != _sectionLoadSeq) return;

        final merged = List<WhisperSession>.from(list);
        if (widget.initialDirectSession != null) {
          final target = widget.initialDirectSession!;
          final existsIdx =
              merged.indexWhere((s) => s.talkerId == target.talkerId);
          if (existsIdx < 0) {
            merged.insert(0, target);
          }
        }

        setState(() {
          _sessions = merged;
          _loadingSessions = false;
        });

        final toSelect = widget.initialDirectSession != null
            ? merged.firstWhere(
                (s) => s.talkerId == widget.initialDirectSession!.talkerId,
                orElse: () => merged.first,
              )
            : (_activeSession != null &&
                    merged.any((s) => s.talkerId == _activeSession!.talkerId)
                ? _activeSession
                : (merged.isNotEmpty ? merged.first : null));
        if (toSelect != null) {
          _selectSession(toSelect);
        }
      } else {
        setState(() => _loadingFeed = true);
        await _loadFeedPage(seq);
        if (!mounted || seq != _sectionLoadSeq) return;
      }
      AppState.instance.refreshUnread();
    } catch (e) {
      if (!mounted || seq != _sectionLoadSeq) return;
      setState(() {
        _loadingSessions = false;
        _loadingFeed = false;
        _error = FormatUtils.friendlyError(e);
      });
    }
  }

  Future<void> _loadFeedPage(int seq, {MessageCursor? cursor}) async {
    Future<void> append<T>(
      Future<MessagePage<T>> future,
      List<T> list,
      int Function(T) getId,
    ) async {
      final page = await future;
      if (!mounted || seq != _sectionLoadSeq) return;
      setState(() {
        if (cursor == null) list.clear();
        final seen = list.map(getId).toSet();
        list.addAll(page.items.where((e) => getId(e) == 0 || seen.add(getId(e))));
        _cursor = page.next;
        _loadingFeed = false;
        _loadingMore = false;
      });
    }
    switch (_section) {
      case 1:
        await append(MessageApi.fetchReplyMessages(cursor: cursor), _replies, (e) => e.id);
      case 2:
        await append(MessageApi.fetchAtMessages(cursor: cursor), _ats, (e) => e.id);
      case 3:
        await append(MessageApi.fetchLikeMessages(cursor: cursor), _likes, (e) => e.id);
    }
  }

  Future<void> _loadEarlier() async {
    final cursor = _cursor;
    if (_loadingMore || _loadingFeed || cursor == null) return;
    final seq = _sectionLoadSeq;
    setState(() => _loadingMore = true);
    try {
      await _loadFeedPage(seq, cursor: cursor);
    } catch (e) {
      if (!mounted || seq != _sectionLoadSeq) return;
      setState(() => _loadingMore = false);
      BiliToast.show(context, FormatUtils.friendlyError(e, '加载更早消息失败'), isError: true);
    }
  }

  Widget _loadEarlierButton() {
    return Center(
      child: TextButton(
        onPressed: _loadingMore ? null : _loadEarlier,
        child: Text(_loadingMore ? '正在加载…' : '加载更早的消息'),
      ),
    );
  }

  Future<void> _selectSession(WhisperSession session) async {
    final seq = ++_chatLoadSeq;
    final previous = _activeSession?.talkerId;
    if (previous != session.talkerId) {
      if (previous != null && _msgInput.text.isNotEmpty) {
        _drafts[previous] = _msgInput.value.copyWith(composing: TextRange.empty);
      }
      _msgInput.value = _drafts.remove(session.talkerId) ?? TextEditingValue.empty;
      _chatMessages = [];
    }
    setState(() {
      _activeSession = session;
      _loadingChat = true;
    });
    try {
      final msgs = await MessageApi.fetchSessionMessages(
        talkerId: session.talkerId,
      );
      if (!mounted || seq != _chatLoadSeq) return;
      setState(() {
        _chatMessages = msgs;
        _loadingChat = false;
        final idx = _sessions.indexWhere((s) => s.talkerId == session.talkerId);
        if (idx >= 0) {
          _sessions[idx] = _sessions[idx].copyWith(unreadCount: 0);
        }
      });
      _scrollChatToBottom(seq);
      if (msgs.isNotEmpty) {
        await MessageApi.markSessionRead(
          talkerId: session.talkerId,
          ackSeqno: msgs.last.msgSeqno,
        );
        if (mounted && seq == _chatLoadSeq) {
          AppState.instance.refreshUnread();
        }
      }
    } catch (e) {
      if (!mounted || seq != _chatLoadSeq) return;
      setState(() => _loadingChat = false);
      BiliToast.show(
        context,
        '消息记录加载失败：${FormatUtils.friendlyError(e)}',
        isError: true,
      );
    }
  }

  void _scrollChatToBottom([int? expectedSeq]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_chatScroll.hasClients) return;
      if (expectedSeq != null && expectedSeq != _chatLoadSeq) return;
      _chatScroll.jumpTo(_chatScroll.position.maxScrollExtent);
    });
  }

  Future<void> _sendMessage() async {
    final text = _msgInput.text.trim();
    final session = _activeSession;
    final me = AppState.instance.currentUser;
    if (text.isEmpty || session == null || me == null || _sending) return;

    final draft = _msgInput.text;
    setState(() => _sending = true);
    try {
      await MessageApi.sendWhisperMessage(
        senderUid: me.mid,
        receiverUid: session.talkerId,
        content: text,
      );
      if (!mounted || _lastMid != me.mid) return;
      if (_activeSession?.talkerId != session.talkerId) {
        if (_drafts[session.talkerId]?.text == draft) _drafts.remove(session.talkerId);
        setState(() => _sending = false);
        return;
      }
      if (_msgInput.text == draft) _msgInput.clear();
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      setState(() {
        _chatMessages = [
          ..._chatMessages,
          WhisperMessage(
            msgKey: nowSec,
            msgSeqno:
                (_chatMessages.isNotEmpty ? _chatMessages.last.msgSeqno : 0) +
                    1,
            senderUid: me.mid,
            receiverId: session.talkerId,
            msgType: 1,
            displayText: text,
            timestamp: nowSec,
          ),
        ];
        final idx = _sessions.indexWhere((s) => s.talkerId == session.talkerId);
        if (idx >= 0) {
          _sessions[idx] = _sessions[idx].copyWith(
            lastMessagePreview: text,
            lastTimestamp: nowSec,
          );
        }
        _sending = false;
      });
      _scrollChatToBottom(_chatLoadSeq);
    } catch (e) {
      if (!mounted || _lastMid != me.mid) return;
      setState(() => _sending = false);
      BiliToast.show(
        context,
        '私信发送失败：${FormatUtils.friendlyError(e)}',
        isError: true,
      );
    }
  }

  Future<void> _openNotificationTarget(NotificationTarget target, String title) async {
    if (target.isVideo) {
      AppNavigator.openVideo(
        context,
        bvid: target.bvid,
        cue: target.cue,
        aid: target.oid > 0 ? target.oid : null,
        title: title,
        targetRpid: target.rpid,
        targetRootRpid: target.rootRpid,
      );
      return;
    }
    if (target.canLocate) {
      await AppNavigator.openComments(
        context,
        oid: target.oid,
        type: target.type!,
        targetRpid: target.rpid,
        targetRootRpid: target.rootRpid,
      );
      return;
    }
    final url = target.webUrl;
    if (url != null) {
      final open = await showBiliDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('在浏览器查看原文'),
          content: Text(FormatUtils.safeText(title, url.toString()), maxLines: 3, overflow: TextOverflow.ellipsis),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('打开网页')),
          ],
        ),
      );
      if (open != true || !mounted) return;
      try {
        if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
      } catch (_) {
        // Fall through to the inline error.
      }
    }
    if (mounted) {
      BiliToast.show(context, '暂时无法打开该内容', icon: Icons.info_outline_rounded);
    }
  }

  Widget _notificationFooter(int time, NotificationTarget target, String title) {
    final theme = Theme.of(context);
    final color = BiliTheme.linkColorFor(theme.brightness);
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (time > 0)
          Text(FormatUtils.formatFullDateTime(time),
            style: theme.textTheme.bodySmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            )),
        if (target.canLocate || target.isVideo || target.webUrl != null)
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: color, visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            onPressed: () => _openNotificationTarget(target, title),
            icon: Icon(target.canLocate ? Icons.my_location_rounded :
                target.isVideo ? Icons.play_circle_outline_rounded : Icons.open_in_new_rounded, size: 16),
            label: Text(target.canLocate ? '定位评论' : target.isVideo ? '查看视频' : '查看原文'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isStandalone = widget.initialDirectSession != null;

    final body = ValueListenableBuilder<BiliUser?>(
      valueListenable: AppState.instance.authNotifier,
      builder: (context, user, _) {
        if (user == null) {
          return BiliEmptyStateIllustration(
            type: BiliEmptyIllustrationType.loginRequired,
            message: '登录后即可使用 B 站私信聊天、@我的与回复通知',
            actionLabel: '扫码登录',
            onAction: () => QrLoginDialog.show(context),
          );
        }

        return Row(
          children: [
            // Left Message Center Navigation
            Container(
              width: MediaQuery.textScalerOf(context).scale(14) > 16 ? 196 : 174,
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(right: BorderSide(color: theme.dividerColor)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 12, 10),
                    child: Row(
                      children: [
                        BiliMessageEnvelopeIcon(
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          '消息中心',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ValueListenableBuilder<UnreadSummary>(
                    valueListenable: AppState.instance.unreadNotifier,
                    builder: (context, unread, _) {
                      const navSlotHeight = 44.0;
                      return Stack(
                        children: [
                          Column(
                            children: [
                              _navItem(
                                0,
                                (_, color) => BiliMessageEnvelopeIcon(
                                  size: 18,
                                  color: color,
                                ),
                                '我的私信',
                                unread.whisper,
                                navSlotHeight,
                                theme,
                              ),
                              _navItem(
                                1,
                                (_, color) => BiliCommentVectorIcon(
                                  size: 18,
                                  color: color,
                                ),
                                '回复我的',
                                unread.reply,
                                navSlotHeight,
                                theme,
                              ),
                              _navItem(
                                2,
                                (_, color) => BiliAtVectorIcon(
                                  size: 18,
                                  color: color,
                                ),
                                '@ 我的',
                                unread.at,
                                navSlotHeight,
                                theme,
                              ),
                              _navItem(
                                3,
                                (active, color) => BiliLikeVectorIcon(
                                  active: active,
                                  size: 18,
                                  color: color,
                                ),
                                '收到的赞',
                                unread.like,
                                navSlotHeight,
                                theme,
                              ),
                            ],
                          ),
                          Positioned(
                            left: 0,
                            top: 0,
                            child: BiliSpringPillIndicator(
                              index: _section,
                              slotHeight: navSlotHeight,
                              pillWidth: 3.0,
                              pillHeight: 18.0,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: OutlinedButton.icon(
                      onPressed: () => _loadSection(_section),
                      icon: BiliRefreshVectorIcon(
                        color: theme.colorScheme.onSurface,
                        size: 15,
                      ),
                      label: const Text('刷新消息'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 36),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Right Content Panel
            Expanded(
              child: switch (_section) {
                0 => _buildWhisperPanel(theme),
                1 => _buildRepliesPanel(theme),
                2 => _buildAtPanel(theme),
                _ => _buildLikesPanel(theme),
              },
            ),
          ],
        );
      },
    );

    if (isStandalone) {
      return Scaffold(
        appBar: const BiliWindowAppBar(title: Text('消息与私信')),
        body: body,
      );
    }
    return body;
  }

  Widget _navItem(
    int idx,
    Widget Function(bool active, Color color) iconBuilder,
    String title,
    int unreadCount,
    double slotHeight,
    ThemeData theme,
  ) {
    final active = _section == idx;
    final primary = theme.colorScheme.primary;
    final iconColor = active ? primary : theme.colorScheme.onSurfaceVariant;
    return SizedBox(
      height: slotHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: BiliPressScale(
          onTap: () => _loadSection(idx),
          child: AnimatedContainer(
            duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
            curve: BiliMotion.easeOutExpo,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color:
                  active ? primary.withValues(alpha: 0.1) : Colors.transparent,
              borderRadius: BorderRadius.circular(BiliTheme.rMd),
            ),
            child: Row(
              children: [
                iconBuilder(active, iconColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                      color: active ? primary : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                if (unreadCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: BiliTheme.biliPink,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      unreadCount > 99 ? '99+' : '$unreadCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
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

  Widget _buildErrorView(String message) {
    return BiliEmptyStateIllustration(
      type: BiliEmptyIllustrationType.networkError,
      message: '加载失败：$message',
      actionLabel: '重试',
      onAction: () => _loadSection(_section),
    );
  }

  Widget _buildWhisperPanel(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final meMid = AppState.instance.currentUser?.mid ?? 0;

    return Row(
      children: [
        // Sessions List
        Container(
          width: 268,
          decoration: BoxDecoration(
            color: isDark ? BiliTheme.darkCanvas : BiliTheme.lightBg,
            border: Border(right: BorderSide(color: theme.dividerColor)),
          ),
          child: _loadingSessions && _sessions.isEmpty
              ? const BiliListSkeleton(
                  itemCount: 7,
                  padding: EdgeInsets.all(14),
                  avatarSize: 38,
                )
              : _error != null && _sessions.isEmpty
                  ? _buildErrorView(_error!)
                  : _sessions.isEmpty
                      ? const BiliEmptyStateIllustration(
                          type: BiliEmptyIllustrationType.empty,
                          message: '暂无私信会话',
                          subtitle: '可前往任意 UP 主空间点击「发私信」',
                          size: 58,
                        )
                      : Scrollbar(
                          controller: _sessionsScroll,
                          child: ListView.builder(
                            controller: _sessionsScroll,
                            itemCount: _sessions.length,
                            itemBuilder: (context, index) {
                              final s = _sessions[index];
                              final selected =
                                  _activeSession?.talkerId == s.talkerId;
                              return InkWell(
                                onTap: () => _selectSession(s),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 11,
                                  ),
                                  color: selected
                                      ? theme.colorScheme.primary
                                          .withValues(alpha: 0.1)
                                      : Colors.transparent,
                                  child: Row(
                                    children: [
                                      Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          BiliAvatar(
                                            url: s.talkerAvatar,
                                            radius: 20,
                                          ),
                                          if (s.unreadCount > 0)
                                            Positioned(
                                              right: -2,
                                              top: -2,
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 5,
                                                  vertical: 1,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: BiliTheme.biliPink,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  s.unreadCount > 99
                                                      ? '99+'
                                                      : '${s.unreadCount}',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    fontFeatures: [
                                                      FontFeature
                                                          .tabularFigures(),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    FormatUtils.safeText(
                                                      s.talkerName,
                                                      '用户 ${s.talkerId}',
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                                if (s.lastTimestamp > 0) ...[
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    FormatUtils.formatTimestamp(
                                                      s.lastTimestamp,
                                                    ),
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontFeatures: const [
                                                        FontFeature
                                                            .tabularFigures(),
                                                      ],
                                                      color: theme.colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              s.lastMessagePreview.isEmpty
                                                  ? '点击开始聊天'
                                                  : s.lastMessagePreview,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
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
        ),
        // Active Chat Thread
        Expanded(
          child: _activeSession == null
              ? const BiliEmptyStateIllustration(
                  type: BiliEmptyIllustrationType.empty,
                  message: '选择一个会话查看私信',
                )
              : Column(
                  children: [
                    // Chat Header
                    Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        border: Border(
                          bottom: BorderSide(color: theme.dividerColor),
                        ),
                      ),
                      child: Row(
                        children: [
                          BiliAvatar(
                            url: _activeSession!.talkerAvatar,
                            radius: 16,
                            onTap: () => AppNavigator.openSpace(
                              context,
                              _activeSession!.talkerId,
                              uname: _activeSession!.talkerName,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: BiliHoverLink(
                                text: FormatUtils.safeText(
                                  _activeSession!.talkerName,
                                  '用户 ${_activeSession!.talkerId}',
                                ),
                                onTap: () => AppNavigator.openSpace(
                                  context,
                                  _activeSession!.talkerId,
                                  uname: _activeSession!.talkerName,
                                ),
                                style: BiliTheme.textStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: '刷新消息记录',
                            icon: const Icon(Icons.refresh, size: 18),
                            onPressed: () => _selectSession(_activeSession!),
                          ),
                        ],
                      ),
                    ),
                    // Messages List
                    Expanded(
                      child: _loadingChat
                          ? const Center(
                              child: BiliTvLoadingIndicator(
                                size: 38,
                                label: '加载聊天记录...',
                              ),
                            )
                          : Scrollbar(
                              controller: _chatScroll,
                              child: ListView.builder(
                                controller: _chatScroll,
                                padding: const EdgeInsets.all(18),
                                itemCount: _chatMessages.length,
                                itemBuilder: (context, index) {
                                  final m = _chatMessages[index];
                                  final isMe = m.senderUid == meMid;
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 14),
                                    child: Row(
                                      mainAxisAlignment: isMe
                                          ? MainAxisAlignment.end
                                          : MainAxisAlignment.start,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (!isMe) ...[
                                          BiliAvatar(
                                            url: _activeSession!.talkerAvatar,
                                            radius: 16,
                                          ),
                                          const SizedBox(width: 10),
                                        ],
                                        Flexible(
                                          child: Column(
                                            crossAxisAlignment: isMe
                                                ? CrossAxisAlignment.end
                                                : CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                constraints:
                                                    const BoxConstraints(
                                                  maxWidth: 460,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 13,
                                                  vertical: 9,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: isMe
                                                      ? (isDark
                                                          ? const Color(
                                                              0xFF1674B8,
                                                            )
                                                          : const Color(
                                                              0xFF008AC5,
                                                            ))
                                                      : (isDark
                                                          ? BiliTheme.darkCard
                                                          : BiliTheme
                                                              .lightFill),
                                                  borderRadius:
                                                      BorderRadius.only(
                                                    topLeft:
                                                        const Radius.circular(
                                                      12,
                                                    ),
                                                    topRight:
                                                        const Radius.circular(
                                                      12,
                                                    ),
                                                    bottomLeft: Radius.circular(
                                                      isMe ? 12 : 3,
                                                    ),
                                                    bottomRight:
                                                        Radius.circular(
                                                      isMe ? 3 : 12,
                                                    ),
                                                  ),
                                                ),
                                                child: m.imageUrl.isNotEmpty
                                                    ? SizedBox(
                                                        width: 220,
                                                        height: 150,
                                                        child: BiliImage(
                                                          url: m.imageUrl,
                                                          width: 220,
                                                          height: 150,
                                                          fit: BoxFit.cover,
                                                          thumbType:
                                                              BiliThumbType
                                                                  .photo,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(
                                                            BiliTheme.rMd,
                                                          ),
                                                        ),
                                                      )
                                                    : m.shareBvid.isNotEmpty
                                                        ? InkWell(
                                                            onTap: () =>
                                                                AppNavigator
                                                                    .openVideo(
                                                              context,
                                                              bvid: m.shareBvid,
                                                              title:
                                                                  m.shareTitle,
                                                            ),
                                                            child: Text(
                                                              m.displayText,
                                                              style: TextStyle(
                                                                fontSize: 14,
                                                                decoration:
                                                                    TextDecoration
                                                                        .underline,
                                                                color: isMe
                                                                    ? Colors
                                                                        .white
                                                                    : BiliTheme
                                                                        .linkColorFor(
                                                                        theme
                                                                            .brightness,
                                                                      ),
                                                              ),
                                                            ),
                                                          )
                                                        : SelectableText(
                                                            m.displayText,
                                                            style: TextStyle(
                                                              fontSize: 14,
                                                              height: 1.45,
                                                              color: isMe
                                                                  ? Colors.white
                                                                  : theme
                                                                      .colorScheme
                                                                      .onSurface,
                                                            ),
                                                          ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                FormatUtils.formatTimestamp(
                                                  m.timestamp,
                                                ),
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontFeatures: const [
                                                    FontFeature
                                                        .tabularFigures(),
                                                  ],
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (isMe) ...[
                                          const SizedBox(width: 10),
                                          BiliAvatar(
                                            url: AppState
                                                    .instance.currentUser?.face ??
                                                '',
                                            radius: 16,
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                    ),
                    // Composer Bar
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        border: Border(
                          top: BorderSide(color: theme.dividerColor),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _msgInput,
                              focusNode: _msgFocusNode,
                              minLines: 1,
                              maxLines: 3,
                              keyboardType: TextInputType.multiline,
                              textInputAction: TextInputAction.newline,
                              decoration: const InputDecoration(
                                hintText: '发一条私信... (Enter 发送，Shift+Enter 换行)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          BiliPressScale(
                            enabled: !_sending,
                            child: FilledButton.icon(
                              onPressed: _sending ? null : _sendMessage,
                              icon: const Icon(Icons.send_rounded, size: 16),
                              label: Text(_sending ? '发送中' : '发送'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildRepliesPanel(ThemeData theme) {
    if (_loadingFeed) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: const BiliListSkeleton(
            itemCount: 6,
            padding: EdgeInsets.all(20),
            avatarSize: 40,
          ),
        ),
      );
    }
    if (_error != null) return _buildErrorView(_error!);
    if (_replies.isEmpty) {
      return const BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.empty,
        message: '暂无回复通知',
      );
    }

    return Scrollbar(
      controller: _repliesScroll,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView.separated(
            controller: _repliesScroll,
            padding: const EdgeInsets.all(20),
            itemCount: _replies.length + (_cursor == null ? 0 : 1),
            separatorBuilder: (_, _) => const Divider(height: 20),
            itemBuilder: (context, index) {
              if (index == _replies.length) return _loadEarlierButton();
              final item = _replies[index];
              final senderName = FormatUtils.safeText(item.senderName, '匿名用户');
              return InkWell(
                borderRadius: BorderRadius.circular(BiliTheme.rMd),
                onTap: () => _openNotificationTarget(item.target, item.title),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BiliAvatar(
                        url: item.senderAvatar,
                        radius: 20,
                        onTap: () => AppNavigator.openSpace(
                          context,
                          item.senderMid,
                          uname: item.senderName,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                BiliHoverLink(
                                  text: senderName,
                                  onTap: item.senderMid > 0
                                      ? () => AppNavigator.openSpace(
                                            context,
                                            item.senderMid,
                                            uname: item.senderName,
                                          )
                                      : null,
                                  style: BiliTheme.textStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                                Text(
                                  ' 回复了我的${item.business.isEmpty ? '评论' : item.business}',
                                  style: BiliTheme.textStyle(
                                    fontSize: 14,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              item.sourceContent,
                              style:
                                  const TextStyle(fontSize: 14, height: 1.45),
                            ),
                            if (item.targetContent.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    left: BorderSide(
                                      color: theme.dividerColor,
                                      width: 3,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  item.targetContent,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            _notificationFooter(item.replyTime, item.target, item.title),
                          ],
                        ),
                      ),
                      if (item.image.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        BiliImage(
                          url: item.image,
                          width: 84,
                          height: 52,
                          thumbType: BiliThumbType.micro,
                          borderRadius: BorderRadius.circular(BiliTheme.rSm),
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
    );
  }

  Widget _buildAtPanel(ThemeData theme) {
    if (_loadingFeed) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: const BiliListSkeleton(
            itemCount: 6,
            padding: EdgeInsets.all(20),
            avatarSize: 40,
          ),
        ),
      );
    }
    if (_error != null) return _buildErrorView(_error!);
    if (_ats.isEmpty) {
      return const BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.empty,
        message: '暂无 @ 我的通知',
      );
    }

    return Scrollbar(
      controller: _atsScroll,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView.separated(
            controller: _atsScroll,
            padding: const EdgeInsets.all(20),
            itemCount: _ats.length + (_cursor == null ? 0 : 1),
            separatorBuilder: (_, _) => const Divider(height: 20),
            itemBuilder: (context, index) {
              if (index == _ats.length) return _loadEarlierButton();
              final item = _ats[index];
              final senderName = FormatUtils.safeText(item.senderName, '匿名用户');
              return InkWell(
                borderRadius: BorderRadius.circular(BiliTheme.rMd),
                onTap: () => _openNotificationTarget(item.target, item.title),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BiliAvatar(
                        url: item.senderAvatar,
                        radius: 20,
                        onTap: () => AppNavigator.openSpace(
                          context,
                          item.senderMid,
                          uname: item.senderName,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                BiliHoverLink(
                                  text: senderName,
                                  onTap: item.senderMid > 0
                                      ? () => AppNavigator.openSpace(
                                            context,
                                            item.senderMid,
                                            uname: item.senderName,
                                          )
                                      : null,
                                  style: BiliTheme.textStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                                Text(
                                  ' 在${item.business.isEmpty ? '评论' : item.business}中 @ 了我',
                                  style: BiliTheme.textStyle(
                                    fontSize: 14,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              item.sourceContent.isNotEmpty
                                  ? item.sourceContent
                                  : item.title,
                              style:
                                  const TextStyle(fontSize: 14, height: 1.45),
                            ),
                            const SizedBox(height: 6),
                            _notificationFooter(item.atTime, item.target, item.title),
                          ],
                        ),
                      ),
                      if (item.image.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        BiliImage(
                          url: item.image,
                          width: 84,
                          height: 52,
                          thumbType: BiliThumbType.micro,
                          borderRadius: BorderRadius.circular(BiliTheme.rSm),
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
    );
  }

  Widget _buildLikesPanel(ThemeData theme) {
    if (_loadingFeed) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: const BiliListSkeleton(
            itemCount: 6,
            padding: EdgeInsets.all(20),
            avatarSize: 40,
          ),
        ),
      );
    }
    if (_error != null) return _buildErrorView(_error!);
    if (_likes.isEmpty) {
      return const BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.empty,
        message: '暂无收到的赞',
      );
    }

    return Scrollbar(
      controller: _likesScroll,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView.separated(
            controller: _likesScroll,
            padding: const EdgeInsets.all(20),
            itemCount: _likes.length + (_cursor == null ? 0 : 1),
            separatorBuilder: (_, _) => const Divider(height: 20),
            itemBuilder: (context, index) {
              if (index == _likes.length) return _loadEarlierButton();
              final item = _likes[index];
              final first = item.users.isNotEmpty ? item.users.first : null;
              final firstSafeName =
                  first != null ? FormatUtils.safeText(first.name, '') : '';
              final validNames = item.users
                  .map((u) => FormatUtils.safeText(u.name, ''))
                  .where((n) => n.isNotEmpty)
                  .take(2)
                  .toList();
              final String suffixText;
              if (validNames.isEmpty) {
                suffixText = item.counts > 1
                    ? '有 ${item.counts} 人赞了我的内容'
                    : '有人赞了我的内容';
              } else if (validNames.length > 1) {
                final rest = '、${validNames.sublist(1).join('、')}';
                suffixText = item.counts > validNames.length
                    ? '$rest 等 ${item.counts} 人赞了我的内容'
                    : '$rest 赞了我的内容';
              } else {
                suffixText = item.counts > 1
                    ? ' 等 ${item.counts} 人赞了我的内容'
                    : ' 赞了我的内容';
              }

              return InkWell(
                borderRadius: BorderRadius.circular(BiliTheme.rMd),
                onTap: () => _openNotificationTarget(item.target, item.title),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BiliAvatar(
                        url: first?.avatar ?? '',
                        radius: 20,
                        onTap: first != null && first.mid > 0
                            ? () => AppNavigator.openSpace(
                                  context,
                                  first.mid,
                                  uname: first.name,
                                )
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (firstSafeName.isNotEmpty && first != null)
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  BiliHoverLink(
                                    text: firstSafeName,
                                    onTap: first.mid > 0
                                        ? () => AppNavigator.openSpace(
                                              context,
                                              first.mid,
                                              uname: first.name,
                                            )
                                        : null,
                                    style: BiliTheme.textStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                  Text(
                                    suffixText,
                                    style: BiliTheme.textStyle(
                                      fontSize: 14,
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            else
                              Text(
                                suffixText,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            if (item.title.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Text(
                                item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            const SizedBox(height: 5),
                            _notificationFooter(item.likeTime, item.target, item.title),
                          ],
                        ),
                      ),
                      if (item.image.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        BiliImage(
                          url: item.image,
                          width: 84,
                          height: 52,
                          thumbType: BiliThumbType.micro,
                          borderRadius: BorderRadius.circular(BiliTheme.rSm),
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
    );
  }
}
