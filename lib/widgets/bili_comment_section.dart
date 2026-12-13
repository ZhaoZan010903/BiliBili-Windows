import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api/search_api.dart';
import '../core/api/user_api.dart';
import '../core/api/video_api.dart';
import '../core/state/app_state.dart';
import '../core/theme/bili_motion.dart';
import '../core/theme/bili_scroll.dart';
import '../core/theme/bili_theme.dart';
import '../core/utils/app_navigator.dart';
import '../core/utils/bili_image.dart';
import '../core/utils/format_utils.dart';
import '../features/auth/qr_login_dialog.dart';
import '../models/user_models.dart';
import '../models/video_models.dart';
import 'bili_badges.dart';
import 'bili_icons.dart';
import 'bili_skeleton.dart';

/// Official Bilibili comment emoji quick-picker tokens.
const List<({String token, String label})> _kQuickEmotes = [
  (token: '[doge]', label: 'doge'),
  (token: '[妙啊]', label: '妙啊'),
  (token: '[笑哭]', label: '笑哭'),
  (token: '[支持]', label: '支持'),
  (token: '[打call]', label: '打call'),
  (token: '[吃瓜]', label: '吃瓜'),
  (token: '[热词系列_三连]', label: '一键三连'),
  (token: '[思考]', label: '思考'),
  (token: '[tv_点赞]', label: 'tv点赞'),
  (token: '[tv_流泪]', label: 'tv流泪'),
];

/// Built-in Bilibili classic kaomoji (`颜文字`) tab — always available online & offline.
const List<BiliEmoteItem> _kKaomojiEmotes = [
  BiliEmoteItem(text: '(⌒▽⌒)'),
  BiliEmoteItem(text: '(￣▽￣)'),
  BiliEmoteItem(text: '(=・ω・=)'),
  BiliEmoteItem(text: '(｀・ω・´)'),
  BiliEmoteItem(text: '(〜￣△￣)〜'),
  BiliEmoteItem(text: '(╯°□°）╯︵ ┻━┻'),
  BiliEmoteItem(text: '(｡･ω･｡)'),
  BiliEmoteItem(text: 'o(*￣︶￣*)o'),
  BiliEmoteItem(text: '(つд⊂)'),
  BiliEmoteItem(text: '(゜-゜)つロ'),
  BiliEmoteItem(text: '(￣ε(#￣)☆╰╮o(￣▽￣///)'),
  BiliEmoteItem(text: '(ಥ_ಥ)'),
];

const Color _kVipPink = Color(0xFFFB7299);
const Color _kPublishDisabledBlue = Color(0xFF7FD6F5);

/// Sample the player only on click. No playback tick should rebuild the editor.
class CommentTimeButton extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focus;
  final Duration Function() currentPosition;
  final VoidCallback? onInsert;

  const CommentTimeButton({
    super.key,
    required this.controller,
    required this.focus,
    required this.currentPosition,
    this.onInsert,
  });

  void _insert() {
    final value = controller.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final prefix = value.text.substring(0, start);
    final suffix = value.text.substring(end);
    final before = prefix.isEmpty || prefix.trimRight() != prefix ? '' : ' ';
    final after = suffix.trimLeft() != suffix ? '' : ' ';
    final time = FormatUtils.formatDurationObj(currentPosition());
    final insertion = '$before$time$after';
    controller.value = TextEditingValue(
      text: '$prefix$insertion$suffix',
      selection: TextSelection.collapsed(offset: start + insertion.length),
    );
    onInsert?.call();
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: '插入当前播放时间',
    icon: const Icon(Icons.schedule_rounded, size: 18),
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
    onPressed: _insert,
  );
}

/// Reusable 1:1 Bilibili Desktop Comment System supporting both full desktop
/// sidebars ([VideoDetailPage]) and compact slide-out drawers ([ShortVideoPage]).
class BiliCommentSection extends StatefulWidget {
  final int oid;
  final int type;
  final int? targetRpid;
  final int? targetRootRpid;
  final VoidCallback? onTargetDismissed;
  final int ownerMid;
  final String ownerName;
  final String ownerFace;
  final int totalHint;
  final bool compact;
  final Duration Function()? currentPosition;
  final ValueChanged<Duration>? onSeekTimestamp;
  final Future<bool> Function()? onRequireLogin;
  final ValueChanged<int>? onTotalChanged;
  final VoidCallback? onCommentPosted;
  final VoidCallback? onClose;
  final String? headerTitle;

  const BiliCommentSection({
    super.key,
    required this.oid,
    this.type = 1,
    this.targetRpid,
    this.targetRootRpid,
    this.onTargetDismissed,
    this.ownerMid = 0,
    this.ownerName = '',
    this.ownerFace = '',
    this.totalHint = 0,
    this.compact = false,
    this.currentPosition,
    this.onSeekTimestamp,
    this.onRequireLogin,
    this.onTotalChanged,
    this.onCommentPosted,
    this.onClose,
    this.headerTitle,
  });

  @override
  State<BiliCommentSection> createState() => _BiliCommentSectionState();
}

class _BiliCommentSectionState extends State<BiliCommentSection>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  static final Map<int, List<BiliRelationUser>> _followingsCache = {};
  static List<BiliEmotePackage>? _emotePackagesCache;
  static final RegExp _atTriggerRegex = RegExp(r'(^|\s)@([^\s@]{0,20})$');

  final ScrollController _listScrollCtrl = BiliScrollController();
  final ScrollController _atListScrollCtrl = BiliScrollController();
  final ScrollController _emojiGridScrollCtrl = BiliScrollController();
  final ScrollController _emojiTabScrollCtrl = BiliScrollController();
  final TextEditingController _inputCtrl = TextEditingController();
  final FocusNode _inputFocus = FocusNode();

  final List<CommentItem> _comments = [];
  final Set<int> _votingRpids = {};
  int _mode = 3; // 3 = hot, 2 = latest
  int _total = 0;
  int _nextPage = 0;
  String _nextOffset = '';
  bool _isEnd = false;
  bool _loading = false;
  bool _posting = false;
  String? _error;
  int _loadSeq = 0;
  int _postSeq = 0;
  int _lastMid = 0;

  final _highlightKey = GlobalKey();
  int _focusSeq = 0;
  int? _focusRpid;
  int? _focusRoot;
  bool _locating = false;
  bool _justPosted = false;
  String? _focusError;

  // Reply target: if replying to a top-level comment, root == parent == target.rpid.
  // If replying to a sub-reply, root == rootComment.rpid, parent == sub.rpid.
  CommentItem? _replyTarget;
  int? _replyRootRpid;

  // Smart @ mention & real image-backed Bilibili emoji popovers
  bool _showAtPicker = false;
  bool _showEmojiPicker = false;
  String _atQuery = '';
  List<BiliRelationUser> _atCandidates = [];
  Timer? _atDebounce;
  bool _composerFocused = false;
  bool _loadingEmotes = false;
  bool _emoteFetchAttempted = false;
  int _selectedEmotePkgIdx = 0;
  List<BiliEmotePackage> _fallbackEmotes = const [];

  @override
  void initState() {
    super.initState();
    _total = widget.totalHint;
    _lastMid = AppState.instance.currentMid;
    AppState.instance.authNotifier.addListener(_onAuthChanged);
    _inputCtrl.addListener(_onInputChanged);
    _inputFocus.addListener(_onFocusChanged);
    _listScrollCtrl.addListener(_onListScroll);
    _setFocusTarget(widget.targetRpid, widget.targetRootRpid);
    if (widget.oid > 0) {
      _loadComments(reset: true);
    }
    _ensureFollowingsCached();
  }

  @override
  void didUpdateWidget(covariant BiliCommentSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changedSource =
        oldWidget.oid != widget.oid || oldWidget.type != widget.type;
    final changedTarget =
        oldWidget.targetRpid != widget.targetRpid ||
        oldWidget.targetRootRpid != widget.targetRootRpid;
    if (changedSource ||
        (changedTarget && (widget.targetRpid != null || _focusRpid != null))) {
      _loadSeq++;
      _setFocusTarget(widget.targetRpid, widget.targetRootRpid);
      _atDebounce?.cancel();
      if (changedSource) {
        _postSeq++;
        _posting = false;
        _inputCtrl.clear();
      }
      _loading = false;
      _votingRpids.clear();
      _replyTarget = null;
      _replyRootRpid = null;
      _showAtPicker = false;
      _showEmojiPicker = false;
      _total = widget.totalHint;
      _nextPage = 0;
      _nextOffset = '';
      _isEnd = false;
      _comments.clear();
      _error = null;
      if (widget.oid > 0) {
        _loadComments(reset: true);
      }
    } else if (_total == 0 && widget.totalHint > 0) {
      _total = widget.totalHint;
    }
  }

  @override
  void dispose() {
    _atDebounce?.cancel();
    AppState.instance.authNotifier.removeListener(_onAuthChanged);
    _inputCtrl.removeListener(_onInputChanged);
    _inputFocus.removeListener(_onFocusChanged);
    _listScrollCtrl.removeListener(_onListScroll);
    _listScrollCtrl.dispose();
    _atListScrollCtrl.dispose();
    _emojiGridScrollCtrl.dispose();
    _emojiTabScrollCtrl.dispose();
    _inputCtrl.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _onAuthChanged() {
    final nextMid = AppState.instance.currentMid;
    if (nextMid == _lastMid) return;
    _lastMid = nextMid;
    _postSeq++;
    _posting = false;
    _emotePackagesCache = null;
    VideoApi.clearEmoteCache();
    _emoteFetchAttempted = false;
    _loadingEmotes = false;
    _fallbackEmotes = const [];
    _selectedEmotePkgIdx = 0;
    _votingRpids.clear();
    _ensureFollowingsCached();
    if (!mounted) return;
    setState(() {});
    if (widget.oid > 0) {
      _loadComments(reset: true);
    }
  }

  List<BiliEmotePackage> _buildOfflineEmotePackages() {
    final yellowFace = _kQuickEmotes
        .where((e) => !e.token.startsWith('[tv_') && !e.token.startsWith('[热词'))
        .map((e) => BiliEmoteItem(text: e.token, alias: e.label))
        .toList();
    final tvEmotes = [
      ..._kQuickEmotes
          .where((e) => e.token.startsWith('[tv_'))
          .map((e) => BiliEmoteItem(text: e.token, alias: e.label)),
      const BiliEmoteItem(text: '[tv_发怒]', alias: 'tv发怒'),
      const BiliEmoteItem(text: '[tv_笑哭]', alias: 'tv笑哭'),
      const BiliEmoteItem(text: '[tv_白眼]', alias: 'tv白眼'),
      const BiliEmoteItem(text: '[tv_斜眼笑]', alias: 'tv斜眼笑'),
    ];
    final hotWords = [
      ..._kQuickEmotes
          .where((e) => e.token.startsWith('[热词'))
          .map((e) => BiliEmoteItem(text: e.token, alias: e.label)),
      const BiliEmoteItem(text: '[热词系列_好家伙]', alias: '好家伙'),
      const BiliEmoteItem(text: '[热词系列_知识增加]', alias: '知识增加'),
      const BiliEmoteItem(text: '[热词系列_下次一定]', alias: '下次一定'),
    ];
    return [
      BiliEmotePackage(id: -10, name: '小黄脸', emotes: yellowFace),
      BiliEmotePackage(id: -11, name: 'tv_小电视', emotes: tvEmotes),
      BiliEmotePackage(id: -12, name: '热词系列', emotes: hotWords),
      const BiliEmotePackage(id: -13, name: '颜文字', emotes: _kKaomojiEmotes),
    ];
  }

  List<BiliEmotePackage> get _activeEmotePackages {
    if (_emotePackagesCache != null && _emotePackagesCache!.isNotEmpty) {
      return _emotePackagesCache!;
    }
    if (_fallbackEmotes.isNotEmpty) return _fallbackEmotes;
    return const [];
  }

  Future<void> _ensureEmotesLoaded() async {
    if (_emotePackagesCache != null && _emotePackagesCache!.isNotEmpty) return;
    if (_loadingEmotes || _emoteFetchAttempted) return;
    setState(() {
      _loadingEmotes = true;
      _emoteFetchAttempted = true;
    });
    try {
      final fetched = await VideoApi.fetchCommentEmotes();
      if (!mounted) return;
      if (fetched.isNotEmpty) {
        final pkgs = List<BiliEmotePackage>.from(fetched);
        final hasKaomoji = pkgs.any((p) => p.name.contains('颜文字'));
        if (!hasKaomoji) {
          pkgs.add(
            const BiliEmotePackage(
              id: -1,
              name: '颜文字',
              emotes: _kKaomojiEmotes,
            ),
          );
        }
        _emotePackagesCache = pkgs;
        setState(() {
          _loadingEmotes = false;
          _selectedEmotePkgIdx =
              _selectedEmotePkgIdx.clamp(0, pkgs.length - 1);
        });
      } else {
        final fallback = _buildOfflineEmotePackages();
        setState(() {
          _fallbackEmotes = fallback;
          _loadingEmotes = false;
          _selectedEmotePkgIdx = 0;
        });
      }
    } catch (_) {
      if (!mounted) return;
      final fallback = _buildOfflineEmotePackages();
      setState(() {
        _fallbackEmotes = fallback;
        _loadingEmotes = false;
        _selectedEmotePkgIdx = 0;
      });
    }
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (_composerFocused != _inputFocus.hasFocus) {
      setState(() => _composerFocused = _inputFocus.hasFocus);
    }
  }

  void _onListScroll() {
    if (_loading || _isEnd || _error != null || !_listScrollCtrl.hasClients) {
      return;
    }
    final pos = _listScrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 180) {
      _loadComments();
    }
  }

  Future<bool> _ensureLogin() async {
    if (AppState.instance.isLoggedIn) return true;
    if (widget.onRequireLogin != null) {
      final ok = await widget.onRequireLogin!.call();
      if (!mounted) return false;
      if (ok) _ensureFollowingsCached();
      return ok;
    }
    final ok = await QrLoginDialog.show(context);
    if (!mounted) return false;
    if (ok == true) _ensureFollowingsCached();
    return ok == true;
  }

  Future<void> _ensureFollowingsCached() async {
    final me = AppState.instance.currentUser;
    if (me == null || me.mid <= 0) return;
    if (_followingsCache.containsKey(me.mid)) return;
    try {
      final list = await UserApi.fetchFollowings(mid: me.mid, pageSize: 50);
      _followingsCache[me.mid] = list;
    } catch (_) {}
  }

  List<BiliRelationUser> get _cachedFollowings {
    final mid = AppState.instance.currentMid;
    if (mid <= 0) return const [];
    return _followingsCache[mid] ?? const [];
  }

  void _setFocusTarget(int? rpid, int? root, {bool posted = false}) {
    _focusSeq++;
    _focusRpid = rpid != null && rpid > 0 ? rpid : null;
    _focusRoot = root;
    _focusError = null;
    _locating = false;
    _justPosted = posted;
  }

  void _dismissTarget() {
    if (_focusRpid == null) return;
    _setFocusTarget(null, null);
    widget.onTargetDismissed?.call();
  }

  void _revealTarget() {
    final seq = _focusSeq;
    if (_listScrollCtrl.hasClients && _listScrollCtrl.offset != 0) {
      _listScrollCtrl.jumpTo(0);
    }
    if (_focusRpid == _focusRoot) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || seq != _focusSeq || !_listScrollCtrl.hasClients) return;
      final box = _highlightKey.currentContext?.findRenderObject();
      if (box == null || !box.attached) return;
      // Only scroll the comment list. Do not move an outer TabBarView or
      // the video itself when the root has a long caption or pictures.
      final position = _listScrollCtrl.position;
      final tall =
          box is RenderBox && box.size.height > position.viewportDimension;
      position.ensureVisible(
        box,
        alignmentPolicy: tall
            ? ScrollPositionAlignmentPolicy.explicit
            : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: BiliMotion.resolveDuration(context, BiliMotion.panel),
        curve: BiliMotion.easeOutExpo,
      );
    });
  }

  void _showThread(CommentItem thread) {
    _comments.removeWhere((c) => c.rpid == thread.rpid);
    _comments.insert(0, thread);
    _focusRoot = thread.rpid;
    _focusError = null;
    _locating = false;
  }

  Future<void> _locateComment() async {
    final rpid = _focusRpid;
    if (rpid == null || widget.oid <= 0) return;
    final seq = ++_focusSeq;
    setState(() {
      _locating = true;
      _focusError = null;
    });
    try {
      final thread = await VideoApi.fetchCommentThread(
        type: widget.type,
        oid: widget.oid,
        targetRpid: rpid,
        rootRpid: _focusRoot,
      );
      if (!mounted || seq != _focusSeq) return;
      setState(() => _showThread(thread));
      _revealTarget();
    } catch (error) {
      if (!mounted || seq != _focusSeq) return;
      setState(() {
        _locating = false;
        _focusError = FormatUtils.friendlyError(error, '暂时无法定位评论');
      });
      _tryLocalTarget();
    }
  }

  void _tryLocalTarget() {
    final id = _focusRpid;
    if (id == null || _focusError == null) return;
    for (final root in _comments) {
      final sub = root.previewReplies.where((s) => s.rpid == id).firstOrNull;
      if (root.rpid != id && sub == null) continue;
      setState(
        () => _showThread(sub == null ? root : root.withVisibleReply(sub)),
      );
      _revealTarget();
      return;
    }
  }

  Future<void> _loadComments({bool reset = false}) async {
    if (widget.oid <= 0) return;
    if (!reset && (_loading || _isEnd)) return;

    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _comments.clear();
        _nextPage = 0;
        _nextOffset = '';
        _isEnd = false;
      }
    });

    if (reset) {
      _locateComment();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || seq != _loadSeq || !_listScrollCtrl.hasClients) return;
        if (_listScrollCtrl.offset != 0 && _focusRpid == null) {
          _listScrollCtrl.jumpTo(0);
        }
      });
    }
    try {
      final res = await VideoApi.fetchComments(
        type: widget.type,
        oid: widget.oid,
        mode: _mode,
        next: reset ? 0 : _nextPage,
        offset: reset ? '' : _nextOffset,
      );
      if (!mounted || seq != _loadSeq) return;
      final existing = _comments.map((e) => e.rpid).toSet();
      final fresh = res.replies.where((e) => existing.add(e.rpid)).toList();
      setState(() {
        _comments.addAll(fresh);
        _total = res.total;
        _nextPage = res.nextPage;
        _nextOffset = res.nextOffset;
        _isEnd =
            res.isEnd || (!reset && fresh.isEmpty && res.nextOffset.isEmpty);
        _loading = false;
      });
      _tryLocalTarget();
      widget.onTotalChanged?.call(res.total);
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e, '评论加载失败，请稍后重试');
      });
    }
  }

  void _onInputChanged() {
    final text = _inputCtrl.text;
    final sel = _inputCtrl.selection.baseOffset;
    if (sel < 0 || sel > text.length) {
      if (_showAtPicker) setState(() => _showAtPicker = false);
      return;
    }
    final beforeCursor = text.substring(0, sel);
    final match = _atTriggerRegex.firstMatch(beforeCursor);
    if (match == null) {
      if (_showAtPicker) setState(() => _showAtPicker = false);
      return;
    }
    final query = match.group(2) ?? '';
    _updateAtCandidates(query);
  }

  void _updateAtCandidates(String query) {
    final pool = <int, BiliRelationUser>{};
    if (widget.ownerMid > 0 && widget.ownerName.isNotEmpty) {
      pool[widget.ownerMid] = BiliRelationUser(
        mid: widget.ownerMid,
        uname: widget.ownerName,
        face: widget.ownerFace,
        sign: '本视频 UP 主',
      );
    }
    for (final c in _comments) {
      if (c.mid > 0) {
        pool.putIfAbsent(
          c.mid,
          () => BiliRelationUser(
            mid: c.mid,
            uname: c.uname,
            face: c.avatar,
            sign: '评论区用户',
          ),
        );
      }
      for (final sub in c.previewReplies) {
        if (sub.mid > 0) {
          pool.putIfAbsent(
            sub.mid,
            () => BiliRelationUser(
              mid: sub.mid,
              uname: sub.uname,
              face: sub.avatar,
              sign: '评论区用户',
            ),
          );
        }
      }
    }
    for (final u in _cachedFollowings) {
      if (u.mid > 0) pool.putIfAbsent(u.mid, () => u);
    }

    final lower = query.toLowerCase();
    final local = pool.values
        .where((u) => lower.isEmpty || u.uname.toLowerCase().contains(lower))
        .take(12)
        .toList();

    setState(() {
      _atQuery = query;
      _showAtPicker = true;
      _showEmojiPicker = false;
      _atCandidates = local;
    });

    _atDebounce?.cancel();
    if (query.isNotEmpty) {
      _atDebounce = Timer(const Duration(milliseconds: 280), () async {
        try {
          final remote = await SearchApi.searchUsers(keyword: query);
          if (!mounted || !_showAtPicker || _atQuery != query) return;
          final merged = <int, BiliRelationUser>{
            for (final u in local) u.mid: u,
            for (final u in remote.take(8)) u.mid: u,
          };
          setState(() => _atCandidates = merged.values.take(12).toList());
        } catch (_) {}
      });
    }
  }

  void _insertMention(BiliRelationUser user) {
    final text = _inputCtrl.text;
    final sel = _inputCtrl.selection.baseOffset.clamp(0, text.length);
    final before = text.substring(0, sel);
    final after = text.substring(sel);
    final match = _atTriggerRegex.firstMatch(before);
    late final String replacedBefore;
    if (match != null) {
      final lead = match.group(1) ?? '';
      final tokenStart = match.start + lead.length;
      replacedBefore = '${before.substring(0, tokenStart)}@${user.uname} ';
    } else {
      final needsSpace =
          before.isNotEmpty && !RegExp(r'\s$').hasMatch(before);
      replacedBefore = '$before${needsSpace ? ' ' : ''}@${user.uname} ';
    }
    final nextText = '$replacedBefore$after';
    _inputCtrl.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: replacedBefore.length),
    );
    setState(() => _showAtPicker = false);
    _inputFocus.requestFocus();
  }

  void _triggerToolbarAt() {
    if (_showAtPicker) {
      setState(() => _showAtPicker = false);
      return;
    }
    final text = _inputCtrl.text;
    final rawSel = _inputCtrl.selection.baseOffset;
    final insertAt = (rawSel >= 0 && rawSel <= text.length)
        ? rawSel
        : text.length;
    final before = text.substring(0, insertAt);
    final after = text.substring(insertAt);
    final needsSpace =
        before.isNotEmpty && !RegExp(r'\s$').hasMatch(before);
    final insertToken = needsSpace ? ' @' : '@';
    final nextText = '$before$insertToken$after';
    _inputCtrl.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(
        offset: insertAt + insertToken.length,
      ),
    );
    _inputFocus.requestFocus();
    _updateAtCandidates('');
  }

  void _insertEmoteToken(String token) {
    final text = _inputCtrl.text;
    final rawSel = _inputCtrl.selection.baseOffset;
    final insertAt = (rawSel >= 0 && rawSel <= text.length)
        ? rawSel
        : text.length;
    final nextText =
        '${text.substring(0, insertAt)}$token${text.substring(insertAt)}';
    _inputCtrl.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: insertAt + token.length),
    );
    setState(() => _showEmojiPicker = false);
    _inputFocus.requestFocus();
  }

  void _startReply(CommentItem target, {int? rootRpid}) {
    setState(() {
      _replyTarget = target;
      _replyRootRpid = rootRpid ?? target.rpid;
      _showAtPicker = false;
      _showEmojiPicker = false;
    });
    _inputFocus.requestFocus();
  }

  void _clearReplyTarget() {
    setState(() {
      _replyTarget = null;
      _replyRootRpid = null;
    });
  }

  void _dismissPopovers() {
    if (_showAtPicker || _showEmojiPicker) {
      setState(() {
        _showAtPicker = false;
        _showEmojiPicker = false;
      });
    }
  }

  Future<void> _submitComment() async {
    final raw = _inputCtrl.text.trim();
    final oidAtCall = widget.oid;
    final target = _replyTarget;
    final rootId = _replyRootRpid;
    if (raw.isEmpty || _posting || oidAtCall <= 0) return;
    if (!await _ensureLogin()) return;
    if (!mounted ||
        widget.oid != oidAtCall ||
        _posting ||
        _replyTarget != target ||
        _inputCtrl.text.trim() != raw) {
      return;
    }

    final seq = ++_postSeq;
    // Bilibili expects "回复 @用户名 :正文" when replying to a sub-reply
    final isReplyingSub =
        target != null && rootId != null && target.rpid != rootId;
    final message = isReplyingSub ? '回复 @${target.uname} :$raw' : raw;

    setState(() => _posting = true);
    try {
      final posted = await VideoApi.postComment(
        type: widget.type,
        oid: oidAtCall,
        message: message,
        rootRpid: rootId,
        parentRpid: target?.rpid,
      );
      if (!mounted || seq != _postSeq) return;
      final sameDraft = _replyTarget == target && _inputCtrl.text.trim() == raw;
      if (sameDraft) _inputCtrl.clear();
      final root = rootId == null ? null : _findByRpid(rootId);
      final alreadyVisible = posted != null && _findByRpid(posted.rpid) != null;
      setState(() {
        _posting = false;
        if (sameDraft) {
          _replyTarget = null;
          _replyRootRpid = null;
          _showAtPicker = false;
          _showEmojiPicker = false;
        }
        if (posted != null) {
          _setFocusTarget(posted.rpid, rootId, posted: true);
          if (!alreadyVisible) _total++;
          if (rootId == null) {
            _showThread(posted);
          } else if (root != null) {
            _showThread(
              root.withVisibleReply(posted, directParent: target, posted: true),
            );
          }
        }
      });
      _toast(posted == null ? '评论已提交，稍后可刷新查看' : '发布成功');
      widget.onCommentPosted?.call();
      if (posted == null) {
        await _loadComments(reset: true);
      } else {
        widget.onTotalChanged?.call(_total);
        if (rootId != null && root == null) {
          await _locateComment();
        } else {
          _revealTarget();
        }
      }
    } catch (e) {
      if (!mounted || seq != _postSeq) return;
      setState(() => _posting = false);
      if (widget.oid == oidAtCall) {
        _toast(FormatUtils.friendlyError(e, '评论发布失败，请稍后重试'), isError: true);
      }
    }
  }

  CommentItem? _findByRpid(int rpid) {
    for (final c in _comments) {
      if (c.rpid == rpid) return c;
      for (final sub in c.previewReplies) {
        if (sub.rpid == rpid) return sub;
      }
    }
    return null;
  }

  void _replaceByRpid(int rpid, CommentItem Function(CommentItem) transform) {
    for (int i = 0; i < _comments.length; i++) {
      final c = _comments[i];
      if (c.rpid == rpid) {
        _comments[i] = transform(c);
        return;
      }
      final subIdx = c.previewReplies.indexWhere((s) => s.rpid == rpid);
      if (subIdx >= 0) {
        final nextSubs = List<CommentItem>.from(c.previewReplies);
        nextSubs[subIdx] = transform(nextSubs[subIdx]);
        _comments[i] = c.copyWith(previewReplies: nextSubs);
        return;
      }
    }
  }

  void _removeByRpid(int rpid) {
    if (rpid == _focusRpid || rpid == _focusRoot) _dismissTarget();
    if (rpid == _replyTarget?.rpid || rpid == _replyRootRpid) {
      _replyTarget = null;
      _replyRootRpid = null;
    }
    final topIdx = _comments.indexWhere((c) => c.rpid == rpid);
    if (topIdx >= 0) {
      _comments.removeAt(topIdx);
      if (_total > 0) _total--;
      widget.onTotalChanged?.call(_total);
      return;
    }
    for (int i = 0; i < _comments.length; i++) {
      final c = _comments[i];
      final subIdx = c.previewReplies.indexWhere((s) => s.rpid == rpid);
      if (subIdx >= 0) {
        final nextSubs = List<CommentItem>.from(c.previewReplies)
          ..removeAt(subIdx);
        _comments[i] = c.copyWith(
          previewReplies: nextSubs,
          replyCount: (c.replyCount - 1).clamp(0, 9999999),
        );
        if (_total > 0) _total--;
        widget.onTotalChanged?.call(_total);
        return;
      }
    }
  }

  Future<void> _onLikeComment(CommentItem item) async {
    final rpid = item.rpid;
    final oidAtCall = widget.oid;
    if (_votingRpids.contains(rpid)) return;
    if (!await _ensureLogin()) return;
    if (!mounted || widget.oid != oidAtCall || _votingRpids.contains(rpid)) {
      return;
    }

    _votingRpids.add(rpid);
    final current = _findByRpid(rpid) ?? item;
    final nextLiked = !current.liked;
    final prevLiked = current.liked;
    final prevDisliked = current.disliked;
    final prevCount = current.likeCount;

    setState(() {
      _replaceByRpid(
        rpid,
        (c) => c.copyWith(
          liked: nextLiked,
          disliked: nextLiked ? false : c.disliked,
          likeCount: (c.likeCount + (nextLiked ? 1 : -1)).clamp(0, 999999999),
        ),
      );
    });

    try {
      await VideoApi.likeComment(
        type: widget.type,
        oid: current.oid > 0 ? current.oid : oidAtCall,
        rpid: rpid,
        like: nextLiked,
      );
    } catch (e) {
      if (!mounted || widget.oid != oidAtCall) return;
      setState(() {
        _replaceByRpid(
          rpid,
          (c) => c.copyWith(
            liked: prevLiked,
            disliked: prevDisliked,
            likeCount: prevCount,
          ),
        );
      });
      _toast(FormatUtils.friendlyError(e, '点赞失败，请稍后重试'), isError: true);
    } finally {
      _votingRpids.remove(rpid);
    }
  }

  Future<void> _onDislikeComment(CommentItem item) async {
    final rpid = item.rpid;
    final oidAtCall = widget.oid;
    if (_votingRpids.contains(rpid)) return;
    if (!await _ensureLogin()) return;
    if (!mounted || widget.oid != oidAtCall || _votingRpids.contains(rpid)) {
      return;
    }

    _votingRpids.add(rpid);
    final current = _findByRpid(rpid) ?? item;
    final nextDisliked = !current.disliked;
    final prevLiked = current.liked;
    final prevDisliked = current.disliked;
    final prevCount = current.likeCount;

    setState(() {
      _replaceByRpid(
        rpid,
        (c) => c.copyWith(
          disliked: nextDisliked,
          liked: nextDisliked ? false : c.liked,
          likeCount: (nextDisliked && c.liked)
              ? (c.likeCount - 1).clamp(0, 999999999)
              : c.likeCount,
        ),
      );
    });

    try {
      await VideoApi.dislikeComment(
        type: widget.type,
        oid: current.oid > 0 ? current.oid : oidAtCall,
        rpid: rpid,
        dislike: nextDisliked,
      );
    } catch (e) {
      if (!mounted || widget.oid != oidAtCall) return;
      setState(() {
        _replaceByRpid(
          rpid,
          (c) => c.copyWith(
            liked: prevLiked,
            disliked: prevDisliked,
            likeCount: prevCount,
          ),
        );
      });
      _toast(FormatUtils.friendlyError(e, '操作失败，请稍后重试'), isError: true);
    } finally {
      _votingRpids.remove(rpid);
    }
  }

  Future<void> _onDeleteComment(CommentItem item) async {
    final oid = widget.oid;
    final confirmed = await showBiliDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除评论'),
        content: const Text('确定要删除这条评论吗？删除后将无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || widget.oid != oid) return;
    try {
      await VideoApi.deleteComment(
        type: widget.type,
        oid: item.oid > 0 ? item.oid : widget.oid,
        rpid: item.rpid,
      );
      if (!mounted || widget.oid != oid) return;
      setState(() => _removeByRpid(item.rpid));
      _toast('已删除评论');
    } catch (e) {
      if (!mounted) return;
      _toast(FormatUtils.friendlyError(e, '删除失败，请稍后重试'), isError: true);
    }
  }

  Future<void> _openSubRepliesDialog(CommentItem root) async {
    final oid = widget.oid;
    final focused = _focusRoot == root.rpid ? _focusRpid : null;
    await showBiliDialog<void>(
      context: context,
      builder: (_) => _SubRepliesDialog(
        root: root,
        currentPosition: widget.currentPosition,
        focusedRpid: focused,
        type: widget.type,
        oid: root.oid > 0 ? root.oid : widget.oid,
        ownerMid: widget.ownerMid,
        onSeekTimestamp: widget.onSeekTimestamp,
        onRequireLogin: _ensureLogin,
        onRootUpdated: (updated) {
          if (!mounted || widget.oid != oid) return;
          final previous = _findByRpid(updated.rpid);
          if (previous == null) return;
          final delta = updated.replyCount - previous.replyCount;
          setState(() {
            _replaceByRpid(updated.rpid, (_) => updated);
            if (delta != 0) _total = math.max(0, _total + delta);
            if (_focusRoot == updated.rpid &&
                _focusRpid != updated.rpid &&
                !updated.previewReplies.any((r) => r.rpid == _focusRpid)) {
              _dismissTarget();
            }
          });
          if (delta != 0) widget.onTotalChanged?.call(_total);
        },
        onRootDeleted: () {
          if (!mounted || widget.oid != oid) return;
          setState(() => _removeByRpid(root.rpid));
        },
      ),
    );
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    BiliToast.show(context, msg, isError: isError);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final header = _buildHeaderBar(theme);
    final composer = _buildComposer(theme);
    final listWithPopovers = Expanded(
      child: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _dismissPopovers,
            child: Column(
              children: [
                if (_focusRpid != null) _buildFocusBar(theme),
                Expanded(child: SelectionArea(child: _buildCommentList(theme))),
              ],
            ),
          ),
          _buildPopoverLayer(theme),
        ],
      ),
    );

    return Column(
      children: [
        header,
        if (!widget.compact) ...[
          composer,
          const Divider(height: 1),
          listWithPopovers,
        ] else ...[
          const Divider(height: 1),
          listWithPopovers,
          const Divider(height: 1),
          composer,
        ],
      ],
    );
  }

  Widget _buildHeaderBar(ThemeData theme) {
    final displayCount = _total > 0 ? _total : widget.totalHint;
    final activeText = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 14 : 16,
        widget.compact ? 10 : 10,
        widget.compact ? 8 : 10,
        8,
      ),
      child: Row(
        children: [
          Text(
            widget.headerTitle ?? '评论',
            style: TextStyle(
              fontSize: widget.compact ? 15 : 15.5,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
          if (displayCount > 0) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                FormatUtils.formatCount(displayCount),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
          const SizedBox(width: 16),
          _CommentSortTab(
            label: '最热',
            selected: _mode == 3,
            activeColor: activeText,
            mutedColor: muted,
            onTap: () {
              if (_mode != 3) {
                _dismissTarget();
                setState(() => _mode = 3);
                _loadComments(reset: true);
              }
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Container(width: 1, height: 11, color: theme.dividerColor),
          ),
          _CommentSortTab(
            label: '最新',
            selected: _mode == 2,
            activeColor: activeText,
            mutedColor: muted,
            onTap: () {
              if (_mode != 2) {
                _dismissTarget();
                setState(() => _mode = 2);
                _loadComments(reset: true);
              }
            },
          ),
          const Spacer(),
          IconButton(
            tooltip: '刷新评论',
            icon: Icon(Icons.refresh_rounded, size: 18, color: muted),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            padding: EdgeInsets.zero,
            onPressed: () => _loadComments(reset: true),
          ),
          if (widget.onClose != null)
            IconButton(
              tooltip: '关闭评论',
              icon: Icon(Icons.close_rounded, size: 19, color: muted),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              padding: EdgeInsets.zero,
              onPressed: widget.onClose,
            ),
        ],
      ),
    );
  }

  Widget _buildFocusBar(ThemeData theme) {
    final error = _focusError;
    final color = error != null
        ? theme.colorScheme.error
        : BiliTheme.linkColorFor(theme.brightness);
    final text =
        error ??
        (_locating
            ? '正在定位评论…'
            : _justPosted
            ? '刚刚发布'
            : '已定位到消息中的评论');
    return Container(
      color: color.withValues(alpha: 0.07),
      padding: const EdgeInsets.only(left: 14, right: 6),
      child: Row(
        children: [
          Icon(
            error != null ? Icons.info_outline : Icons.my_location_rounded,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BiliTheme.textStyle(fontSize: 13, color: color),
              ),
            ),
          ),
          if (!_locating)
            TextButton(
              onPressed: error != null ? _locateComment : _revealTarget,
              child: Text(error != null ? '重试' : '查看'),
            ),
          IconButton(
            tooltip: '返回全部评论',
            visualDensity: VisualDensity.compact,
            onPressed: () {
              _dismissTarget();
              _loadComments(reset: true);
            },
            icon: const Icon(Icons.close_rounded, size: 17),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final linkColor = BiliTheme.linkColorFor(theme.brightness);
    final surfaceFill =
        isDark ? const Color(0xFF24262A) : const Color(0xFFF1F2F3);
    final focusedFill =
        isDark ? const Color(0xFF1E2023) : const Color(0xFFFFFFFF);
    final replyAnimDur = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 160),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 12 : 14,
        widget.compact ? 8 : 6,
        widget.compact ? 12 : 14,
        widget.compact ? 10 : 12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1:1 Bilibili Left Avatar Slot (40px diameter / radius 20) — GPU translate, zero relayout!
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: _replyTarget != null ? 28.0 : 2.0),
            duration: replyAnimDur,
            curve: BiliMotion.easeOutExpo,
            builder: (context, dy, child) => Transform.translate(
              offset: Offset(0, dy),
              child: child,
            ),
            child: ValueListenableBuilder<BiliUser?>(
              valueListenable: AppState.instance.authNotifier,
              builder: (context, user, _) {
                if (user != null && user.face.isNotEmpty) {
                  return BiliAvatar(
                    url: user.face,
                    radius: 20,
                    onTap: () => AppNavigator.openSpace(
                      context,
                      user.mid,
                      uname: user.uname,
                    ),
                  );
                }
                return Tooltip(
                  message: '点击登录后发表评论',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _ensureLogin,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark
                              ? const Color(0xFF2C2F35)
                              : const Color(0xFFEAECEF),
                          border: Border.all(
                            color: theme.dividerColor.withValues(alpha: 0.7),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: BiliTvMark(
                          size: 19,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSize(
                  duration: replyAnimDur,
                  curve: BiliMotion.easeOutExpo,
                  alignment: Alignment.topLeft,
                  child: _replyTarget == null
                      ? const SizedBox.shrink()
                      : Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: BiliTheme.biliBlue.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  '回复 @${_replyTarget!.uname}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: BiliTheme.textStyle(
                                    fontSize: 12,
                                    color: linkColor,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _clearReplyTarget,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '取消',
                                        style: BiliTheme.textStyle(
                                          fontSize: 11.5,
                                          color: linkColor,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      Icon(
                                        Icons.close_rounded,
                                        size: 13,
                                        color: linkColor,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                AnimatedContainer(
                  duration: BiliMotion.resolveDuration(
                    context,
                    BiliMotion.hover,
                  ),
                  curve: BiliMotion.easeOutExpo,
                  decoration: BoxDecoration(
                    color: _composerFocused ? focusedFill : surfaceFill,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _composerFocused
                          ? BiliTheme.biliBlue.withValues(alpha: 0.85)
                          : theme.dividerColor.withValues(alpha: 0.7),
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Focus(
                        onKeyEvent: (_, event) {
                          if (event is! KeyDownEvent) {
                            return KeyEventResult.ignored;
                          }
                          if (event.logicalKey == LogicalKeyboardKey.escape) {
                            if (_showAtPicker || _showEmojiPicker) {
                              _dismissPopovers();
                              return KeyEventResult.handled;
                            }
                            if (_replyTarget != null) {
                              _clearReplyTarget();
                              return KeyEventResult.handled;
                            }
                          }
                          final isEnter = event.logicalKey ==
                                  LogicalKeyboardKey.enter ||
                              event.logicalKey ==
                                  LogicalKeyboardKey.numpadEnter;
                          if (isEnter &&
                              HardwareKeyboard.instance.isControlPressed) {
                            _submitComment();
                            return KeyEventResult.handled;
                          }
                          return KeyEventResult.ignored;
                        },
                        child: TextField(
                          controller: _inputCtrl,
                          focusNode: _inputFocus,
                          minLines: 1,
                          maxLines: 4,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.45,
                            color: theme.colorScheme.onSurface,
                          ),
                          decoration: InputDecoration(
                            filled: false,
                            isDense: true,
                            hintText: _replyTarget != null
                                ? '写下你的回复'
                                : '发一条友善的评论',
                            hintStyle: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? BiliTheme.darkTextMuted
                                  : BiliTheme.lightTextMuted,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.fromLTRB(
                              11,
                              9,
                              11,
                              6,
                            ),
                          ),
                        ),
                      ),
                      // Inline Bilibili desktop composer toolbar
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                        child: Row(
                          children: [
                            _ComposerToolbarBtn(
                              key: const Key('comment_emoji_btn'),
                              tooltip: '插入表情',
                              active: _showEmojiPicker,
                              activeColor: primary,
                              mutedColor: theme.colorScheme.onSurfaceVariant,
                              iconBuilder: (color) => BiliEmojiVectorIcon(
                                color: color,
                                size: 17,
                              ),
                              onTap: () {
                                final next = !_showEmojiPicker;
                                setState(() {
                                  _showEmojiPicker = next;
                                  if (next) _showAtPicker = false;
                                });
                                if (next) _ensureEmotesLoaded();
                              },
                            ),
                            const SizedBox(width: 2),
                            _ComposerToolbarBtn(
                              key: const Key('comment_at_btn'),
                              tooltip: '@ 提及 UP 主或好友',
                              active: _showAtPicker,
                              activeColor: BiliTheme.biliBlue,
                              mutedColor: theme.colorScheme.onSurfaceVariant,
                              iconBuilder: (color) => BiliAtVectorIcon(
                                color: color,
                                size: 17,
                              ),
                              onTap: _triggerToolbarAt,
                            ),
                            if (widget.currentPosition != null)
                              CommentTimeButton(
                                controller: _inputCtrl,
                                focus: _inputFocus,
                                currentPosition: widget.currentPosition!,
                                onInsert: _dismissPopovers,
                              ),
                            const Spacer(),
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _inputCtrl,
                              builder: (context, val, _) {
                                final canPost =
                                    val.text.trim().isNotEmpty && !_posting;
                                return _BiliPublishButton(
                                  label: _posting ? '发送中' : _replyTarget != null ? '回复' : '发布',
                                  enabled: canPost,
                                  isDark: isDark,
                                  onPressed: canPost ? _submitComment : null,
                                );
                              },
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
        ],
      ),
    );
  }

  Widget _buildPopoverLayer(ThemeData theme) {
    final atVisible = _showAtPicker && _atCandidates.isNotEmpty;
    final emojiVisible = _showEmojiPicker;
    final isBottomAnchored = widget.compact;
    final anchor = isBottomAnchored ? Alignment.bottomLeft : Alignment.topLeft;
    final emojiOrigin = Alignment(-0.78, isBottomAnchored ? 1.0 : -1.0);
    final atOrigin = Alignment(-0.62, isBottomAnchored ? 1.0 : -1.0);

    return Positioned(
      left: 12,
      right: 12,
      top: isBottomAnchored ? null : 6,
      bottom: isBottomAnchored ? 6 : null,
      child: Stack(
        alignment: anchor,
        children: [
          BiliOriginPopover(
            visible: atVisible,
            origin: atOrigin,
            builder: (ctx) => _buildAtPopoverCard(theme),
          ),
          BiliOriginPopover(
            visible: emojiVisible,
            origin: emojiOrigin,
            builder: (ctx) => _buildEmojiPopoverCard(theme),
          ),
        ],
      ),
    );
  }

  Widget _buildAtPopoverCard(ThemeData theme) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      color: theme.colorScheme.surface,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxHeight: 230),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: theme.dividerColor),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
              child: Row(
                children: [
                  Text(
                    _atQuery.isEmpty ? '选择要 @ 的人' : '搜索 "@$_atQuery"',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _showAtPicker = false),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.close_rounded,
                          size: 15,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: Scrollbar(
                controller: _atListScrollCtrl,
                child: ListView.builder(
                  controller: _atListScrollCtrl,
                  shrinkWrap: true,
                  itemCount: _atCandidates.length,
                  itemBuilder: (context, i) {
                    final u = _atCandidates[i];
                    return ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      leading: BiliAvatar(url: u.face, radius: 14),
                      title: Text(
                        FormatUtils.safeText(u.uname, '未知用户'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      subtitle: u.sign.isNotEmpty
                          ? Text(
                              u.sign,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            )
                          : null,
                      onTap: () => _insertMention(u),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _emoteTooltipName(BiliEmoteItem emote) {
    if (emote.alias.isNotEmpty) return emote.alias;
    final t = emote.text.trim();
    if (t.length > 2 && t.startsWith('[') && t.endsWith(']')) {
      return t.substring(1, t.length - 1);
    }
    return t;
  }

  Widget _buildEmojiPopoverCard(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final pkgs = _activeEmotePackages;
    final safeIdx =
        pkgs.isEmpty ? 0 : _selectedEmotePkgIdx.clamp(0, pkgs.length - 1);
    final activePkg = pkgs.isNotEmpty ? pkgs[safeIdx] : null;
    final hasImageStickers =
        activePkg != null && activePkg.emotes.any((e) => e.url.isNotEmpty);

    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      color: theme.colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: theme.dividerColor),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header bar with active package name & close button
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
              child: Row(
                children: [
                  Text(
                    activePkg?.name ?? 'B 站表情',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _showEmojiPicker = false),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          Icons.close_rounded,
                          size: 15,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // Scrollable Sticker Grid / Kaomoji Panel
            SizedBox(
              height: widget.compact ? 168 : 188,
              child: _loadingEmotes && pkgs.isEmpty
                  ? const Center(
                      child: BiliTvLoadingIndicator(size: 28, label: '加载表情包...'),
                    )
                  : activePkg == null || activePkg.emotes.isEmpty
                      ? Center(
                          child: Text(
                            '暂无可用表情',
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : Scrollbar(
                          controller: _emojiGridScrollCtrl,
                          child: hasImageStickers
                              ? GridView.builder(
                                  controller: _emojiGridScrollCtrl,
                                  padding: const EdgeInsets.all(10),
                                  gridDelegate:
                                      const SliverGridDelegateWithMaxCrossAxisExtent(
                                    maxCrossAxisExtent: 44,
                                    mainAxisSpacing: 6,
                                    crossAxisSpacing: 6,
                                    childAspectRatio: 1.0,
                                  ),
                                  itemCount: activePkg.emotes.length,
                                  itemBuilder: (context, index) {
                                    final emote = activePkg.emotes[index];
                                    return _EmoteStickerTile(
                                      emote: emote,
                                      tooltip: _emoteTooltipName(emote),
                                      isDark: isDark,
                                      onTap: () =>
                                          _insertEmoteToken(emote.text),
                                    );
                                  },
                                )
                              : SingleChildScrollView(
                                  controller: _emojiGridScrollCtrl,
                                  padding: const EdgeInsets.all(10),
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: activePkg.emotes.map((emote) {
                                      return _EmoteTextChip(
                                        label: emote.alias.isNotEmpty &&
                                                emote.text.startsWith('[')
                                            ? '[${emote.alias}]'
                                            : emote.text,
                                        isDark: isDark,
                                        onTap: () =>
                                            _insertEmoteToken(emote.text),
                                      );
                                    }).toList(),
                                  ),
                                ),
                        ),
            ),
            // Official Bilibili Bottom Package Category Tab Strip
            if (pkgs.isNotEmpty) ...[
              const Divider(height: 1),
              Container(
                height: 36,
                width: double.infinity,
                color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
                child: SingleChildScrollView(
                  controller: _emojiTabScrollCtrl,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: List.generate(pkgs.length, (i) {
                      final pkg = pkgs[i];
                      final selected = i == safeIdx;
                      return _EmotePackageTab(
                        pkg: pkg,
                        selected: selected,
                        isDark: isDark,
                        onTap: () {
                          if (_selectedEmotePkgIdx != i) {
                            setState(() => _selectedEmotePkgIdx = i);
                            if (_emojiGridScrollCtrl.hasClients) {
                              _emojiGridScrollCtrl.jumpTo(0);
                            }
                          }
                        },
                      );
                    }),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCommentList(ThemeData theme) {
    if (_comments.isEmpty && (_loading || _locating)) {
      return Scrollbar(
        controller: _listScrollCtrl,
        child: SingleChildScrollView(
          controller: _listScrollCtrl,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: BiliCommentSkeletonList(itemCount: widget.compact ? 4 : 5),
        ),
      );
    }

    if (_comments.isEmpty && _error != null) {
      return BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.networkError,
        message: _error!,
        actionLabel: '重新加载',
        onAction: () => _loadComments(reset: true),
        size: widget.compact ? 60 : 68,
      );
    }

    if (_comments.isEmpty) {
      return BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.empty,
        message: '还没有评论，快来抢沙发吧~',
        size: widget.compact ? 60 : 68,
      );
    }

    final currentMid = AppState.instance.currentMid;

    return Scrollbar(
      controller: _listScrollCtrl,
      child: ListView.separated(
        controller: _listScrollCtrl,
        padding: EdgeInsets.fromLTRB(
          widget.compact ? 12 : 14,
          10,
          widget.compact ? 12 : 14,
          20,
        ),
        itemCount: _comments.length + 1,
        separatorBuilder: (_, idx) => idx < _comments.length - 1
            ? Divider(
                height: 22,
                color: theme.dividerColor.withValues(alpha: 0.55),
              )
            : const SizedBox(height: 8),
        itemBuilder: (context, index) {
          if (index == _comments.length) {
            if (_loading) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Center(child: BiliTvLoadingIndicator(size: 28)),
              );
            }
            if (_error != null) {
              return Center(
                child: TextButton(
                  onPressed: () => _loadComments(),
                  child: Text('${_error!} · 点击重试'),
                ),
              );
            }
            if (_isEnd) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: Text(
                    '没有更多评论了',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            }
            return Center(
              child: TextButton(
                onPressed: () => _loadComments(),
                child: const Text('加载更多评论'),
              ),
            );
          }

          final item = _comments[index];
          final isHotComment =
              _mode == 3 &&
              !item.isPinned &&
              item.likeCount >= 200 &&
              index < 5;
          final focused =
              !_locating && _focusError == null && _focusRoot == item.rpid
              ? _focusRpid
              : null;
          final card = _BiliCommentCard(
            key: ValueKey(item.rpid),
            item: item,
            focusedRpid: focused,
            highlightKey: _highlightKey,
            ownerMid: widget.ownerMid,
            currentUserMid: currentMid,
            compact: widget.compact,
            isHotComment: isHotComment,
            onSeekTimestamp: widget.onSeekTimestamp,
            onLike: () => _onLikeComment(item),
            onDislike: () => _onDislikeComment(item),
            onReply: () => _startReply(item),
            onDelete: () => _onDeleteComment(item),
            onLikeSub: _onLikeComment,
            onDislikeSub: _onDislikeComment,
            onReplySub: (sub) => _startReply(sub, rootRpid: item.rpid),
            onDeleteSub: _onDeleteComment,
            onOpenReplies: () => _openSubRepliesDialog(item),
          );
          return focused == item.rpid
              ? _CommentHighlight(key: _highlightKey, child: card)
              : card;
        },
      ),
    );
  }
}

/// Top-level 1:1 Bilibili desktop comment card with 42px avatar, rich body,
/// action footer, and 24px-avatar inline sub-replies (楼中楼).
class _BiliCommentCard extends StatelessWidget {
  final CommentItem item;
  final int? focusedRpid;
  final GlobalKey? highlightKey;
  final int ownerMid;
  final int currentUserMid;
  final bool compact;
  final bool isHotComment;
  final ValueChanged<Duration>? onSeekTimestamp;
  final VoidCallback onLike;
  final VoidCallback onDislike;
  final VoidCallback onReply;
  final VoidCallback onDelete;
  final ValueChanged<CommentItem> onLikeSub;
  final ValueChanged<CommentItem> onDislikeSub;
  final ValueChanged<CommentItem> onReplySub;
  final ValueChanged<CommentItem> onDeleteSub;
  final VoidCallback onOpenReplies;
  final bool showSubReplies;

  const _BiliCommentCard({
    super.key,
    required this.item,
    this.focusedRpid,
    this.highlightKey,
    required this.ownerMid,
    required this.currentUserMid,
    required this.compact,
    this.isHotComment = false,
    this.onSeekTimestamp,
    required this.onLike,
    required this.onDislike,
    required this.onReply,
    required this.onDelete,
    required this.onLikeSub,
    required this.onDislikeSub,
    required this.onReplySub,
    required this.onDeleteSub,
    required this.onOpenReplies,
    this.showSubReplies = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isVideoUp = ownerMid > 0 && item.mid == ownerMid;
    final isOwn = currentUserMid > 0 && item.mid == currentUserMid;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1:1 Bilibili Top-Level Comment Avatar: 42px (radius: 21) in cleanly aligned pendant-safe slot
        SizedBox(
          width: compact ? 48 : 52,
          child: Align(
            alignment: Alignment.topCenter,
            child: BiliAvatar(
              url: item.avatar,
              radius: 21,
              pendantUrl: item.pendantUrl,
              officialType: item.officialType,
              onTap: () =>
                  AppNavigator.openSpace(context, item.mid, uname: item.uname),
            ),
          ),
        ),
        SizedBox(width: compact ? 8 : 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Username Header Row (never crushed, NO UP主觉得很赞 here!)
              _CommentAuthorHeader(
                uname: item.uname,
                mid: item.mid,
                level: item.level,
                isVip: item.isVip,
                isVideoUp: isVideoUp,
                fansMedalName: item.fansMedalName,
                fansMedalLevel: item.fansMedalLevel,
                fontSize: 14,
              ),
              const SizedBox(height: 5),
              // Rich Comment Body (with pinned/hot badge, @mentions, emotes, clickable timestamps, expand clamp)
              _RichCommentBody(
                item: item,
                isSubReply: false,
                isHotComment: isHotComment,
                fontSize: 14.5,
                onSeekTimestamp: onSeekTimestamp,
              ),
              if (item.pictures.isNotEmpty) ...[
                const SizedBox(height: 8),
                _CommentPicturesGrid(pictures: item.pictures),
              ],
              const SizedBox(height: 7),
              // Footer Meta Row (time, IP location, Like, Dislike, Reply, Delete, UP主觉得很赞)
              _CommentActionFooter(
                item: item,
                isOwn: isOwn,
                onLike: onLike,
                onDislike: onDislike,
                onReply: onReply,
                onDelete: onDelete,
              ),
              // Inline Sub-Replies (楼中楼) with 24px avatars
              if (showSubReplies &&
                  (item.previewReplies.isNotEmpty || item.replyCount > 0)) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF222428)
                        : const Color(0xFFF6F7F8),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, sub)
                          in item.previewReplies.take(3).indexed) ...[
                        if (i > 0) const SizedBox(height: 8),
                        _SubReplyRow(
                          key: sub.rpid == focusedRpid
                              ? highlightKey
                              : ValueKey(sub.rpid),
                          sub: sub,
                          highlighted: sub.rpid == focusedRpid,
                          ownerMid: ownerMid,
                          currentUserMid: currentUserMid,
                          onSeekTimestamp: onSeekTimestamp,
                          onLike: () => onLikeSub(sub),
                          onDislike: () => onDislikeSub(sub),
                          onReply: () => onReplySub(sub),
                          onDelete: () => onDeleteSub(sub),
                        ),
                      ],
                      if (item.replyCount >
                              item.previewReplies.take(3).length ||
                          item.replyCount > 3) ...[
                        if (item.previewReplies.isNotEmpty)
                          const SizedBox(height: 6),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onOpenReplies,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text.rich(
                                TextSpan(
                                  style: BiliTheme.textStyle(
                                    fontSize: 12,
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                  children: [
                                    TextSpan(text: '共 ${item.replyCount} 条回复，'),
                                    TextSpan(
                                      text: '点击查看',
                                      style: TextStyle(
                                        color: BiliTheme.linkColorFor(
                                          theme.brightness,
                                        ),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Ease into a stable highlight so the reply stays identifiable when scrolling.
class _CommentHighlight extends StatelessWidget {
  final Widget child;
  const _CommentHighlight({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.22, end: 0.08),
      duration: BiliMotion.resolveDuration(
        context,
        const Duration(milliseconds: 650),
      ),
      curve: BiliMotion.easeOut,
      builder: (context, alpha, child) => Container(
        decoration: BoxDecoration(
          color: BiliTheme.biliBlue.withValues(alpha: alpha),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: BiliTheme.biliBlue.withValues(alpha: 0.35)),
        ),
        padding: const EdgeInsets.all(8),
        child: child,
      ),
      child: child,
    );
  }
}

class _SubReplyRow extends StatelessWidget {
  final CommentItem sub;
  final bool highlighted;
  final int ownerMid;
  final int currentUserMid;
  final ValueChanged<Duration>? onSeekTimestamp;
  final VoidCallback onLike;
  final VoidCallback onDislike;
  final VoidCallback onReply;
  final VoidCallback onDelete;

  const _SubReplyRow({
    super.key,
    required this.sub,
    this.highlighted = false,
    required this.ownerMid,
    required this.currentUserMid,
    this.onSeekTimestamp,
    required this.onLike,
    required this.onDislike,
    required this.onReply,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isVideoUp = ownerMid > 0 && sub.mid == ownerMid;
    final isOwn = currentUserMid > 0 && sub.mid == currentUserMid;

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1:1 Bilibili Sub-Reply Avatar: 24px (radius: 12)
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: BiliAvatar(
            url: sub.avatar,
            radius: 12,
            officialType: sub.officialType,
            onTap: () =>
                AppNavigator.openSpace(context, sub.mid, uname: sub.uname),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CommentAuthorHeader(
                uname: sub.uname,
                mid: sub.mid,
                level: sub.level,
                isVip: sub.isVip,
                isVideoUp: isVideoUp,
                fansMedalName: sub.fansMedalName,
                fansMedalLevel: sub.fansMedalLevel,
                fontSize: 13,
              ),
              const SizedBox(height: 3),
              _RichCommentBody(
                item: sub,
                isSubReply: true,
                fontSize: 14,
                onSeekTimestamp: onSeekTimestamp,
              ),
              if (sub.pictures.isNotEmpty) ...[
                const SizedBox(height: 6),
                _CommentPicturesGrid(pictures: sub.pictures, size: 72),
              ],
              const SizedBox(height: 4),
              _CommentActionFooter(
                item: sub,
                isOwn: isOwn,
                compact: true,
                onLike: onLike,
                onDislike: onDislike,
                onReply: onReply,
                onDelete: onDelete,
              ),
            ],
          ),
        ),
      ],
    );
    return highlighted ? _CommentHighlight(child: row) : row;
  }
}

class _CommentAuthorHeader extends StatelessWidget {
  final String uname;
  final int mid;
  final int level;
  final bool isVip;
  final bool isVideoUp;
  final String fansMedalName;
  final int fansMedalLevel;
  final double fontSize;

  const _CommentAuthorHeader({
    required this.uname,
    required this.mid,
    required this.level,
    required this.isVip,
    required this.isVideoUp,
    required this.fansMedalName,
    required this.fansMedalLevel,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final safeName = FormatUtils.safeText(uname, '匿名用户');

    return Wrap(
      spacing: 5,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        BiliHoverLink(
          text: safeName,
          onTap: () => AppNavigator.openSpace(context, mid, uname: safeName),
          style: BiliTheme.textStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: isVip ? _kVipPink : theme.colorScheme.onSurface,
          ),
        ),
        BiliLevelBadge(level: level),
        if (isVideoUp) const BiliUpTag(filled: true),
        if (fansMedalName.isNotEmpty && fansMedalLevel > 0)
          _FansMedalChip(name: fansMedalName, level: fansMedalLevel),
      ],
    );
  }
}

class _FansMedalChip extends StatelessWidget {
  final String name;
  final int level;

  const _FansMedalChip({required this.name, required this.level});

  static ({Color start, Color end}) _tierColors(int lv) {
    if (lv >= 21) {
      // 21+: royal-gold
      return (start: const Color(0xFFECA934), end: const Color(0xFFC88318));
    }
    if (lv >= 17) {
      // 17-20: coral-red
      return (start: const Color(0xFFEC6C5C), end: const Color(0xFFD64B3C));
    }
    if (lv >= 13) {
      // 13-16: rose-pink
      return (start: const Color(0xFFD86B94), end: const Color(0xFFC24E7C));
    }
    if (lv >= 9) {
      // 9-12: lavender
      return (start: const Color(0xFF8D7CE6), end: const Color(0xFF7360D4));
    }
    if (lv >= 5) {
      // 5-8: slate-blue
      return (start: const Color(0xFF607FA3), end: const Color(0xFF476385));
    }
    // 1-4: teal
    return (start: const Color(0xFF4EBF9B), end: const Color(0xFF36A382));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tier = _tierColors(level);
    final levelTextColor = isDark ? tier.start : tier.end;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? BiliTheme.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: tier.end.withValues(alpha: isDark ? 0.85 : 0.78),
          width: 0.9,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [tier.start, tier.end],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            constraints: const BoxConstraints(maxWidth: 78),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BiliTheme.textStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            child: Text(
              '$level',
              style: BiliTheme.textStyle(
                color: levelTextColor,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentActionFooter extends StatelessWidget {
  final CommentItem item;
  final bool isOwn;
  final bool compact;
  final VoidCallback onLike;
  final VoidCallback onDislike;
  final VoidCallback onReply;
  final VoidCallback onDelete;

  const _CommentActionFooter({
    required this.item,
    required this.isOwn,
    this.compact = false,
    required this.onLike,
    required this.onDislike,
    required this.onReply,
    required this.onDelete,
  });

  String _formatLocation(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty || cleaned.toLowerCase() == 'null') return '';
    if (cleaned.startsWith('IP属地')) return cleaned;
    return 'IP属地：$cleaned';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final primary = theme.colorScheme.primary;
    final timeStr = FormatUtils.formatTimestamp(item.ctime);
    final locStr = _formatLocation(item.location);

    return Wrap(
      spacing: compact ? 10 : 12,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (timeStr.isNotEmpty && item.videoCommentUrl != null)
          Tooltip(
            message: '复制评论链接',
            child: BiliHoverLink(
              text: timeStr,
              style: TextStyle(
                fontSize: 12, color: muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              onTap: () async {
                try {
                  await Clipboard.setData(ClipboardData(text: item.videoCommentUrl!));
                  if (context.mounted) BiliToast.show(context, '已复制评论链接');
                } on PlatformException {
                  if (context.mounted) BiliToast.show(context, '无法写入剪贴板', isError: true);
                }
              },
            ),
          )
        else if (timeStr.isNotEmpty)
          Text(timeStr, style: TextStyle(fontSize: 12, color: muted)),
        if (!compact && locStr.isNotEmpty)
          Text(
            locStr,
            style: TextStyle(fontSize: 12, color: muted),
          ),
        // Like button with 240ms popOut bounce + 5 pink micro-sparks & crisp blue hover
        _AnimatedCommentLikeButton(
          liked: item.liked,
          likeCount: item.likeCount,
          activeColor: primary,
          mutedColor: muted,
          hoverColor: BiliTheme.linkColorFor(theme.brightness),
          onTap: onLike,
        ),
        // Dislike button with crisp blue hover
        _HoverDislikeButton(
          disliked: item.disliked,
          activeColor: primary,
          mutedColor: muted,
          hoverColor: BiliTheme.linkColorFor(theme.brightness),
          onTap: onDislike,
        ),
        // Reply button with crisp blue hover
        _HoverFooterTextButton(
          label: '回复',
          idleColor: muted,
          hoverColor: BiliTheme.linkColorFor(theme.brightness),
          onTap: onReply,
        ),
        // Delete own comment with crisp blue hover
        if (isOwn)
          _HoverFooterTextButton(
            label: '删除',
            idleColor: muted,
            hoverColor: BiliTheme.linkColorFor(theme.brightness),
            onTap: onDelete,
          ),
        // Official Bilibili placement: UP主觉得很赞 in the footer meta row!
        if (item.upLiked)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: BiliTheme.biliPink.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(BiliTheme.rXs),
            ),
            child: Text(
              'UP主觉得很赞',
              style: BiliTheme.textStyle(
                fontSize: 11,
                color: BiliTheme.biliPink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

/// Renders rich Bilibili comment text with:
/// - Official [BiliPinnedTag] (`置顶`) or [BiliHotCommentTag] (`热评`) at start
/// - Clean sub-reply `回复 @Target : body` parsing (NO double-colon prefix!)
/// - Clickable `@mentions` resolving `mid` via `atNameToMid`
/// - Inline `[emote]` sticker `WidgetSpan`s (`thumbType: BiliThumbType.micro`)
/// - Clickable video timestamps (`01:23`, `1:02:05`) invoking [onSeekTimestamp]
/// - Automatic 6-line clamp with smooth [AnimatedSize] `"展开"` / `"收起"` toggle
class _RichCommentBody extends StatefulWidget {
  final CommentItem item;
  final bool isSubReply;
  final bool isHotComment;
  final double fontSize;
  final ValueChanged<Duration>? onSeekTimestamp;

  const _RichCommentBody({
    required this.item,
    required this.isSubReply,
    this.isHotComment = false,
    required this.fontSize,
    this.onSeekTimestamp,
  });

  @override
  State<_RichCommentBody> createState() => _RichCommentBodyState();
}

class _RichCommentBodyState extends State<_RichCommentBody> {
  static final RegExp _subReplyLeadRegex = RegExp(
    r'^回复\s+@([^@\n:：]{1,30}?)\s*[:：]\s*',
  );
  static final RegExp _tokenRegex = RegExp(
    r'(\[[^\[\]]{1,24}\])|(@[^\s@:：,，。!！?？]+)|((?<![:\d])(?:\d{1,2}:)?[0-5]?\d:[0-5]\d(?![:\d]))',
  );

  final List<TapGestureRecognizer> _recognizers = [];
  bool _expanded = false;
  String? _cachedMsg;
  double? _cachedMaxWidth;
  double? _cachedTextScale;
  double? _cachedFontSize;
  bool _cachedNeedsClamp = false;

  @override
  void didUpdateWidget(covariant _RichCommentBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.rpid != widget.item.rpid) {
      _expanded = false;
      _cachedMsg = null;
    }
  }

  bool _computeNeedsClamp({
    required String message,
    required double maxWidth,
    required TextScaler textScaler,
    required TextStyle baseStyle,
  }) {
    final effectiveWidth = maxWidth > 0 ? maxWidth : 300.0;
    final scale = textScaler.scale(1.0);
    if (_cachedMsg == message &&
        _cachedMaxWidth != null &&
        (_cachedMaxWidth! - effectiveWidth).abs() < 0.5 &&
        _cachedTextScale == scale &&
        _cachedFontSize == widget.fontSize) {
      return _cachedNeedsClamp;
    }
    final tp = TextPainter(
      text: TextSpan(text: message, style: baseStyle),
      maxLines: 6,
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(maxWidth: effectiveWidth);
    final exceeds = tp.didExceedMaxLines;
    tp.dispose();
    _cachedMsg = message;
    _cachedMaxWidth = effectiveWidth;
    _cachedTextScale = scale;
    _cachedFontSize = widget.fontSize;
    _cachedNeedsClamp = exceeds;
    return exceeds;
  }

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  void _clearRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  TapGestureRecognizer _makeTap(VoidCallback onTap) {
    final rec = TapGestureRecognizer()..onTap = onTap;
    _recognizers.add(rec);
    return rec;
  }

  int _resolveMentionMid(String rawName) {
    final map = widget.item.atNameToMid;
    if (map.isEmpty) return 0;
    final exact = map[rawName];
    if (exact != null && exact > 0) return exact;
    final trimmed = rawName.trim();
    for (final entry in map.entries) {
      if (entry.key == trimmed || entry.key.toLowerCase() == trimmed.toLowerCase()) {
        return entry.value;
      }
    }
    return 0;
  }

  Duration? _parseTimestamp(String raw) {
    final parts = raw.split(':');
    if (parts.length == 2) {
      final m = int.tryParse(parts[0]);
      final s = int.tryParse(parts[1]);
      if (m != null && s != null && m < 600 && s < 60) {
        return Duration(minutes: m, seconds: s);
      }
    } else if (parts.length == 3) {
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final s = int.tryParse(parts[2]);
      if (h != null && m != null && s != null && h < 24 && m < 60 && s < 60) {
        return Duration(hours: h, minutes: m, seconds: s);
      }
    }
    return null;
  }

  List<InlineSpan> _buildSpans(
    BuildContext context,
    TextStyle baseStyle,
    Color linkColor,
  ) {
    _clearRecognizers();
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final spans = <InlineSpan>[];

    if (!widget.isSubReply && widget.item.isPinned) {
      spans.add(
        const WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: EdgeInsets.only(right: 6),
            child: BiliPinnedTag(),
          ),
        ),
      );
    } else if (!widget.isSubReply && widget.isHotComment) {
      spans.add(
        const WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: EdgeInsets.only(right: 6),
            child: BiliHotCommentTag(),
          ),
        ),
      );
    }

    String body = widget.item.message;

    // 1:1 Bilibili Sub-Reply lead parsing ("回复 @TargetName :正文") without duplicate prefix
    if (widget.isSubReply) {
      final leadMatch = _subReplyLeadRegex.firstMatch(body);
      if (leadMatch != null) {
        final targetName = leadMatch.group(1) ?? '';
        final targetMid = _resolveMentionMid(targetName);
        spans.add(
          TextSpan(
            text: '回复 ',
            style: baseStyle.copyWith(color: muted),
          ),
        );
        spans.add(
          TextSpan(
            text: '@$targetName',
            style: baseStyle.copyWith(
              color: linkColor,
              fontWeight: FontWeight.w700,
            ),
            recognizer: targetMid > 0
                ? _makeTap(
                    () => AppNavigator.openSpace(
                      context,
                      targetMid,
                      uname: targetName,
                    ),
                  )
                : null,
          ),
        );
        spans.add(
          TextSpan(
            text: '：',
            style: baseStyle.copyWith(color: muted),
          ),
        );
        body = body.substring(leadMatch.end);
      }
    }

    int cursor = 0;
    for (final m in _tokenRegex.allMatches(body)) {
      if (m.start > cursor) {
        spans.add(
          TextSpan(text: body.substring(cursor, m.start), style: baseStyle),
        );
      }

      final emoteToken = m.group(1);
      final mentionToken = m.group(2);
      final timeToken = m.group(3);

      if (emoteToken != null) {
        final emoteUrl = widget.item.emotes[emoteToken];
        if (emoteUrl != null && emoteUrl.isNotEmpty) {
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: BiliImage(
                  url: emoteUrl,
                  width: 20,
                  height: 20,
                  fit: BoxFit.contain,
                  thumbType: BiliThumbType.micro,
                ),
              ),
            ),
          );
        } else {
          spans.add(TextSpan(text: emoteToken, style: baseStyle));
        }
      } else if (mentionToken != null) {
        final uname = mentionToken.substring(1);
        final mid = _resolveMentionMid(uname);
        spans.add(
          TextSpan(
            text: mentionToken,
            style: baseStyle.copyWith(
              color: linkColor,
              fontWeight: FontWeight.w700,
            ),
            recognizer: mid > 0
                ? _makeTap(
                    () => AppNavigator.openSpace(context, mid, uname: uname),
                  )
                : null,
          ),
        );
      } else if (timeToken != null) {
        final duration = _parseTimestamp(timeToken);
        if (duration != null && widget.onSeekTimestamp != null) {
          spans.add(
            TextSpan(
              text: timeToken,
              style: baseStyle.copyWith(
                color: linkColor,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              recognizer: _makeTap(() => widget.onSeekTimestamp!(duration)),
            ),
          );
        } else {
          spans.add(TextSpan(text: timeToken, style: baseStyle));
        }
      }
      cursor = m.end;
    }

    if (cursor < body.length) {
      spans.add(TextSpan(text: body.substring(cursor), style: baseStyle));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final linkColor = BiliTheme.linkColorFor(theme.brightness);
    final baseStyle = BiliTheme.textStyle(
      fontSize: widget.fontSize,
      height: 1.5,
      color: theme.colorScheme.onSurface,
    );
    final spans = _buildSpans(context, baseStyle, linkColor);
    final textScaler = MediaQuery.textScalerOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final needsClamp = _computeNeedsClamp(
          message: widget.item.message,
          maxWidth: constraints.maxWidth,
          textScaler: textScaler,
          baseStyle: baseStyle,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: BiliMotion.resolveDuration(
                context,
                const Duration(milliseconds: 180),
              ),
              curve: BiliMotion.easeOutExpo,
              alignment: Alignment.topLeft,
              child: Text.rich(
                TextSpan(children: spans),
                maxLines: (!_expanded && needsClamp) ? 6 : null,
                overflow: (!_expanded && needsClamp)
                    ? TextOverflow.ellipsis
                    : TextOverflow.visible,
              ),
            ),
            if (needsClamp)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: BiliPressScale(
                  semanticLabel: _expanded ? '收起评论全文' : '展开评论全文',
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      _expanded ? '收起' : '展开',
                      style: BiliTheme.textStyle(
                        fontSize: 12,
                        color: linkColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CommentPicturesGrid extends StatelessWidget {
  final List<String> pictures;
  final double size;

  const _CommentPicturesGrid({
    required this.pictures,
    this.size = 84,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(pictures.length, (i) {
        final url = pictures[i];
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => BiliPhotoLightbox.show(context, pictures, i),
            child: BiliImage(
              url: url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              borderRadius: BorderRadius.circular(8),
              thumbType: BiliThumbType.smallThumb,
            ),
          ),
        );
      }),
    );
  }
}

class BiliPhotoLightbox extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;

  const BiliPhotoLightbox._({required this.urls, required this.initialIndex});

  static Future<void> show(
    BuildContext context,
    List<String> urls,
    int initialIndex,
  ) {
    if (urls.isEmpty) return Future.value();
    return showBiliDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) =>
          BiliPhotoLightbox._(urls: urls, initialIndex: initialIndex),
    );
  }

  @override
  State<BiliPhotoLightbox> createState() => _BiliPhotoLightboxState();
}

class _BiliPhotoLightboxState extends State<BiliPhotoLightbox> {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.urls.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (_index > 0) setState(() => _index--);
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (_index + 1 < widget.urls.length) setState(() => _index++);
        },
      },
      child: Focus(
        autofocus: true,
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: Stack(
            alignment: Alignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 920,
                  maxHeight: 720,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Semantics(
                    image: true,
                    label: '图片 ${_index + 1} / ${widget.urls.length}',
                    child: InteractiveViewer(
                      key: ValueKey(_index),
                      minScale: 0.8,
                      maxScale: 4.0,
                      child: BiliImage(
                        url: widget.urls[_index],
                        fit: BoxFit.contain,
                        thumbType: BiliThumbType.original,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton.filled(
                  tooltip: '关闭预览',
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              if (widget.urls.length > 1) ...[
                if (_index > 0)
                  Positioned(
                    left: 8,
                    child: IconButton.filled(
                      tooltip: '上一张',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                      ),
                      icon: const Icon(
                        Icons.chevron_left_rounded,
                        color: Colors.white,
                      ),
                      onPressed: () => setState(() => _index--),
                    ),
                  ),
                if (_index + 1 < widget.urls.length)
                  Positioned(
                    right: 8,
                    child: IconButton.filled(
                      tooltip: '下一张',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                      ),
                      icon: const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white,
                      ),
                      onPressed: () => setState(() => _index++),
                    ),
                  ),
                Positioned(
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '${_index + 1} / ${widget.urls.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Full working Sub-Replies (楼中楼) Dialog with Like, Dislike, Delete,
/// Reply Composer, real `_hasMore` pagination, and dedicated ScrollController.
class _SubRepliesDialog extends StatefulWidget {
  final CommentItem root;
  final Duration Function()? currentPosition;
  final int type;
  final int? focusedRpid;
  final int oid;
  final int ownerMid;
  final ValueChanged<Duration>? onSeekTimestamp;
  final Future<bool> Function() onRequireLogin;
  final ValueChanged<CommentItem> onRootUpdated;
  final VoidCallback onRootDeleted;

  const _SubRepliesDialog({
    required this.root,
    this.currentPosition,
    required this.type,
    this.focusedRpid,
    required this.oid,
    required this.ownerMid,
    this.onSeekTimestamp,
    required this.onRequireLogin,
    required this.onRootUpdated,
    required this.onRootDeleted,
  });

  @override
  State<_SubRepliesDialog> createState() => _SubRepliesDialogState();
}

class _SubRepliesDialogState extends State<_SubRepliesDialog> {
  final ScrollController _scrollCtrl = BiliScrollController();
  final TextEditingController _replyCtrl = TextEditingController();
  final FocusNode _replyFocus = FocusNode();
  final _highlightKey = GlobalKey();
  int? _focusedRpid;
  int _postSeq = 0;

  late CommentItem _root;
  final List<CommentItem> _items = [];
  final Set<int> _votingRpids = {};
  bool _loading = true;
  bool _hasMore = true;
  bool _posting = false;
  int _page = 1;
  int _loadSeq = 0;
  int _lastMid = 0;
  String? _error;
  CommentItem? _replyTarget;

  @override
  void initState() {
    super.initState();
    _root = widget.root;
    _focusedRpid = widget.focusedRpid;
    _lastMid = AppState.instance.currentMid;
    AppState.instance.authNotifier.addListener(_onAuthChanged);
    _scrollCtrl.addListener(_onScroll);
    _load(reset: true);
    _revealReply();
  }

  void _revealReply() {
    if (_focusedRpid == null || _focusedRpid == _root.rpid) return;
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      final box = _highlightKey.currentContext?.findRenderObject();
      if (box == null || !box.attached) return;
      _scrollCtrl.position.ensureVisible(
        box,
        duration: BiliMotion.resolveDuration(context, BiliMotion.panel),
        curve: BiliMotion.easeOutExpo,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  void dispose() {
    AppState.instance.authNotifier.removeListener(_onAuthChanged);
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _replyCtrl.dispose();
    _replyFocus.dispose();
    super.dispose();
  }

  void _onAuthChanged() {
    final nextMid = AppState.instance.currentMid;
    if (nextMid == _lastMid) return;
    _lastMid = nextMid;
    _postSeq++;
    _posting = false;
    _BiliCommentSectionState._emotePackagesCache = null;
    VideoApi.clearEmoteCache();
    _votingRpids.clear();
    if (!mounted) return;
    setState(() {});
    _load(reset: true);
  }

  void _onScroll() {
    if (_loading || !_hasMore || _error != null || !_scrollCtrl.hasClients) {
      return;
    }
    final pos = _scrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 160) {
      _load();
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (!reset && (_loading || !_hasMore)) return;
    final seq = ++_loadSeq;
    final targetPage = reset ? 1 : _page;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        final focus = _root.previewReplies
            .where((item) => item.rpid == _focusedRpid)
            .firstOrNull;
        if (focus != null) {
          _items.addAll(
            _root.previewReplies.where((r) => r.rpid == focus.parent),
          );
          _items.add(focus);
        }
        _page = 1;
        _hasMore = true;
      }
    });
    try {
      final list = await VideoApi.fetchSubReplies(
        type: widget.type,
        oid: widget.oid,
        rootRpid: _root.rpid,
        page: targetPage,
      );
      if (!mounted || seq != _loadSeq) return;
      final seen = _items.map((e) => e.rpid).toSet();
      final fresh = list.where((e) => e.rpid > 0 && seen.add(e.rpid)).toList();
      setState(() {
        _items.addAll(fresh);
        _page = targetPage + 1;
        _hasMore = list.length >= 20 && fresh.isNotEmpty;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e, '加载回复失败');
      });
    }
  }

  void _syncRoot() {
    if (!mounted) return;
    final updated = _root.copyWith(
      previewReplies: _items.isEmpty && (_loading || _error != null)
          ? _root.previewReplies
          : _items.take(3).toList(),
    );
    _root = updated;
    widget.onRootUpdated(updated);
  }

  Future<void> _toggleLike(CommentItem target, {required bool isRoot}) async {
    final rpid = target.rpid;
    if (_votingRpids.contains(rpid)) return;
    if (!await widget.onRequireLogin()) return;
    if (!mounted || _votingRpids.contains(rpid)) return;

    _votingRpids.add(rpid);
    final current = isRoot
        ? _root
        : _items.firstWhere((e) => e.rpid == rpid, orElse: () => target);
    final nextLiked = !current.liked;
    final prev = current;
    final updated = current.copyWith(
      liked: nextLiked,
      disliked: nextLiked ? false : current.disliked,
      likeCount: (current.likeCount + (nextLiked ? 1 : -1)).clamp(0, 999999999),
    );
    setState(() {
      if (isRoot) {
        _root = updated;
      } else {
        final idx = _items.indexWhere((e) => e.rpid == rpid);
        if (idx >= 0) _items[idx] = updated;
      }
    });
    _syncRoot();

    try {
      await VideoApi.likeComment(
        type: widget.type,
        oid: widget.oid,
        rpid: rpid,
        like: nextLiked,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (isRoot) {
          _root = prev;
        } else {
          final idx = _items.indexWhere((e) => e.rpid == rpid);
          if (idx >= 0) _items[idx] = prev;
        }
      });
      _syncRoot();
      _toast(FormatUtils.friendlyError(e, '点赞失败'), isError: true);
    } finally {
      _votingRpids.remove(rpid);
    }
  }

  Future<void> _toggleDislike(
    CommentItem target, {
    required bool isRoot,
  }) async {
    final rpid = target.rpid;
    if (_votingRpids.contains(rpid)) return;
    if (!await widget.onRequireLogin()) return;
    if (!mounted || _votingRpids.contains(rpid)) return;

    _votingRpids.add(rpid);
    final current = isRoot
        ? _root
        : _items.firstWhere((e) => e.rpid == rpid, orElse: () => target);
    final nextDisliked = !current.disliked;
    final prev = current;
    final updated = current.copyWith(
      disliked: nextDisliked,
      liked: nextDisliked ? false : current.liked,
      likeCount: (nextDisliked && current.liked)
          ? (current.likeCount - 1).clamp(0, 999999999)
          : current.likeCount,
    );
    setState(() {
      if (isRoot) {
        _root = updated;
      } else {
        final idx = _items.indexWhere((e) => e.rpid == rpid);
        if (idx >= 0) _items[idx] = updated;
      }
    });
    _syncRoot();

    try {
      await VideoApi.dislikeComment(
        type: widget.type,
        oid: widget.oid,
        rpid: rpid,
        dislike: nextDisliked,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (isRoot) {
          _root = prev;
        } else {
          final idx = _items.indexWhere((e) => e.rpid == rpid);
          if (idx >= 0) _items[idx] = prev;
        }
      });
      _syncRoot();
      _toast(FormatUtils.friendlyError(e, '操作失败'), isError: true);
    } finally {
      _votingRpids.remove(rpid);
    }
  }

  Future<void> _deleteItem(CommentItem target, {required bool isRoot}) async {
    final confirmed = await showBiliDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除评论'),
        content: const Text('确定要删除这条评论吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await VideoApi.deleteComment(
        type: widget.type,
        oid: widget.oid,
        rpid: target.rpid,
      );
      if (!mounted) return;
      if (isRoot) {
        widget.onRootDeleted();
        Navigator.pop(context);
      } else {
        setState(() {
          _items.removeWhere((e) => e.rpid == target.rpid);
          if (target.rpid == _replyTarget?.rpid) _replyTarget = null;
          if (target.rpid == _focusedRpid) _focusedRpid = null;
          _root = _root.copyWith(
            replyCount: (_root.replyCount - 1).clamp(0, 9999999),
          );
        });
        _syncRoot();
        _toast('已删除回复');
      }
    } catch (e) {
      if (!mounted) return;
      _toast(FormatUtils.friendlyError(e, '删除失败'), isError: true);
    }
  }

  Future<void> _postReply() async {
    final text = _replyCtrl.text.trim();
    final target = _replyTarget;
    if (text.isEmpty || _posting) return;
    if (!await widget.onRequireLogin()) return;
    if (!mounted ||
        _posting ||
        _replyTarget != target ||
        _replyCtrl.text.trim() != text) {
      return;
    }

    final seq = ++_postSeq;
    final message = target != null ? '回复 @${target.uname} :$text' : text;
    setState(() => _posting = true);
    try {
      final posted = await VideoApi.postComment(
        type: widget.type,
        oid: widget.oid,
        message: message,
        rootRpid: _root.rpid,
        parentRpid: target?.rpid ?? _root.rpid,
      );
      if (!mounted || seq != _postSeq) return;
      final sameDraft =
          _replyTarget == target && _replyCtrl.text.trim() == text;
      if (sameDraft) _replyCtrl.clear();
      setState(() {
        _posting = false;
        if (sameDraft) _replyTarget = null;
        if (posted != null) {
          _root = _root.withVisibleReply(
            posted,
            directParent: target,
            posted: true,
          );
          _focusedRpid = posted.rpid;
          _items.removeWhere(
            (r) => r.rpid == posted.rpid || r.rpid == target?.rpid,
          );
          _items.insertAll(0, [?target, posted]);
        }
      });
      if (posted == null) {
        _toast('回复已提交，稍后可刷新查看');
        await _load(reset: true);
        return;
      }
      _syncRoot();
      _revealReply();
      _toast('回复发布成功');
    } catch (e) {
      if (!mounted || seq != _postSeq) return;
      setState(() => _posting = false);
      _toast(FormatUtils.friendlyError(e, '回复发布失败'), isError: true);
    }
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    BiliToast.show(context, msg, isError: isError);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final linkColor = BiliTheme.linkColorFor(theme.brightness);
    final currentMid = AppState.instance.currentMid;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 540,
          maxHeight: (MediaQuery.sizeOf(context).height * 0.84).clamp(
            380.0,
            620.0,
          ),
        ),
        child: SizedBox(
          width: 540,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 10, 10),
                child: Row(
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '评论详情 (${_root.replyCount} 条回复)',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '关闭',
                      icon: const Icon(Icons.close_rounded, size: 19),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Scrollbar(
                  controller: _scrollCtrl,
                  child: SelectionArea(
                    child: ListView.separated(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.all(16),
                      itemCount: _items.length + 2,
                      separatorBuilder: (_, index) => index == _items.length
                          ? const SizedBox(height: 12)
                          : Divider(
                              height: index == 0 ? 24 : 18,
                              color: theme.dividerColor.withValues(alpha: 0.55),
                            ),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          final root = _BiliCommentCard(
                            item: _root,
                            ownerMid: widget.ownerMid,
                            currentUserMid: currentMid,
                            compact: false,
                            showSubReplies: false,
                            onSeekTimestamp: widget.onSeekTimestamp,
                            onLike: () => _toggleLike(_root, isRoot: true),
                            onDislike: () =>
                                _toggleDislike(_root, isRoot: true),
                            onReply: () {
                              setState(() => _replyTarget = null);
                              _replyFocus.requestFocus();
                            },
                            onDelete: () => _deleteItem(_root, isRoot: true),
                            onLikeSub: (_) {},
                            onDislikeSub: (_) {},
                            onReplySub: (_) {},
                            onDeleteSub: (_) {},
                            onOpenReplies: () {},
                          );
                          return _root.rpid == _focusedRpid
                              ? _CommentHighlight(child: root)
                              : root;
                        }
                        if (index <= _items.length) {
                          final reply = _items[index - 1];
                          final focused = _focusedRpid == reply.rpid;
                          return _SubReplyRow(
                            key: focused ? _highlightKey : ValueKey(reply.rpid),
                            highlighted: focused,
                            sub: reply,
                            ownerMid: widget.ownerMid,
                            currentUserMid: currentMid,
                            onSeekTimestamp: widget.onSeekTimestamp,
                            onLike: () => _toggleLike(reply, isRoot: false),
                            onDislike: () =>
                                _toggleDislike(reply, isRoot: false),
                            onReply: () {
                              setState(() => _replyTarget = reply);
                              _replyFocus.requestFocus();
                            },
                            onDelete: () => _deleteItem(reply, isRoot: false),
                          );
                        }
                        if (_loading) {
                          return _items.isEmpty
                              ? const BiliCommentSkeletonList(itemCount: 3)
                              : const Center(
                                  child: BiliTvLoadingIndicator(size: 26),
                                );
                        }
                        if (_error != null || _hasMore) {
                          return Center(
                            child: TextButton(
                              onPressed: _load,
                              child: Text(
                                _error != null ? '$_error · 点击重试' : '加载更多回复',
                              ),
                            ),
                          );
                        }
                        return Center(
                          child: Text(
                            _items.isEmpty ? '暂无更多回复' : '没有更多回复了',
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSize(
                      duration: BiliMotion.resolveDuration(
                        context,
                        const Duration(milliseconds: 160),
                      ),
                      curve: BiliMotion.easeOutExpo,
                      alignment: Alignment.topLeft,
                      child: _replyTarget == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(
                                bottom: 6,
                                left: 48,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: BiliTheme.biliBlue.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        '回复 @${_replyTarget!.uname}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: BiliTheme.textStyle(
                                          fontSize: 11.5,
                                          color: linkColor,
                                          fontWeight: FontWeight.w400,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () =>
                                            setState(() => _replyTarget = null),
                                        child: Icon(
                                          Icons.close_rounded,
                                          size: 13,
                                          color: linkColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                    Row(
                      children: [
                        ValueListenableBuilder<BiliUser?>(
                          valueListenable: AppState.instance.authNotifier,
                          builder: (context, user, _) {
                            if (user != null && user.face.isNotEmpty) {
                              return BiliAvatar(url: user.face, radius: 18);
                            }
                            return Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark
                                    ? const Color(0xFF2C2F35)
                                    : const Color(0xFFEAECEF),
                              ),
                              alignment: Alignment.center,
                              child: BiliTvMark(
                                size: 17,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Focus(
                            onKeyEvent: (_, event) {
                              if (event is KeyDownEvent &&
                                  (event.logicalKey ==
                                          LogicalKeyboardKey.enter ||
                                      event.logicalKey ==
                                          LogicalKeyboardKey.numpadEnter) &&
                                  HardwareKeyboard.instance.isControlPressed) {
                                _postReply();
                                return KeyEventResult.handled;
                              }
                              return KeyEventResult.ignored;
                            },
                            child: TextField(
                              controller: _replyCtrl,
                              focusNode: _replyFocus,
                              minLines: 1,
                              maxLines: 3,
                              decoration: InputDecoration(
                                hintText: _replyTarget != null
                                    ? '写下你的回复'
                                    : '回复 @${_root.uname}',
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (widget.currentPosition != null)
                          CommentTimeButton(
                            controller: _replyCtrl,
                            focus: _replyFocus,
                            currentPosition: widget.currentPosition!,
                          )
                        else
                          const SizedBox(width: 8),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _replyCtrl,
                          builder: (context, val, _) {
                            final canPost =
                                val.text.trim().isNotEmpty && !_posting;
                            return _BiliPublishButton(
                              label: _posting ? '发送中' : '发布',
                              enabled: canPost,
                              isDark: isDark,
                              minHeight: 36,
                              minWidth: 60,
                              onPressed: canPost ? _postReply : null,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// 1:1 OFFICIAL BILIBILI COMMENT MICRO-INTERACTIONS & EMOTE PICKER WIDGETS
// =============================================================================

/// Official `bilibili.com` sort tab (`最热` / `最新`) with bold dark/light active
/// text and crisp `#00AEEC` hover highlight.
class _CommentSortTab extends StatefulWidget {
  final String label;
  final bool selected;
  final Color activeColor;
  final Color mutedColor;
  final VoidCallback onTap;

  const _CommentSortTab({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.mutedColor,
    required this.onTap,
  });

  @override
  State<_CommentSortTab> createState() => _CommentSortTabState();
}

class _CommentSortTabState extends State<_CommentSortTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final color = _hovered
        ? BiliTheme.biliBlue
        : (widget.selected ? widget.activeColor : widget.mutedColor);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w400,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

/// Hoverable composer toolbar button hosting custom Bilibili vector icons.
class _ComposerToolbarBtn extends StatefulWidget {
  final String tooltip;
  final bool active;
  final Color activeColor;
  final Color mutedColor;
  final Widget Function(Color color) iconBuilder;
  final VoidCallback onTap;

  const _ComposerToolbarBtn({
    super.key,
    required this.tooltip,
    required this.active,
    required this.activeColor,
    required this.mutedColor,
    required this.iconBuilder,
    required this.onTap,
  });

  @override
  State<_ComposerToolbarBtn> createState() => _ComposerToolbarBtnState();
}

class _ComposerToolbarBtnState extends State<_ComposerToolbarBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.active
        ? widget.activeColor
        : (_hovered ? BiliTheme.biliBlue : widget.mutedColor);
    final bg = widget.active
        ? widget.activeColor.withValues(alpha: 0.12)
        : (_hovered
            ? BiliTheme.biliBlue.withValues(alpha: 0.08)
            : Colors.transparent);

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 28,
            height: 26,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: widget.iconBuilder(color),
          ),
        ),
      ),
    );
  }
}

/// Official Bilibili Blue `发布` button (`#00AEEC` active, `#008AC5` hover,
/// `#7FD6F5` faded disabled state when empty or posting, crisp `6px` radius).
class _BiliPublishButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final bool isDark;
  final double minWidth;
  final double minHeight;
  final VoidCallback? onPressed;

  const _BiliPublishButton({
    required this.label,
    required this.enabled,
    required this.isDark,
    this.minWidth = 56,
    this.minHeight = 28,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final disabledBg =
        isDark ? _kPublishDisabledBlue.withValues(alpha: 0.45) : _kPublishDisabledBlue;
    return BiliPressScale(
      enabled: enabled,
      child: FilledButton(
        onPressed: onPressed,
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(minWidth, minHeight)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 13),
          ),
          elevation: const WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return disabledBg;
            if (states.contains(WidgetState.hovered)) {
              return BiliTheme.biliBlueHover;
            }
            return BiliTheme.biliBlue;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return isDark ? Colors.white70 : Colors.white;
            }
            return Colors.white;
          }),
          textStyle: WidgetStatePropertyAll(
            BiliTheme.textStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        child: Tooltip(message: 'Ctrl+Enter 发送', child: Text(label)),
      ),
    );
  }
}

/// Clickable `32x32` image-backed sticker tile inside the Bilibili Emoji Panel.
class _EmoteStickerTile extends StatefulWidget {
  final BiliEmoteItem emote;
  final String tooltip;
  final bool isDark;
  final VoidCallback onTap;

  const _EmoteStickerTile({
    required this.emote,
    required this.tooltip,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_EmoteStickerTile> createState() => _EmoteStickerTileState();
}

class _EmoteStickerTileState extends State<_EmoteStickerTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final hoverBg = widget.isDark ? BiliTheme.darkFill : BiliTheme.lightFill;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: BiliMotion.resolveDuration(
              context,
              const Duration(milliseconds: 120),
            ),
            curve: BiliMotion.easeOutExpo,
            decoration: BoxDecoration(
              color: _hovered ? hoverBg : Colors.transparent,
              borderRadius: BorderRadius.circular(BiliTheme.rSm),
            ),
            alignment: Alignment.center,
            child: widget.emote.url.isNotEmpty
                ? BiliImage(
                    url: widget.emote.url,
                    width: 32,
                    height: 32,
                    fit: BoxFit.contain,
                    thumbType: BiliThumbType.micro,
                  )
                : Text(
                    widget.tooltip,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Hoverable kaomoji / fallback text emote chip inside the Emoji Panel.
class _EmoteTextChip extends StatefulWidget {
  final String label;
  final bool isDark;
  final VoidCallback onTap;

  const _EmoteTextChip({
    required this.label,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_EmoteTextChip> createState() => _EmoteTextChipState();
}

class _EmoteTextChipState extends State<_EmoteTextChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseBg = widget.isDark ? BiliTheme.darkFill : BiliTheme.lightFill;
    final hoverBg = BiliTheme.biliBlue.withValues(alpha: 0.14);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: _hovered ? hoverBg : baseBg,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12,
              color: _hovered
                  ? BiliTheme.biliBlue
                  : theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom category tab inside the Bilibili Emoji Popover (`20x20` micro icon + tooltip).
class _EmotePackageTab extends StatefulWidget {
  final BiliEmotePackage pkg;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _EmotePackageTab({
    required this.pkg,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_EmotePackageTab> createState() => _EmotePackageTabState();
}

class _EmotePackageTabState extends State<_EmotePackageTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = widget.selected
        ? theme.colorScheme.surface
        : (_hovered
            ? (widget.isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.04))
            : Colors.transparent);
    final labelColor = widget.selected
        ? theme.colorScheme.onSurface
        : (_hovered
            ? BiliTheme.biliBlue
            : theme.colorScheme.onSurfaceVariant);

    return Tooltip(
      message: widget.pkg.name,
      waitDuration: const Duration(milliseconds: 400),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            color: bg,
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.pkg.iconUrl.isNotEmpty) ...[
                  BiliImage(
                    url: widget.pkg.iconUrl,
                    width: 20,
                    height: 20,
                    fit: BoxFit.contain,
                    thumbType: BiliThumbType.micro,
                  ),
                  const SizedBox(width: 4),
                ] else if (widget.pkg.name.contains('小黄脸')) ...[
                  BiliEmojiVectorIcon(color: labelColor, size: 15),
                  const SizedBox(width: 4),
                ] else if (widget.pkg.name.contains('小电视')) ...[
                  BiliTvMark(size: 14, color: labelColor),
                  const SizedBox(width: 4),
                ],
                Text(
                  widget.pkg.name,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w400,
                    color: labelColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Snappy 240ms `BiliMotion.popOut` comment like button (`1.0 -> 1.24 -> 1.0`)
/// + 5 pink micro-sparks on `liked: false -> true`, isolated in [RepaintBoundary],
/// with crisp `#00AEEC` desktop hover and full reduced-motion support.
class _AnimatedCommentLikeButton extends StatefulWidget {
  final bool liked;
  final int likeCount;
  final Color activeColor;
  final Color mutedColor;
  final Color hoverColor;
  final VoidCallback onTap;

  const _AnimatedCommentLikeButton({
    required this.liked,
    required this.likeCount,
    required this.activeColor,
    required this.mutedColor,
    required this.hoverColor,
    required this.onTap,
  });

  @override
  State<_AnimatedCommentLikeButton> createState() =>
      _AnimatedCommentLikeButtonState();
}

class _AnimatedCommentLikeButtonState extends State<_AnimatedCommentLikeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
  }

  @override
  void didUpdateWidget(covariant _AnimatedCommentLikeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.liked && widget.liked && mounted) {
      if (!BiliMotion.reduceMotion(context)) {
        _ctrl.forward(from: 0);
      }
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
    final color = widget.liked
        ? widget.activeColor
        : (_hovered ? widget.hoverColor : widget.mutedColor);

    return BiliPressScale(
      semanticLabel: widget.likeCount > 0
          ? '点赞，${FormatUtils.formatCount(widget.likeCount)}'
          : '点赞',
      onTap: widget.onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _ctrl,
                  builder: (context, child) {
                    final animating = _ctrl.isAnimating && !reduce;
                    double scale = 1.0;
                    if (animating) {
                      final t = _ctrl.value;
                      if (t < 0.45) {
                        final p =
                            BiliMotion.popOut.transform((t / 0.45).clamp(0.0, 1.0));
                        scale = 1.0 + 0.24 * p;
                      } else {
                        final p = BiliMotion.easeOut
                            .transform(((t - 0.45) / 0.55).clamp(0.0, 1.0));
                        scale = 1.24 - 0.24 * p;
                      }
                    }
                    return SizedBox(
                      width: 14,
                      height: 14,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          if (animating)
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _CommentLikeSparksPainter(
                                  progress: _ctrl.value,
                                  color: BiliTheme.biliPink,
                                ),
                              ),
                            ),
                          Transform.scale(
                            scale: scale,
                            child: child,
                          ),
                        ],
                      ),
                    );
                  },
                  child: BiliLikeVectorIcon(
                    active: widget.liked,
                    color: color,
                    size: 13.5,
                  ),
                ),
              ),
              if (widget.likeCount > 0) ...[
                const SizedBox(width: 4),
                Text(
                  FormatUtils.formatCount(widget.likeCount),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: color,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Paints 5 tiny pink micro-sparks radiating outward when liking a comment.
class _CommentLikeSparksPainter extends CustomPainter {
  final double progress;
  final Color color;

  const _CommentLikeSparksPainter({
    required this.progress,
    required this.color,
  });

  static const List<double> _angles = [
    -2.55,
    -1.95,
    -1.30,
    -0.62,
    0.18,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.clamp(0.0, 1.0);
    if (t <= 0.01 || t >= 0.99) return;
    final eased = BiliMotion.easeOut.transform(t);
    final alpha = t < 0.22
        ? (t / 0.22)
        : (1.0 - ((t - 0.22) / 0.78)).clamp(0.0, 1.0);
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = color.withValues(alpha: alpha * 0.92)
      ..style = PaintingStyle.fill;

    for (int i = 0; i < _angles.length; i++) {
      final a = _angles[i];
      final dist = 5.5 + eased * (i.isEven ? 7.5 : 6.0);
      final r = (1.75 - eased * 1.15).clamp(0.5, 2.0);
      final pos = Offset(
        center.dx + math.cos(a) * dist,
        center.dy + math.sin(a) * dist,
      );
      canvas.drawCircle(pos, r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CommentLikeSparksPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _HoverDislikeButton extends StatefulWidget {
  final bool disliked;
  final Color activeColor;
  final Color mutedColor;
  final Color hoverColor;
  final VoidCallback onTap;

  const _HoverDislikeButton({
    required this.disliked,
    required this.activeColor,
    required this.mutedColor,
    required this.hoverColor,
    required this.onTap,
  });

  @override
  State<_HoverDislikeButton> createState() => _HoverDislikeButtonState();
}

class _HoverDislikeButtonState extends State<_HoverDislikeButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.disliked
        ? widget.activeColor
        : (_hovered ? widget.hoverColor : widget.mutedColor);
    return BiliPressScale(
      semanticLabel: '点踩',
      onTap: widget.onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: BiliDislikeVectorIcon(
            active: widget.disliked,
            color: color,
            size: 13.5,
          ),
        ),
      ),
    );
  }
}

class _HoverFooterTextButton extends StatefulWidget {
  final String label;
  final Color idleColor;
  final Color hoverColor;
  final VoidCallback onTap;

  const _HoverFooterTextButton({
    required this.label,
    required this.idleColor,
    required this.hoverColor,
    required this.onTap,
  });

  @override
  State<_HoverFooterTextButton> createState() => _HoverFooterTextButtonState();
}

class _HoverFooterTextButtonState extends State<_HoverFooterTextButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12.5,
              color: _hovered ? widget.hoverColor : widget.idleColor,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
