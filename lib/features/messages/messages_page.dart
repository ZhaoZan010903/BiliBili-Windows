import 'package:material_ui/material_ui.dart';
import '../../core/api/message_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/message_models.dart';
import '../auth/qr_login_dialog.dart';

class MessagesPage extends StatefulWidget {
  final WhisperSession? initialDirectSession;

  const MessagesPage({super.key, this.initialDirectSession});

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  int _section = 0; // 0: 我的私信, 1: 回复我的, 2: @ 我的, 3: 收到的赞

  List<WhisperSession> _sessions = [];
  WhisperSession? _activeSession;
  List<WhisperMessage> _chatMessages = [];
  bool _loadingSessions = false;
  bool _loadingChat = false;
  bool _sending = false;
  final TextEditingController _msgInput = TextEditingController();
  final ScrollController _chatScroll = ScrollController();

  List<ReplyMessageItem> _replies = [];
  List<AtMessageItem> _ats = [];
  List<LikeMessageItem> _likes = [];
  bool _loadingFeed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_onAuthChanged);
    if (AppState.instance.isLoggedIn) {
      _loadSection(0);
    }
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_onAuthChanged);
    _msgInput.dispose();
    _chatScroll.dispose();
    super.dispose();
  }

  void _onAuthChanged() {
    if (AppState.instance.isLoggedIn && _sessions.isEmpty && !_loadingSessions) {
      _loadSection(_section);
    }
  }

  Future<void> _loadSection(int index) async {
    setState(() {
      _section = index;
      _error = null;
    });
    if (!AppState.instance.isLoggedIn) return;

    try {
      if (index == 0) {
        setState(() => _loadingSessions = true);
        final list = await MessageApi.fetchWhisperSessions();
        if (!mounted) return;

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
            : (_activeSession ?? (merged.isNotEmpty ? merged.first : null));
        if (toSelect != null) {
          _selectSession(toSelect);
        }
      } else if (index == 1) {
        setState(() => _loadingFeed = true);
        final res = await MessageApi.fetchReplyMessages();
        if (mounted) {
          setState(() {
            _replies = res;
            _loadingFeed = false;
          });
        }
      } else if (index == 2) {
        setState(() => _loadingFeed = true);
        final res = await MessageApi.fetchAtMessages();
        if (mounted) {
          setState(() {
            _ats = res;
            _loadingFeed = false;
          });
        }
      } else if (index == 3) {
        setState(() => _loadingFeed = true);
        final res = await MessageApi.fetchLikeMessages();
        if (mounted) {
          setState(() {
            _likes = res;
            _loadingFeed = false;
          });
        }
      }
      AppState.instance.refreshUnread();
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingSessions = false;
          _loadingFeed = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _selectSession(WhisperSession session) async {
    setState(() {
      _activeSession = session;
      _loadingChat = true;
    });
    try {
      final msgs = await MessageApi.fetchSessionMessages(
        talkerId: session.talkerId,
      );
      if (!mounted) return;
      setState(() {
        _chatMessages = msgs;
        _loadingChat = false;
        final idx = _sessions.indexWhere((s) => s.talkerId == session.talkerId);
        if (idx >= 0) {
          _sessions[idx] = _sessions[idx].copyWith(unreadCount: 0);
        }
      });
      if (msgs.isNotEmpty) {
        await MessageApi.markSessionRead(
          talkerId: session.talkerId,
          ackSeqno: msgs.last.msgSeqno,
        );
        AppState.instance.refreshUnread();
      }
      _scrollChatToBottom();
    } catch (e) {
      if (mounted) {
        setState(() => _loadingChat = false);
      }
    }
  }

  void _scrollChatToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScroll.hasClients) {
        _chatScroll.jumpTo(_chatScroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _msgInput.text.trim();
    final session = _activeSession;
    final me = AppState.instance.currentUser;
    if (text.isEmpty || session == null || me == null || _sending) return;

    setState(() => _sending = true);
    try {
      await MessageApi.sendWhisperMessage(
        senderUid: me.mid,
        receiverUid: session.talkerId,
        content: text,
      );
      _msgInput.clear();
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (!mounted) return;
      setState(() {
        _chatMessages = [
          ..._chatMessages,
          WhisperMessage(
            msgKey: nowSec,
            msgSeqno: (_chatMessages.isNotEmpty ? _chatMessages.last.msgSeqno : 0) + 1,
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
      _scrollChatToBottom();
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('私信发送失败：$e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isStandalone = widget.initialDirectSession != null;

    final body = ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        if (!AppState.instance.isLoggedIn) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 52,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 12),
                const Text(
                  '登录后即可使用 B 站私信聊天、@我的与回复通知',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => QrLoginDialog.show(context),
                  icon: const Icon(Icons.qr_code_scanner, size: 18),
                  label: const Text('扫码登录'),
                ),
              ],
            ),
          );
        }

        final unread = AppState.instance.unread;
        return Row(
          children: [
            // Left Message Center Navigation
            Container(
              width: 170,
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
                        Icon(
                          Icons.mail_outline_rounded,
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
                  _navItem(0, Icons.chat_outlined, '我的私信', unread.whisper, theme),
                  _navItem(1, Icons.reply_rounded, '回复我的', unread.reply, theme),
                  _navItem(2, Icons.alternate_email_rounded, '@ 我的', unread.at, theme),
                  _navItem(3, Icons.thumb_up_outlined, '收到的赞', unread.like, theme),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: OutlinedButton.icon(
                      onPressed: () => _loadSection(_section),
                      icon: const Icon(Icons.refresh, size: 16),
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
        appBar: AppBar(title: const Text('消息与私信')),
        body: body,
      );
    }
    return body;
  }

  Widget _navItem(
    int idx,
    IconData icon,
    String title,
    int unreadCount,
    ThemeData theme,
  ) {
    final active = _section == idx;
    final primary = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: BiliPressScale(
        onTap: () => _loadSection(idx),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: active ? primary.withValues(alpha: 0.1) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: active ? primary : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? primary : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (unreadCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: BiliTheme.biliPink,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    unreadCount > 99 ? '99+' : '$unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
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
              ? const Center(child: CircularProgressIndicator())
              : _sessions.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          '暂无私信会话\n可前往任意 UP 主空间点击「发私信」',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _sessions.length,
                      itemBuilder: (context, index) {
                        final s = _sessions[index];
                        final selected = _activeSession?.talkerId == s.talkerId;
                        return InkWell(
                          onTap: () => _selectSession(s),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            color: selected
                                ? theme.colorScheme.primary.withValues(alpha: 0.1)
                                : Colors.transparent,
                            child: Row(
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    BiliAvatar(url: s.talkerAvatar, radius: 20),
                                    if (s.unreadCount > 0)
                                      Positioned(
                                        right: -2,
                                        top: -2,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: BiliTheme.biliPink,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            s.unreadCount > 99
                                                ? '99+'
                                                : '${s.unreadCount}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              s.talkerName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          if (s.lastTimestamp > 0)
                                            Text(
                                              FormatUtils.formatTimestamp(
                                                s.lastTimestamp,
                                              ),
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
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
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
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
        // Active Chat Thread
        Expanded(
          child: _activeSession == null
              ? const Center(child: Text('选择一个会话查看私信'))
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
                          GestureDetector(
                            onTap: () => AppNavigator.openSpace(
                              context,
                              _activeSession!.talkerId,
                              uname: _activeSession!.talkerName,
                            ),
                            child: Text(
                              _activeSession!.talkerName,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const Spacer(),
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
                          ? const Center(child: CircularProgressIndicator())
                          : ListView.builder(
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
                                    crossAxisAlignment: CrossAxisAlignment.start,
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
                                              constraints: const BoxConstraints(
                                                maxWidth: 460,
                                              ),
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 13,
                                                vertical: 9,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isMe
                                                    ? BiliTheme.biliBlue
                                                    : (isDark
                                                        ? BiliTheme.darkCard
                                                        : BiliTheme.lightFill),
                                                borderRadius: BorderRadius.only(
                                                  topLeft:
                                                      const Radius.circular(12),
                                                  topRight:
                                                      const Radius.circular(12),
                                                  bottomLeft: Radius.circular(
                                                    isMe ? 12 : 3,
                                                  ),
                                                  bottomRight: Radius.circular(
                                                    isMe ? 3 : 12,
                                                  ),
                                                ),
                                              ),
                                              child: m.imageUrl.isNotEmpty
                                                  ? BiliImage(
                                                      url: m.imageUrl,
                                                      width: 220,
                                                      borderRadius:
                                                          BorderRadius.circular(8),
                                                    )
                                                  : m.shareBvid.isNotEmpty
                                                      ? InkWell(
                                                          onTap: () =>
                                                              AppNavigator.openVideo(
                                                            context,
                                                            bvid: m.shareBvid,
                                                            title: m.shareTitle,
                                                          ),
                                                          child: Text(
                                                            m.displayText,
                                                            style: TextStyle(
                                                              fontSize: 13.5,
                                                              decoration:
                                                                  TextDecoration
                                                                      .underline,
                                                              color: isMe
                                                                  ? Colors.white
                                                                  : BiliTheme
                                                                      .biliBlue,
                                                            ),
                                                          ),
                                                        )
                                                      : SelectableText(
                                                          m.displayText,
                                                          style: TextStyle(
                                                            fontSize: 13.5,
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
                                                fontSize: 10.5,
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
                                          url: AppState.instance.currentUser?.face ??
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
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _msgInput,
                              minLines: 1,
                              maxLines: 3,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _sendMessage(),
                              decoration: const InputDecoration(
                                hintText: '发一条私信... (Enter 发送)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          BiliPressScale(
                            onTap: _sending ? null : _sendMessage,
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
    if (_loadingFeed) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text('加载失败：$_error'));
    if (_replies.isEmpty) return const Center(child: Text('暂无回复通知'));

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: _replies.length,
      separatorBuilder: (_, _) => const Divider(height: 20),
      itemBuilder: (context, index) {
        final item = _replies[index];
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            if (item.bvid.isNotEmpty) {
              AppNavigator.openVideo(context, bvid: item.bvid, title: item.title);
            } else if (item.subjectId > 0) {
              AppNavigator.openVideo(
                context,
                bvid: '',
                aid: item.subjectId,
                title: item.title,
              );
            }
          },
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
                      RichText(
                        text: TextSpan(
                          style: TextStyle(
                            fontSize: 13.5,
                            color: theme.colorScheme.onSurface,
                          ),
                          children: [
                            TextSpan(
                              text: item.senderName,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            TextSpan(
                              text: ' 回复了我的${item.business.isEmpty ? '评论' : item.business}',
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.sourceContent,
                        style: const TextStyle(fontSize: 14, height: 1.45),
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
                      Text(
                        FormatUtils.formatFullDateTime(item.replyTime),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.image.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  BiliImage(
                    url: item.image,
                    width: 84,
                    height: 52,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAtPanel(ThemeData theme) {
    if (_loadingFeed) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text('加载失败：$_error'));
    if (_ats.isEmpty) return const Center(child: Text('暂无 @ 我的通知'));

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: _ats.length,
      separatorBuilder: (_, _) => const Divider(height: 20),
      itemBuilder: (context, index) {
        final item = _ats[index];
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            if (item.bvid.isNotEmpty) {
              AppNavigator.openVideo(context, bvid: item.bvid, title: item.title);
            } else if (item.subjectId > 0) {
              AppNavigator.openVideo(
                context,
                bvid: '',
                aid: item.subjectId,
                title: item.title,
              );
            }
          },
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
                      RichText(
                        text: TextSpan(
                          style: TextStyle(
                            fontSize: 13.5,
                            color: theme.colorScheme.onSurface,
                          ),
                          children: [
                            TextSpan(
                              text: item.senderName,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            TextSpan(
                              text: ' 在${item.business.isEmpty ? '评论' : item.business}中 @ 了我',
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.sourceContent.isNotEmpty
                            ? item.sourceContent
                            : item.title,
                        style: const TextStyle(fontSize: 14, height: 1.45),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        FormatUtils.formatFullDateTime(item.atTime),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.image.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  BiliImage(
                    url: item.image,
                    width: 84,
                    height: 52,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildLikesPanel(ThemeData theme) {
    if (_loadingFeed) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text('加载失败：$_error'));
    if (_likes.isEmpty) return const Center(child: Text('暂无收到的赞'));

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: _likes.length,
      separatorBuilder: (_, _) => const Divider(height: 20),
      itemBuilder: (context, index) {
        final item = _likes[index];
        final first = item.users.isNotEmpty ? item.users.first : null;
        final names = item.users.take(2).map((u) => u.name).join('、');
        final suffix = item.counts > 2 ? ' 等 ${item.counts} 人赞了我的内容' : ' 赞了我的内容';
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            if (item.bvid.isNotEmpty) {
              AppNavigator.openVideo(context, bvid: item.bvid, title: item.title);
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BiliAvatar(url: first?.avatar ?? '', radius: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$names$suffix',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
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
                      Text(
                        FormatUtils.formatFullDateTime(item.likeTime),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.image.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  BiliImage(
                    url: item.image,
                    width: 84,
                    height: 52,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
