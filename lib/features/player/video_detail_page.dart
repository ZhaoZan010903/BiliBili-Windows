import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/search_api.dart';
import '../../core/api/user_api.dart';
import '../../core/api/video_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/user_models.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_badges.dart';
import '../../widgets/bili_icons.dart';
import '../auth/qr_login_dialog.dart';
import '../search/search_page.dart';
import 'bili_video_player.dart';
import 'danmaku_overlay.dart';

class VideoDetailPage extends StatefulWidget {
  final String bvid;
  final int? initialAid;
  final int? initialCid;
  final String? initialTitle;
  final String? initialCover;

  const VideoDetailPage({
    super.key,
    required this.bvid,
    this.initialAid,
    this.initialCid,
    this.initialTitle,
    this.initialCover,
  });

  @override
  State<VideoDetailPage> createState() => _VideoDetailPageState();
}

class _VideoDetailPageState extends State<VideoDetailPage>
    with SingleTickerProviderStateMixin {
  final GlobalKey<BiliVideoPlayerState> _playerKey = GlobalKey();
  final DanmakuController _danmakuController = DanmakuController();
  final TextEditingController _danmakuInput = TextEditingController();
  final TextEditingController _commentInput = TextEditingController();
  late final TabController _sideTabController;

  late String _bvid;
  int _activeCid = 0;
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
  VideoShotData? _videoShot;
  PlayerV2Info _playerV2 = const PlayerV2Info();
  String _onlineTotal = '';

  // Danmaku send style (authentic Bilibili Web/Mobile picker)
  int _dmSendMode = 1; // 1=scroll, 5=top, 4=bottom
  int _dmSendFontSize = 25; // 18=small, 25=standard
  int _dmSendColor = 0xFFFFFF;

  // Interactions
  bool _liked = false;
  int _coins = 0;
  bool _favored = false;
  bool _following = false;
  int _likeDelta = 0;
  int _coinDelta = 0;
  bool _descExpanded = false;
  bool _isWidescreen = false;
  bool _isWebFullscreen = false;
  bool _isFullscreen = false;

  // Comments & @ mention picker
  final List<CommentItem> _comments = [];
  int _commentMode = 3;
  int _commentTotal = 0;
  int _commentNext = 0;
  String _commentOffset = '';
  bool _commentsEnd = false;
  bool _loadingComments = false;

  bool _showAtPicker = false;
  String _atQuery = '';
  List<BiliRelationUser> _atCandidates = [];
  List<BiliRelationUser> _cachedFollowings = [];
  Timer? _atSearchDebounce;

  int _lastHeartbeatSec = 0;

  @override
  void initState() {
    super.initState();
    _bvid = widget.bvid;
    _activeCid = widget.initialCid ?? 0;
    _currentQn = AppState.instance.defaultQuality;
    _selectedCodec = AppState.instance.preferredCodec;
    _sideTabController = TabController(length: 2, vsync: this);
    _commentInput.addListener(_onCommentTextChanged);
    _loadVideo(_bvid, preferredCid: _activeCid);
    _preloadFollowingsForMention();
  }

  @override
  void dispose() {
    _atSearchDebounce?.cancel();
    _commentInput.removeListener(_onCommentTextChanged);
    _sideTabController.dispose();
    _danmakuController.dispose();
    _danmakuInput.dispose();
    _commentInput.dispose();
    super.dispose();
  }

  Future<void> _preloadFollowingsForMention() async {
    final me = AppState.instance.currentUser;
    if (me == null) return;
    try {
      final list = await UserApi.fetchFollowings(mid: me.mid, pageSize: 50);
      if (mounted) {
        _cachedFollowings = list;
      }
    } catch (_) {}
  }

  void _onCommentTextChanged() {
    final text = _commentInput.text;
    final sel = _commentInput.selection.baseOffset;
    if (sel < 0 || sel > text.length) {
      if (_showAtPicker) setState(() => _showAtPicker = false);
      return;
    }
    final beforeCursor = text.substring(0, sel);
    final match = RegExp(r'@([^\s@]{0,20})$').firstMatch(beforeCursor);
    if (match == null) {
      if (_showAtPicker) setState(() => _showAtPicker = false);
      return;
    }
    final q = match.group(1) ?? '';
    _updateAtCandidates(q);
  }

  void _updateAtCandidates(String query) {
    final pool = <int, BiliRelationUser>{};
    if (_detail != null && _detail!.ownerMid > 0) {
      pool[_detail!.ownerMid] = BiliRelationUser(
        mid: _detail!.ownerMid,
        uname: _detail!.ownerName,
        face: _detail!.ownerFace,
        sign: '本视频 UP 主',
      );
    }
    for (final u in _cachedFollowings) {
      pool.putIfAbsent(u.mid, () => u);
    }
    for (final c in _comments) {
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

    final lower = query.toLowerCase();
    final filtered = pool.values
        .where((u) => lower.isEmpty || u.uname.toLowerCase().contains(lower))
        .take(12)
        .toList();

    setState(() {
      _atQuery = query;
      _showAtPicker = true;
      _atCandidates = filtered;
    });

    if (query.isNotEmpty) {
      _atSearchDebounce?.cancel();
      _atSearchDebounce = Timer(const Duration(milliseconds: 300), () async {
        try {
          final remote = await SearchApi.searchUsers(keyword: query);
          if (!mounted || !_showAtPicker || _atQuery != query) return;
          final merged = <int, BiliRelationUser>{
            for (final u in filtered) u.mid: u,
            for (final u in remote.take(8)) u.mid: u,
          };
          setState(() => _atCandidates = merged.values.take(12).toList());
        } catch (_) {}
      });
    }
  }

  void _insertMention(BiliRelationUser user) {
    final text = _commentInput.text;
    final sel = _commentInput.selection.baseOffset.clamp(0, text.length);
    final before = text.substring(0, sel);
    final after = text.substring(sel);
    final replacedBefore = before.replaceFirst(
      RegExp(r'@[^\s@]{0,20}$'),
      '@${user.uname} ',
    );
    final nextText = '$replacedBefore$after';
    _commentInput.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: replacedBefore.length),
    );
    setState(() => _showAtPicker = false);
  }

  void _triggerAtButton() {
    final text = _commentInput.text;
    final sel = _commentInput.selection.baseOffset;
    final insertAt = (sel >= 0 && sel <= text.length) ? sel : text.length;
    final nextText =
        '${text.substring(0, insertAt)}@${text.substring(insertAt)}';
    _commentInput.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: insertAt + 1),
    );
  }

  Future<void> _loadVideo(String bvid, {int? preferredCid}) async {
    setState(() {
      _bvid = bvid;
      _loadingDetail = true;
      _detailError = null;
      _loadingStream = true;
      _streamError = null;
      _danmakus = const [];
      _videoShot = null;
      _playerV2 = const PlayerV2Info();
      _onlineTotal = '';
      _comments.clear();
      _commentNext = 0;
      _commentsEnd = false;
      _likeDelta = 0;
      _coinDelta = 0;
      _lastHeartbeatSec = 0;
    });

    try {
      final detail = await VideoApi.fetchVideoDetail(
        bvid: bvid.isNotEmpty ? bvid : null,
        aid: bvid.isEmpty ? widget.initialAid : null,
      );
      if (!mounted) return;
      final cid = (preferredCid != null && preferredCid > 0)
          ? preferredCid
          : detail.cid;

      setState(() {
        _bvid = detail.bvid;
        _detail = detail;
        _activeCid = cid;
        _loadingDetail = false;
      });

      await Future.wait([
        _loadStream(detail.bvid, cid, _currentQn),
        _loadDanmaku(cid),
        _loadPlayerExtras(detail.bvid, cid),
        _loadRelationStatus(detail),
        _loadComments(reset: true),
      ]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        _loadingStream = false;
        _detailError = e.toString();
      });
    }
  }

  Future<void> _loadStream(String bvid, int cid, int qn) async {
    setState(() {
      _loadingStream = true;
      _streamError = null;
    });
    try {
      final info = await VideoApi.fetchPlayUrl(bvid: bvid, cid: cid, qn: qn);
      if (!mounted) return;
      _applySelectedStreams(info, qn);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingStream = false;
        _streamError = '获取视频流失败：$e';
      });
    }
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

  Future<void> _loadPlayerExtras(String bvid, int cid) async {
    await Future.wait([
      VideoApi.fetchVideoShot(bvid: bvid, cid: cid).then((shot) {
        if (mounted && _bvid == bvid && _activeCid == cid) {
          setState(() => _videoShot = shot);
        }
      }),
      VideoApi.fetchPlayerV2(bvid: bvid, cid: cid).then((v2) {
        if (mounted && _bvid == bvid && _activeCid == cid) {
          setState(() => _playerV2 = v2);
        }
      }),
      VideoApi.fetchOnlineTotal(bvid: bvid, cid: cid).then((online) {
        if (mounted && _bvid == bvid && _activeCid == cid) {
          setState(() => _onlineTotal = online);
        }
      }),
    ]);
  }

  Future<void> _loadDanmaku(int cid) async {
    final list = await VideoApi.fetchDanmakuXml(cid);
    if (mounted) setState(() => _danmakus = list);
  }

  Future<void> _loadRelationStatus(VideoDetail detail) async {
    final rel = await VideoApi.fetchVideoRelationStatus(
      bvid: detail.bvid,
      aid: detail.aid,
      ownerMid: detail.ownerMid,
    );
    if (mounted) {
      setState(() {
        _liked = rel.liked;
        _coins = rel.coins;
        _favored = rel.favored;
        _following = rel.following;
      });
    }
  }

  Future<void> _loadComments({bool reset = false}) async {
    final detail = _detail;
    if (detail == null || _loadingComments) return;
    if (!reset && _commentsEnd) return;

    setState(() {
      _loadingComments = true;
      if (reset) {
        _comments.clear();
        _commentNext = 0;
        _commentOffset = '';
        _commentsEnd = false;
      }
    });

    try {
      final res = await VideoApi.fetchComments(
        oid: detail.aid,
        mode: _commentMode,
        next: _commentNext,
        offset: _commentOffset,
      );
      if (!mounted) return;
      final existingIds = _comments.map((e) => e.rpid).toSet();
      final fresh =
          res.replies.where((e) => !existingIds.contains(e.rpid)).toList();
      setState(() {
        _comments.addAll(fresh);
        _commentTotal = res.total;
        _commentNext = res.nextPage;
        _commentOffset = res.nextOffset;
        _commentsEnd = res.isEnd;
        _loadingComments = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingComments = false);
    }
  }

  Future<bool> _ensureLogin() async {
    if (AppState.instance.isLoggedIn) return true;
    final ok = await QrLoginDialog.show(context);
    return ok == true;
  }

  Future<void> _onToggleLike() async {
    if (!await _ensureLogin() || _detail == null) return;
    final next = !_liked;
    try {
      await VideoApi.toggleLike(bvid: _detail!.bvid, like: next);
      if (!mounted) return;
      setState(() {
        _liked = next;
        _likeDelta += next ? 1 : -1;
      });
    } catch (e) {
      _toast('操作失败：$e');
    }
  }

  /// Authentic Bilibili hold-to-triple action (Like + Coin + Default Favorite).
  Future<void> _onTripleTriggered() async {
    if (!await _ensureLogin() || _detail == null) return;
    final detail = _detail!;
    final me = AppState.instance.currentUser;
    try {
      if (!_liked) {
        await VideoApi.toggleLike(bvid: detail.bvid, like: true);
      }
      if (_coins == 0) {
        await VideoApi.addCoin(bvid: detail.bvid, multiply: 2, alsoLike: true);
      }
      if (!_favored && me != null) {
        final folders = await VideoApi.fetchFavFoldersForVideo(
          mid: me.mid,
          aid: detail.aid,
        );
        if (folders.isNotEmpty) {
          await VideoApi.dealFavorite(
            aid: detail.aid,
            addFolderIds: [folders.first.id],
          );
        }
      }
      if (!mounted) return;
      setState(() {
        if (!_liked) {
          _liked = true;
          _likeDelta += 1;
        }
        if (_coins == 0) {
          _coins = 2;
          _coinDelta += 2;
        }
        _favored = true;
      });
      _toast('一键三连成功！感谢支持 UP 主');
    } catch (e) {
      _toast('三连部分操作受限：$e');
    }
  }

  Future<void> _onCoinDialog() async {
    if (!await _ensureLogin() || _detail == null || !mounted) return;
    if (_coins >= 2) {
      _toast('该视频已投满 2 枚硬币');
      return;
    }
    int count = 1;
    bool alsoLike = true;
    final confirmed = await showDialog<bool>(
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

    if (confirmed != true) return;
    try {
      await VideoApi.addCoin(
        bvid: _detail!.bvid,
        multiply: count,
        alsoLike: alsoLike,
      );
      if (!mounted) return;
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
      _toast('投币失败：$e');
    }
  }

  Future<void> _onFavoriteDialog() async {
    if (!await _ensureLogin() || _detail == null) return;
    final user = AppState.instance.currentUser;
    if (user == null) return;

    try {
      final folders = await VideoApi.fetchFavFoldersForVideo(
        mid: user.mid,
        aid: _detail!.aid,
      );
      if (!mounted) return;
      final selected = folders.where((f) => f.favState).map((f) => f.id).toSet();
      final initial = Set<int>.from(selected);

      final saved = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setLocal) => AlertDialog(
            title: const Text('添加到收藏夹'),
            content: SizedBox(
              width: 340,
              child: folders.isEmpty
                  ? const Text('暂无可用收藏夹')
                  : ListView.builder(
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

      if (saved != true) return;
      final addIds = selected.difference(initial).toList();
      final delIds = initial.difference(selected).toList();
      if (addIds.isNotEmpty || delIds.isNotEmpty) {
        await VideoApi.dealFavorite(
          aid: _detail!.aid,
          addFolderIds: addIds,
          delFolderIds: delIds,
        );
        if (mounted) {
          setState(() => _favored = selected.isNotEmpty);
          _toast('收藏夹已更新');
        }
      }
    } catch (e) {
      _toast('获取收藏夹失败：$e');
    }
  }

  Future<void> _onToggleFollow() async {
    if (!await _ensureLogin() || _detail == null) return;
    final next = !_following;
    try {
      await VideoApi.modifyFollow(fid: _detail!.ownerMid, follow: next);
      if (mounted) {
        setState(() => _following = next);
        _toast(next ? '已关注 ${_detail!.ownerName}' : '已取消关注');
      }
    } catch (e) {
      _toast('操作失败：$e');
    }
  }

  Future<void> _onSendDanmaku() async {
    final text = _danmakuInput.text.trim();
    if (text.isEmpty || _detail == null) return;
    if (!await _ensureLogin()) return;

    final pos = _playerKey.currentState?.currentPosition ?? Duration.zero;
    try {
      await VideoApi.sendDanmaku(
        oid: _activeCid,
        bvid: _detail!.bvid,
        msg: text,
        progressMs: pos.inMilliseconds,
        mode: _dmSendMode,
        color: _dmSendColor,
        fontsize: _dmSendFontSize,
      );
      _danmakuInput.clear();
      _danmakuController.addInstantDanmaku(
        DanmakuItem(
          timeSec: pos.inMilliseconds / 1000.0,
          mode: _dmSendMode,
          fontSize: _dmSendFontSize.toDouble(),
          color: 0xFF000000 | (_dmSendColor & 0xFFFFFF),
          text: text,
          isSelf: true,
        ),
      );
      _toast('弹幕发送成功');
    } catch (e) {
      _toast('发送弹幕失败：$e');
    }
  }

  Future<void> _onPostComment() async {
    final text = _commentInput.text.trim();
    if (text.isEmpty || _detail == null) return;
    if (!await _ensureLogin()) return;

    try {
      await VideoApi.postComment(oid: _detail!.aid, message: text);
      _commentInput.clear();
      setState(() => _showAtPicker = false);
      _toast('评论发布成功');
      await _loadComments(reset: true);
    } catch (e) {
      _toast('评论失败：$e');
    }
  }

  void _onPositionTick(Duration pos) {
    final detail = _detail;
    if (detail == null) return;
    final sec = pos.inSeconds;
    if (sec - _lastHeartbeatSec >= 15) {
      _lastHeartbeatSec = sec;
      VideoApi.reportHeartbeat(
        aid: detail.aid,
        cid: _activeCid,
        playedTimeSec: sec,
      );
    }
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

  bool get _hasNextEpisode {
    final detail = _detail;
    if (detail == null) return false;
    if (detail.pages.length > 1) {
      final idx = detail.pages.indexWhere((p) => p.cid == _activeCid);
      if (idx >= 0 && idx + 1 < detail.pages.length) return true;
    }
    final season = detail.ugcSeason;
    if (season != null && season.episodes.length > 1) {
      final idx = season.episodes.indexWhere((e) => e.bvid == _bvid);
      if (idx >= 0 && idx + 1 < season.episodes.length) return true;
    }
    return false;
  }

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
        _loadVideo(ep.bvid, preferredCid: ep.cid);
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
        _loadVideo(ep.bvid, preferredCid: ep.cid);
      }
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
    setState(() {
      _activeCid = page.cid;
      _videoShot = null;
      _playerV2 = const PlayerV2Info();
      _danmakus = const [];
    });
    _loadStream(_bvid, page.cid, _currentQn);
    _loadDanmaku(page.cid);
    _loadPlayerExtras(_bvid, page.cid);
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = _detail;

    if (_isFullscreen || _isWebFullscreen) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: _buildPlayer(),
      );
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          detail?.title ?? widget.initialTitle ?? _bvid,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: '复制视频链接',
            icon: const Icon(Icons.link_rounded, size: 20),
            onPressed: () {
              Clipboard.setData(
                ClipboardData(text: 'https://www.bilibili.com/video/$_bvid'),
              );
              _toast('已复制视频链接');
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loadingDetail && detail == null
          ? const Center(child: BiliTvLoadingIndicator(size: 46, label: '正在加载视频详情...'))
          : _detailError != null && detail == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('视频信息加载失败：$_detailError'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => _loadVideo(_bvid),
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 980;
                    if (!isWide) {
                      return ListView(
                        children: [
                          AspectRatio(
                            aspectRatio: 16 / 9,
                            child: _buildPlayer(),
                          ),
                          _buildDanmakuSendBar(theme),
                          if (detail != null) _buildVideoMetaSection(theme, detail),
                          SizedBox(
                            height: 540,
                            child: _buildSidePanel(theme, detail),
                          ),
                        ],
                      );
                    }
                    // Official Bilibili Web Widescreen Theater Mode (T)
                    if (_isWidescreen) {
                      final maxStageHeight =
                          (constraints.maxHeight * 0.72).clamp(360.0, 680.0);
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: maxStageHeight,
                              ),
                              child: AspectRatio(
                                aspectRatio: 16 / 9,
                                child: _buildPlayer(),
                              ),
                            ),
                          ),
                          _buildDanmakuSendBar(theme),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 7,
                                child: detail != null
                                    ? _buildVideoMetaSection(theme, detail)
                                    : const SizedBox.shrink(),
                              ),
                              const SizedBox(width: 20),
                              SizedBox(
                                width: 400,
                                height: 640,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: theme.dividerColor,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: _buildSidePanel(theme, detail),
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 7,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(20, 12, 16, 28),
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: AspectRatio(
                                  aspectRatio: 16 / 9,
                                  child: _buildPlayer(),
                                ),
                              ),
                              _buildDanmakuSendBar(theme),
                              if (detail != null)
                                _buildVideoMetaSection(theme, detail),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 400,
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
                      ],
                    );
                  },
                ),
    );
  }

  Widget _buildPlayer() {
    final resumeMs = _playerV2.lastPlayCid == _activeCid
        ? _playerV2.lastPlayTimeMs
        : 0;
    return BiliVideoPlayer(
      key: _playerKey,
      mediaKey: '$_bvid-$_activeCid',
      title: _detail?.title ?? widget.initialTitle ?? _bvid,
      videoUrl: _videoUrl,
      videoBackupUrls: _activeVideoStream?.backupUrls ?? const [],
      audioUrl: _audioUrl,
      audioBackupUrls: _activeAudioStream?.backupUrls ?? const [],
      loadingStream: _loadingStream,
      streamError: _streamError,
      qualities: _playInfo?.qualities ?? const [],
      currentQuality: _currentQn,
      onQualityChanged: (qn) {
        setState(() => _currentQn = qn);
        _loadStream(_bvid, _activeCid, qn);
      },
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
      shareUrl: 'https://www.bilibili.com/video/$_bvid',
      hasPrevEpisode: _hasPrevEpisode,
      hasNextEpisode: _hasNextEpisode,
      onPrevEpisode: _goPrevEpisode,
      onNextEpisode: _goNextEpisode,
      onPositionTick: _onPositionTick,
      onVideoCompleted: _onVideoCompleted,
      isWidescreen: _isWidescreen,
      onToggleWidescreen: (w) => setState(() => _isWidescreen = w),
      isWebFullscreen: _isWebFullscreen,
      onToggleWebFullscreen: (wf) => setState(() => _isWebFullscreen = wf),
      isFullscreen: _isFullscreen,
      onToggleFullscreen: (fs) => setState(() => _isFullscreen = fs),
    );
  }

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

  Future<void> _showDanmakuStyleDialog() async {
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('弹幕发送样式', style: TextStyle(fontSize: 16)),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('弹幕模式', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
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
                const Text('字号', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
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
                const Text('弹幕颜色', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _biliDmColors.map((hex) {
                    final selected = _dmSendColor == hex;
                    return GestureDetector(
                      onTap: () {
                        setState(() => _dmSendColor = hex);
                        setLocal(() {});
                      },
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Color(0xFF000000 | hex),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? BiliTheme.biliPink
                                : Colors.grey.withValues(alpha: 0.45),
                            width: selected ? 2.5 : 1,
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

  Widget _buildDanmakuSendBar(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final statusText = _onlineTotal.isNotEmpty
        ? '$_onlineTotal 人正在看 · 已装填 ${_danmakus.length} 条弹幕'
        : '已装填 ${_danmakus.length} 条弹幕';
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Text(
            statusText,
            style: TextStyle(
              fontSize: 12.5,
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 12),
          // Authentic Bilibili 'A' Danmaku Style Picker Trigger
          Tooltip(
            message: '弹幕样式（模式 / 字号 / 颜色）',
            child: InkWell(
              onTap: _showDanmakuStyleDialog,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _dmSendColor == 0xFFFFFF
                        ? theme.dividerColor
                        : Color(0xFF000000 | _dmSendColor),
                  ),
                ),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'A',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        height: 1.0,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      width: 14,
                      height: 3,
                      decoration: BoxDecoration(
                        color: _dmSendColor == 0xFFFFFF
                            ? BiliTheme.biliPink
                            : Color(0xFF000000 | _dmSendColor),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 34,
              child: TextField(
                controller: _danmakuInput,
                onSubmitted: (_) => _onSendDanmaku(),
                decoration: const InputDecoration(
                  hintText: '发个友善的弹幕见证当下...',
                  contentPadding: EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          BiliPressScale(
            onTap: _onSendDanmaku,
            child: FilledButton(
              onPressed: _onSendDanmaku,
              style: FilledButton.styleFrom(
                backgroundColor: BiliTheme.biliBlue,
                foregroundColor: Colors.white,
                minimumSize: const Size(64, 34),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: const Text('发送'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoMetaSection(ThemeData theme, VideoDetail detail) {
    final primary = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            detail.title,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _metaItem(
                Icons.play_arrow_outlined,
                '${FormatUtils.formatCount(detail.viewCount)} 播放',
                theme,
              ),
              _metaItem(
                Icons.subtitles_outlined,
                '${FormatUtils.formatCount(detail.danmakuCount)} 弹幕',
                theme,
              ),
              _metaItem(
                Icons.schedule_outlined,
                FormatUtils.formatFullDateTime(detail.pubdate),
                theme,
              ),
              _metaItem(Icons.tag_rounded, detail.bvid, theme),
              if (detail.tname.isNotEmpty)
                _metaItem(Icons.category_outlined, detail.tname, theme),
            ],
          ),
          const SizedBox(height: 14),
          // Authentic Bilibili Action Bar with Hold-to-Triple Like + Emil Press Scale
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              BiliHoldTripleLikeButton(
                liked: _liked,
                countLabel: FormatUtils.formatCount(detail.likeCount + _likeDelta),
                activeColor: primary,
                onTapLike: _onToggleLike,
                onTripleTriggered: _onTripleTriggered,
              ),
              _actionPill(
                icon: Icons.monetization_on_outlined,
                label: FormatUtils.formatCount(detail.coinCount + _coinDelta),
                active: _coins > 0,
                primary: primary,
                isDark: isDark,
                onTap: _onCoinDialog,
              ),
              _actionPill(
                icon: _favored ? Icons.star_rounded : Icons.star_outline_rounded,
                label: FormatUtils.formatCount(detail.favoriteCount),
                active: _favored,
                primary: primary,
                isDark: isDark,
                onTap: _onFavoriteDialog,
              ),
              _actionPill(
                icon: Icons.watch_later_outlined,
                label: '稍后再看',
                active: false,
                primary: primary,
                isDark: isDark,
                onTap: () async {
                  if (!await _ensureLogin()) return;
                  try {
                    await VideoApi.addWatchLater(bvid: detail.bvid);
                    _toast('已添加到稍后再看');
                  } catch (e) {
                    _toast('添加失败：$e');
                  }
                },
              ),
              _actionPill(
                icon: Icons.share_outlined,
                label: FormatUtils.formatCount(detail.shareCount),
                active: false,
                primary: primary,
                isDark: isDark,
                onTap: () {
                  Clipboard.setData(
                    ClipboardData(
                      text: 'https://www.bilibili.com/video/${detail.bvid}',
                    ),
                  );
                  _toast('视频链接已复制到剪贴板');
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (detail.desc.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 200),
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
                    if (detail.desc.length > 90)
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
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => SearchPage(initialKeyword: tag),
                          ),
                        );
                      },
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metaItem(IconData icon, String text, ThemeData theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: theme.colorScheme.onSurfaceVariant),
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

  Widget _actionPill({
    required IconData icon,
    required String label,
    required bool active,
    required Color primary,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return BiliPressScale(
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: active
              ? primary.withValues(alpha: 0.1)
              : (isDark ? const Color(0xFF24262A) : const Color(0xFFF6F7F8)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active
                ? primary
                : (isDark ? const Color(0xFF33363B) : const Color(0xFFE3E5E7)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 17,
              color: active ? primary : null,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: active ? primary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSidePanel(ThemeData theme, VideoDetail? detail) {
    return Column(
      children: [
        TabBar(
          controller: _sideTabController,
          tabs: [
            const Tab(text: '简介与推荐'),
            Tab(
              text:
                  '评论 ${FormatUtils.formatCount(_commentTotal > 0 ? _commentTotal : (detail?.replyCount ?? 0))}',
            ),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: TabBarView(
            controller: _sideTabController,
            children: [
              _buildRelatedAndPartsTab(theme, detail),
              _buildCommentsTab(theme, detail?.ownerMid ?? 0),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRelatedAndPartsTab(ThemeData theme, VideoDetail? detail) {
    if (detail == null) return const SizedBox.shrink();
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // UP Card with Follow + Direct Message button
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              BiliAvatar(
                url: detail.ownerFace,
                radius: 22,
                onTap: () => AppNavigator.openSpace(
                  context,
                  detail.ownerMid,
                  uname: detail.ownerName,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: () => AppNavigator.openSpace(
                    context,
                    detail.ownerMid,
                    uname: detail.ownerName,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        detail.ownerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${FormatUtils.formatCount(detail.ownerFans)} 粉丝',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: '给 UP 主发私信',
                icon: const Icon(Icons.mail_outline_rounded, size: 19),
                onPressed: () async {
                  if (!await _ensureLogin() || !mounted) return;
                  AppNavigator.openDirectChat(
                    context,
                    mid: detail.ownerMid,
                    name: detail.ownerName,
                    avatar: detail.ownerFace,
                  );
                },
              ),
              BiliPressScale(
                onTap: _onToggleFollow,
                child: FilledButton(
                  onPressed: _onToggleFollow,
                  style: FilledButton.styleFrom(
                    backgroundColor: _following
                        ? theme.colorScheme.surfaceContainerHighest
                        : primary,
                    foregroundColor: _following
                        ? theme.colorScheme.onSurface
                        : Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(64, 32),
                  ),
                  child: Text(_following ? '已关注' : '+ 关注'),
                ),
              ),
            ],
          ),
        ),

        if (detail.pages.length > 1) ...[
          const SizedBox(height: 16),
          Text(
            '视频选集 (${detail.pages.length})',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: detail.pages.length,
              itemBuilder: (context, index) {
                final p = detail.pages[index];
                final active = p.cid == _activeCid;
                return ListTile(
                  dense: true,
                  selected: active,
                  selectedColor: primary,
                  leading: Text('P${p.page}'),
                  title: Text(
                    p.part,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                  trailing: Text(
                    FormatUtils.formatDuration(p.duration),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  onTap: () => _switchPart(p),
                );
              },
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
            child: ListView.builder(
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
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  onTap: () {
                    if (!active && ep.bvid.isNotEmpty) {
                      _loadVideo(ep.bvid, preferredCid: ep.cid);
                    }
                  },
                );
              },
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
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => _loadVideo(rel.bvid, preferredCid: rel.cid),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      BiliImage(
                        url: rel.cover,
                        width: 140,
                        height: 80,
                        borderRadius: BorderRadius.circular(6),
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
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            FormatUtils.formatDuration(rel.duration),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontFeatures: [FontFeature.tabularFigures()],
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
                        Text(
                          rel.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            height: 1.32,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          rel.ownerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          '${FormatUtils.formatCount(rel.viewCount)}播放 · ${FormatUtils.formatCount(rel.danmakuCount)}弹幕',
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCommentsTab(ThemeData theme, int videoOwnerMid) {
    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('最热', style: TextStyle(fontSize: 12)),
                    selected: _commentMode == 3,
                    onSelected: (_) {
                      if (_commentMode != 3) {
                        setState(() => _commentMode = 3);
                        _loadComments(reset: true);
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('最新', style: TextStyle(fontSize: 12)),
                    selected: _commentMode == 2,
                    onSelected: (_) {
                      if (_commentMode != 2) {
                        setState(() => _commentMode = 2);
                        _loadComments(reset: true);
                      }
                    },
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '刷新评论',
                    icon: const Icon(Icons.refresh, size: 18),
                    onPressed: () => _loadComments(reset: true),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _comments.isEmpty && _loadingComments
                  ? const Center(child: CircularProgressIndicator())
                  : _comments.isEmpty
                      ? const Center(child: Text('暂无评论'))
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                          itemCount: _comments.length + (_commentsEnd ? 0 : 1),
                          separatorBuilder: (_, _) => const Divider(height: 16),
                          itemBuilder: (context, index) {
                            if (index == _comments.length) {
                              return Center(
                                child: _loadingComments
                                    ? const Padding(
                                        padding: EdgeInsets.all(8),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : TextButton(
                                        onPressed: () => _loadComments(),
                                        child: const Text('加载更多评论'),
                                      ),
                              );
                            }
                            final item = _comments[index];
                            return _CommentTile(
                              item: item,
                              isVideoUp:
                                  videoOwnerMid > 0 && item.mid == videoOwnerMid,
                              onUpTap: () => AppNavigator.openSpace(
                                context,
                                item.mid,
                                uname: item.uname,
                              ),
                              onLike: () async {
                                if (!await _ensureLogin()) return;
                                final next = !item.liked;
                                try {
                                  await VideoApi.likeComment(
                                    oid: item.oid,
                                    rpid: item.rpid,
                                    like: next,
                                  );
                                  if (!mounted) return;
                                  setState(() {
                                    _comments[index] = item.copyWith(
                                      liked: next,
                                      likeCount:
                                          item.likeCount + (next ? 1 : -1),
                                    );
                                  });
                                } catch (e) {
                                  _toast('点赞失败：$e');
                                }
                              },
                              onOpenReplies: () => _showSubRepliesDialog(
                                item,
                                videoOwnerMid,
                              ),
                            );
                          },
                        ),
            ),
            // Comment input bar with @ Mention button
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: theme.dividerColor)),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: '@ 提及好友或 UP 主',
                    icon: const Icon(
                      Icons.alternate_email_rounded,
                      size: 19,
                      color: BiliTheme.biliBlue,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: _triggerAtButton,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: SizedBox(
                      height: 36,
                      child: TextField(
                        controller: _commentInput,
                        onSubmitted: (_) => _onPostComment(),
                        decoration: const InputDecoration(
                          hintText: '发一条友善的评论（输入 @ 可提及他人）...',
                          contentPadding: EdgeInsets.symmetric(horizontal: 12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  BiliPressScale(
                    onTap: _onPostComment,
                    child: FilledButton(
                      onPressed: _onPostComment,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(56, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      child: const Text('发布'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // Emil Origin-Aware @ Mention Autocomplete Popover
        Positioned(
          left: 12,
          right: 12,
          bottom: 58,
          child: BiliOriginPopover(
            visible: _showAtPicker && _atCandidates.isNotEmpty,
            origin: Alignment.bottomLeft,
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(10),
              color: theme.colorScheme.surface,
              child: Container(
                constraints: const BoxConstraints(maxHeight: 240),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: theme.dividerColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: Row(
                        children: [
                          Text(
                            _atQuery.isEmpty
                                ? '选择要 @ 的人'
                                : '搜索 "@$_atQuery"',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: () => setState(() => _showAtPicker = false),
                            child: const Icon(Icons.close, size: 15),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: _atCandidates.length,
                        itemBuilder: (context, i) {
                          final u = _atCandidates[i];
                          return ListTile(
                            dense: true,
                            leading: BiliAvatar(url: u.face, radius: 14),
                            title: Text(
                              u.uname,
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
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showSubRepliesDialog(CommentItem root, int videoOwnerMid) async {
    await showDialog(
      context: context,
      builder: (_) =>
          _SubRepliesDialog(root: root, videoOwnerMid: videoOwnerMid),
    );
  }
}

class _CommentTile extends StatelessWidget {
  final CommentItem item;
  final bool isVideoUp;
  final VoidCallback onUpTap;
  final VoidCallback onLike;
  final VoidCallback onOpenReplies;

  const _CommentTile({
    required this.item,
    this.isVideoUp = false,
    required this.onUpTap,
    required this.onLike,
    required this.onOpenReplies,
  });

  List<InlineSpan> _buildMentionSpans(String text, TextStyle base) {
    final regex = RegExp(r'(@[^\s@:：,，。!！?？]+)');
    final spans = <InlineSpan>[];
    int lastEnd = 0;
    for (final m in regex.allMatches(text)) {
      if (m.start > lastEnd) {
        spans.add(TextSpan(text: text.substring(lastEnd, m.start), style: base));
      }
      spans.add(
        TextSpan(
          text: m.group(0),
          style: base.copyWith(
            color: BiliTheme.biliBlue,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
      lastEnd = m.end;
    }
    if (lastEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastEnd), style: base));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final msgStyle = TextStyle(
      fontSize: 13.5,
      height: 1.45,
      color: theme.colorScheme.onSurface,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BiliAvatar(url: item.avatar, radius: 17, onTap: onUpTap),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: GestureDetector(
                      onTap: onUpTap,
                      child: Text(
                        item.uname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: item.isVip
                              ? BiliTheme.biliPink
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  BiliLevelBadge(level: item.level),
                  if (isVideoUp) ...[
                    const SizedBox(width: 5),
                    const BiliUpTag(filled: true),
                  ],
                  if (item.upLiked) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: BiliTheme.biliPink.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: const Text(
                        'UP主觉得很赞',
                        style: TextStyle(fontSize: 10, color: BiliTheme.biliPink),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 5),
              SelectableText.rich(
                TextSpan(children: _buildMentionSpans(item.message, msgStyle)),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    FormatUtils.formatTimestamp(item.ctime),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (item.location.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      item.location,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const Spacer(),
                  BiliPressScale(
                    onTap: onLike,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            item.liked
                                ? Icons.thumb_up_rounded
                                : Icons.thumb_up_outlined,
                            size: 14,
                            color: item.liked
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            FormatUtils.formatCount(item.likeCount),
                            style: TextStyle(
                              fontSize: 12,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: item.liked
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (item.previewReplies.isNotEmpty || item.replyCount > 0) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark ? BiliTheme.darkCard : BiliTheme.lightBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final sub in item.previewReplies.take(2))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: RichText(
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            text: TextSpan(
                              style: TextStyle(
                                fontSize: 12.5,
                                color: theme.colorScheme.onSurface,
                              ),
                              children: [
                                TextSpan(
                                  text: '${sub.uname}：',
                                  style: const TextStyle(
                                    color: BiliTheme.biliBlue,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                ..._buildMentionSpans(
                                  sub.message,
                                  TextStyle(
                                    fontSize: 12.5,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (item.replyCount > 0)
                        GestureDetector(
                          onTap: onOpenReplies,
                          child: Text(
                            '共 ${item.replyCount} 条回复 >',
                            style: const TextStyle(
                              fontSize: 12,
                              color: BiliTheme.biliBlue,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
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

class _SubRepliesDialog extends StatefulWidget {
  final CommentItem root;
  final int videoOwnerMid;

  const _SubRepliesDialog({required this.root, required this.videoOwnerMid});

  @override
  State<_SubRepliesDialog> createState() => _SubRepliesDialogState();
}

class _SubRepliesDialogState extends State<_SubRepliesDialog> {
  final List<CommentItem> _items = [];
  bool _loading = true;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await VideoApi.fetchSubReplies(
        oid: widget.root.oid,
        rootRpid: widget.root.rpid,
        page: _page,
      );
      if (mounted) {
        setState(() {
          _items.addAll(list);
          _page++;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: SizedBox(
        width: 520,
        height: 560,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
              child: Row(
                children: [
                  Text(
                    '评论详情 (${widget.root.replyCount} 条回复)',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 19),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _CommentTile(
                    item: widget.root,
                    isVideoUp: widget.videoOwnerMid > 0 &&
                        widget.root.mid == widget.videoOwnerMid,
                    onUpTap: () => AppNavigator.openSpace(
                      context,
                      widget.root.mid,
                      uname: widget.root.uname,
                    ),
                    onLike: () {},
                    onOpenReplies: () {},
                  ),
                  const Divider(height: 24),
                  for (final sub in _items) ...[
                    _CommentTile(
                      item: sub,
                      isVideoUp: widget.videoOwnerMid > 0 &&
                          sub.mid == widget.videoOwnerMid,
                      onUpTap: () => AppNavigator.openSpace(
                        context,
                        sub.mid,
                        uname: sub.uname,
                      ),
                      onLike: () {},
                      onOpenReplies: () {},
                    ),
                    const Divider(height: 16),
                  ],
                  if (_loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else
                    Center(
                      child: TextButton(
                        onPressed: _load,
                        child: const Text('加载更多回复'),
                      ),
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
