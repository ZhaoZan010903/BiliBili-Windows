import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../core/api/feed_api.dart';
import '../../core/api/video_api.dart';
import '../../core/constants/bili_constants.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_badges.dart';
import '../../widgets/bili_icons.dart';
import '../auth/qr_login_dialog.dart';
import '../player/danmaku_overlay.dart';

class ShortVideoPage extends StatefulWidget {
  final bool isTabActive;

  const ShortVideoPage({super.key, required this.isTabActive});

  @override
  State<ShortVideoPage> createState() => _ShortVideoPageState();
}

class _ShortVideoPageState extends State<ShortVideoPage> {
  final PageController _pageController = PageController();
  final FocusNode _focusNode = FocusNode();
  final List<VideoItem> _feed = [];
  int _currentIndex = 0;
  int _freshIdx = 1;
  bool _loading = true;
  bool _fetchingMore = false;
  DateTime _lastWheelSwitch = DateTime.fromMillisecondsSinceEpoch(0);

  // Shared single hardware player reused across vertical Story items for instant switching & low RAM
  late final Player _player;
  late final VideoController _videoController;
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> _duration = ValueNotifier(Duration.zero);
  final ValueNotifier<bool> _playing = ValueNotifier(false);
  final List<StreamSubscription> _subs = [];

  List<DanmakuItem> _danmakus = const [];
  bool _loadingStream = false;
  String? _streamError;

  // Per-video interaction states
  bool _liked = false;
  bool _favored = false;
  bool _following = false;
  int _likeDelta = 0;

  // Slide-in comment drawer
  bool _showComments = false;
  List<CommentItem> _comments = [];
  bool _loadingComments = false;
  final TextEditingController _commentInput = TextEditingController();

  // Double-tap heart burst & Mobile hold-2x speed
  Offset? _burstPos;
  int _burstSeq = 0;
  bool _holdFastForward = false;

  @override
  void initState() {
    super.initState();
    _player = Player(
      configuration: const PlayerConfiguration(bufferSize: 48 * 1024 * 1024),
    );
    _videoController = VideoController(_player);
    _player.setPlaylistMode(PlaylistMode.single);
    _subs.add(_player.stream.position.listen((d) => _position.value = d));
    _subs.add(_player.stream.duration.listen((d) => _duration.value = d));
    _subs.add(_player.stream.playing.listen((p) => _playing.value = p));

    _loadFeed(initial: true);
  }

  @override
  void didUpdateWidget(covariant ShortVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isTabActive != widget.isTabActive) {
      if (widget.isTabActive) {
        if (_feed.isNotEmpty) {
          _playCurrentVideo();
        }
      } else {
        _player.pause();
      }
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _pageController.dispose();
    _focusNode.dispose();
    _commentInput.dispose();
    _position.dispose();
    _duration.dispose();
    _playing.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _loadFeed({bool initial = false}) async {
    if (_fetchingMore) return;
    setState(() {
      if (initial) _loading = true;
      _fetchingMore = true;
    });

    try {
      final list = await FeedApi.fetchRecommend(freshIdx: _freshIdx, pageSize: 20);
      if (!mounted) return;
      final existing = _feed.map((e) => e.bvid).toSet();
      // Prioritize shorter punchy videos (<= 6 min) first, then rest
      final fresh = list.where((v) => !existing.contains(v.bvid)).toList()
        ..sort((a, b) {
          final aShort = a.duration > 0 && a.duration <= 360 ? 0 : 1;
          final bShort = b.duration > 0 && b.duration <= 360 ? 0 : 1;
          return aShort.compareTo(bShort);
        });

      setState(() {
        _feed.addAll(fresh);
        _freshIdx++;
        _loading = false;
        _fetchingMore = false;
      });

      if (initial && _feed.isNotEmpty && widget.isTabActive) {
        _playCurrentVideo();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _fetchingMore = false;
        });
      }
    }
  }

  Future<void> _playCurrentVideo() async {
    if (_feed.isEmpty || _currentIndex >= _feed.length) return;
    final item = _feed[_currentIndex];
    final targetIdx = _currentIndex;

    setState(() {
      _loadingStream = true;
      _streamError = null;
      _danmakus = const [];
      _liked = false;
      _favored = false;
      _following = false;
      _likeDelta = 0;
      _comments = [];
    });

    try {
      int cid = item.cid;
      int aid = item.aid;
      if (cid <= 0) {
        final detail = await VideoApi.fetchVideoDetail(bvid: item.bvid);
        cid = detail.cid;
        aid = detail.aid;
      }
      if (!mounted || _currentIndex != targetIdx) return;

      final playInfo = await VideoApi.fetchPlayUrl(
        bvid: item.bvid,
        cid: cid,
        qn: AppState.instance.defaultQuality,
      );
      if (!mounted || _currentIndex != targetIdx) return;

      final dashV = playInfo.pickVideoStream(AppState.instance.defaultQuality);
      final dashA = playInfo.pickBestAudioStream();
      final vUrl =
          dashV?.baseUrl.isNotEmpty == true ? dashV!.baseUrl : playInfo.fallbackDurl;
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
        await native.setProperty('audio-files', dashV != null ? (dashA?.baseUrl ?? '') : '');
      }

      await _player.open(
        Media(vUrl, httpHeaders: BiliConstants.mediaHeaders),
        play: widget.isTabActive,
      );

      if (!mounted || _currentIndex != targetIdx) return;
      setState(() => _loadingStream = false);

      // Load danmaku & relation asynchronously
      VideoApi.fetchDanmakuXml(cid).then((dms) {
        if (mounted && _currentIndex == targetIdx) {
          setState(() => _danmakus = dms);
        }
      });

      VideoApi.fetchVideoRelationStatus(
        bvid: item.bvid,
        aid: aid,
        ownerMid: item.ownerMid,
      ).then((rel) {
        if (mounted && _currentIndex == targetIdx) {
          setState(() {
            _liked = rel.liked;
            _favored = rel.favored;
            _following = rel.following;
          });
        }
      });

      if (_showComments) {
        _loadCommentsFor(aid);
      }
    } catch (e) {
      if (mounted && _currentIndex == targetIdx) {
        setState(() {
          _loadingStream = false;
          _streamError = '加载失败：$e';
        });
      }
    }
  }

  Future<void> _loadCommentsFor(int aid) async {
    if (aid <= 0) return;
    setState(() => _loadingComments = true);
    try {
      final res = await VideoApi.fetchComments(oid: aid, mode: 3);
      if (mounted) {
        setState(() {
          _comments = res.replies;
          _loadingComments = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingComments = false);
    }
  }

  void _goToPage(int index) {
    if (index < 0 || index >= _feed.length) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 300),
      curve: BiliMotion.easeDrawer,
    );
  }

  void _onWheelScroll(PointerScrollEvent event) {
    if (_showComments) return;
    final now = DateTime.now();
    if (now.difference(_lastWheelSwitch).inMilliseconds < 320) return;
    if (event.scrollDelta.dy > 20 && _currentIndex + 1 < _feed.length) {
      _lastWheelSwitch = now;
      _goToPage(_currentIndex + 1);
    } else if (event.scrollDelta.dy < -20 && _currentIndex > 0) {
      _lastWheelSwitch = now;
      _goToPage(_currentIndex - 1);
    }
  }

  Future<bool> _ensureLogin() async {
    if (AppState.instance.isLoggedIn) return true;
    final ok = await QrLoginDialog.show(context);
    return ok == true;
  }

  Future<void> _toggleLike({bool forceLike = false}) async {
    if (_feed.isEmpty) return;
    if (forceLike && _liked) return;
    if (!await _ensureLogin()) return;
    final item = _feed[_currentIndex];
    final next = forceLike ? true : !_liked;
    try {
      await VideoApi.toggleLike(bvid: item.bvid, like: next);
      if (mounted) {
        setState(() {
          _liked = next;
          _likeDelta += next ? 1 : -1;
        });
      }
    } catch (_) {}
  }

  Future<void> _toggleFollow() async {
    if (_feed.isEmpty) return;
    if (!await _ensureLogin()) return;
    final item = _feed[_currentIndex];
    final next = !_following;
    try {
      await VideoApi.modifyFollow(fid: item.ownerMid, follow: next);
      if (mounted) {
        setState(() => _following = next);
      }
    } catch (_) {}
  }

  Future<void> _quickCoin() async {
    if (_feed.isEmpty) return;
    if (!await _ensureLogin()) return;
    final item = _feed[_currentIndex];
    try {
      await VideoApi.addCoin(bvid: item.bvid, multiply: 1, alsoLike: true);
      if (mounted) {
        setState(() {
          if (!_liked) {
            _liked = true;
            _likeDelta += 1;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已投币 1 枚并点赞！')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('投币失败：$e')),
        );
      }
    }
  }

  Future<void> _quickFavorite() async {
    if (_feed.isEmpty) return;
    if (!await _ensureLogin()) return;
    final me = AppState.instance.currentUser;
    if (me == null) return;
    final item = _feed[_currentIndex];
    try {
      final folders = await VideoApi.fetchFavFoldersForVideo(
        mid: me.mid,
        aid: item.aid,
      );
      if (folders.isEmpty) return;
      final next = !_favored;
      await VideoApi.dealFavorite(
        aid: item.aid,
        addFolderIds: next ? [folders.first.id] : const [],
        delFolderIds: next ? const [] : [folders.first.id],
      );
      if (mounted) {
        setState(() => _favored = next);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(next ? '已收藏到默认收藏夹' : '已取消收藏')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('收藏操作失败：$e')),
        );
      }
    }
  }

  Future<void> _postStoryComment() async {
    final text = _commentInput.text.trim();
    if (text.isEmpty || _feed.isEmpty) return;
    if (!await _ensureLogin()) return;
    final aid = _feed[_currentIndex].aid;
    try {
      await VideoApi.postComment(oid: aid, message: text);
      _commentInput.clear();
      await _loadCommentsFor(aid);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('评论失败：$e')),
        );
      }
    }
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
        child: Center(
          child: FilledButton.icon(
            onPressed: () => _loadFeed(initial: true),
            icon: const Icon(Icons.refresh),
            label: const Text('重新加载短视频流'),
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final current = _feed[_currentIndex];

    return Focus(
      focusNode: _focusNode,
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
            event.logicalKey == LogicalKeyboardKey.keyS) {
          _goToPage(_currentIndex + 1);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowUp ||
            event.logicalKey == LogicalKeyboardKey.keyW) {
          _goToPage(_currentIndex - 1);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.space) {
          _player.playOrPause();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Row(
        children: [
          // Main Cinema Story Stage
          Expanded(
            child: Listener(
              onPointerSignal: (sig) {
                if (sig is PointerScrollEvent) _onWheelScroll(sig);
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Ambient blurred backdrop
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                    child: ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        Colors.black.withValues(alpha: 0.68),
                        BlendMode.darken,
                      ),
                      child: BiliImage(url: current.cover, fit: BoxFit.cover),
                    ),
                  ),

                  // Vertical Story PageView
                  PageView.builder(
                    controller: _pageController,
                    scrollDirection: Axis.vertical,
                    itemCount: _feed.length,
                    onPageChanged: (idx) {
                      setState(() => _currentIndex = idx);
                      _playCurrentVideo();
                      if (idx >= _feed.length - 4) {
                        _loadFeed();
                      }
                    },
                    itemBuilder: (context, index) {
                      final item = _feed[index];
                      final isActive = index == _currentIndex;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          if (isActive)
                            GestureDetector(
                              onTap: () {
                                _focusNode.requestFocus();
                                _player.playOrPause();
                              },
                              onDoubleTapDown: (details) {
                                setState(() {
                                  _burstPos = details.localPosition;
                                  _burstSeq++;
                                });
                                _toggleLike(forceLike: true);
                              },
                              onLongPressStart: (_) {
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
                                  Video(
                                    controller: _videoController,
                                    controls: NoVideoControls,
                                    fit: BoxFit.contain,
                                    fill: Colors.transparent,
                                  ),
                                  ListenableBuilder(
                                    listenable: AppState.instance,
                                    builder: (context, _) => DanmakuOverlay(
                                      danmakus: _danmakus,
                                      positionNotifier: _position,
                                      playingNotifier: _playing,
                                      settings: AppState.instance.danmakuSettings,
                                    ),
                                  ),
                                  ValueListenableBuilder<bool>(
                                    valueListenable: _playing,
                                    builder: (context, playing, _) {
                                      if (playing || _loadingStream) {
                                        return const SizedBox.shrink();
                                      }
                                      return Center(
                                        child: Container(
                                          padding: const EdgeInsets.all(16),
                                          decoration: BoxDecoration(
                                            color: Colors.black54,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.play_arrow_rounded,
                                            color: Colors.white,
                                            size: 46,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  if (_holdFastForward)
                                    Positioned(
                                      top: 22,
                                      left: 0,
                                      right: 0,
                                      child: IgnorePointer(
                                        child: Center(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xCC18191C),
                                              borderRadius: BorderRadius.circular(18),
                                              border: Border.all(
                                                color: Colors.white12,
                                              ),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.fast_forward_rounded,
                                                  color: BiliTheme.biliPink,
                                                  size: 16,
                                                ),
                                                SizedBox(width: 6),
                                                Text(
                                                  '2.0x 倍速快进中',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (_loadingStream)
                                    const Center(
                                      child: CircularProgressIndicator(
                                        color: BiliTheme.biliPink,
                                      ),
                                    ),
                                  if (_streamError != null)
                                    Center(
                                      child: FilledButton.icon(
                                        onPressed: _playCurrentVideo,
                                        icon: const Icon(Icons.refresh),
                                        label: Text(_streamError!),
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
                              ),
                            ),

                          // Bottom gradient overlay + metadata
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
                                  colors: [
                                    Colors.transparent,
                                    Color(0xDD000000),
                                  ],
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    children: [
                                      GestureDetector(
                                        onTap: () => AppNavigator.openSpace(
                                          context,
                                          item.ownerMid,
                                          uname: item.ownerName,
                                        ),
                                        child: Text(
                                          '@${item.ownerName}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      if (item.tname.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white12,
                                            borderRadius:
                                                BorderRadius.circular(4),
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
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    item.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      height: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  if (isActive) _buildSlimScrubber(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),

                  // Double-tap Heart Burst Overlay
                  if (_burstPos != null)
                    _HeartBurst(
                      key: ValueKey(_burstSeq),
                      position: _burstPos!,
                      onFinished: () {
                        if (mounted) setState(() => _burstPos = null);
                      },
                    ),

                  // Right-side Floating Authentic Mobile Action Bar
                  Positioned(
                    right: 18,
                    bottom: 42,
                    child: Column(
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
                                onTap: _toggleFollow,
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: _following
                                        ? const Color(0xFF4CAF50)
                                        : BiliTheme.biliPink,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    _following ? Icons.check : Icons.add,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        _storyAction(
                          icon: _liked
                              ? Icons.thumb_up_rounded
                              : Icons.thumb_up_outlined,
                          label: FormatUtils.formatCount(
                            current.likeCount + _likeDelta,
                          ),
                          color: _liked ? BiliTheme.biliPink : Colors.white,
                          onTap: () => _toggleLike(),
                        ),
                        const SizedBox(height: 16),
                        _storyAction(
                          icon: Icons.monetization_on_outlined,
                          label: '投币',
                          color: Colors.white,
                          onTap: _quickCoin,
                        ),
                        const SizedBox(height: 16),
                        _storyAction(
                          icon: _favored
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          label: _favored ? '已收藏' : '收藏',
                          color: _favored ? const Color(0xFFFFB800) : Colors.white,
                          onTap: _quickFavorite,
                        ),
                        const SizedBox(height: 16),
                        _storyAction(
                          icon: Icons.comment_outlined,
                          label: '评论',
                          color: _showComments ? BiliTheme.biliBlue : Colors.white,
                          onTap: () {
                            setState(() => _showComments = !_showComments);
                            if (_showComments && _comments.isEmpty) {
                              _loadCommentsFor(current.aid);
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                        _storyAction(
                          icon: Icons.open_in_full_rounded,
                          label: '详情',
                          color: Colors.white,
                          onTap: () {
                            _player.pause();
                            AppNavigator.openVideo(
                              context,
                              bvid: current.bvid,
                              aid: current.aid,
                              cid: current.cid,
                              title: current.title,
                              cover: current.cover,
                            );
                          },
                        ),
                        const SizedBox(height: 18),
                        // Up / Down quick switches
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _circleNavBtn(
                              Icons.keyboard_arrow_up_rounded,
                              _currentIndex > 0
                                  ? () => _goToPage(_currentIndex - 1)
                                  : null,
                            ),
                            const SizedBox(width: 6),
                            _circleNavBtn(
                              Icons.keyboard_arrow_down_rounded,
                              _currentIndex + 1 < _feed.length
                                  ? () => _goToPage(_currentIndex + 1)
                                  : null,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Top Hint Pill
                  Positioned(
                    top: 14,
                    left: 18,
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
                        '短视频 Story · 滚轮或 ↑/↓ 切换 · 双击点赞',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Slide-in Story Comment Drawer
          AnimatedContainer(
            duration: BiliMotion.drawer,
            curve: BiliMotion.easeDrawer,
            width: _showComments ? 360 : 0,
            clipBehavior: Clip.hardEdge,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(left: BorderSide(color: theme.dividerColor)),
            ),
            child: _showComments
                ? OverflowBox(
                    maxWidth: 360,
                    minWidth: 360,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                          child: Row(
                            children: [
                              const Text(
                                '短视频评论',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () =>
                                    setState(() => _showComments = false),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: _loadingComments
                              ? const Center(child: CircularProgressIndicator())
                              : _comments.isEmpty
                                  ? const Center(child: Text('暂无评论'))
                                  : ListView.separated(
                                      padding: const EdgeInsets.all(14),
                                      itemCount: _comments.length,
                                      separatorBuilder: (_, _) =>
                                          const Divider(height: 16),
                                      itemBuilder: (context, i) {
                                        final c = _comments[i];
                                        return Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            BiliAvatar(
                                              url: c.avatar,
                                              radius: 15,
                                              onTap: () => AppNavigator.openSpace(
                                                context,
                                                c.mid,
                                                uname: c.uname,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Flexible(
                                                        child: Text(
                                                          c.uname,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: const TextStyle(
                                                            fontSize: 12.5,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 5),
                                                      BiliLevelBadge(
                                                        level: c.level,
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    c.message,
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      height: 1.4,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(color: theme.dividerColor),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 36,
                                  child: TextField(
                                    controller: _commentInput,
                                    onSubmitted: (_) => _postStoryComment(),
                                    decoration: const InputDecoration(
                                      hintText: '发一条友善的评论...',
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: _postStoryComment,
                                child: const Text('发送'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildSlimScrubber() {
    return ValueListenableBuilder<Duration>(
      valueListenable: _duration,
      builder: (context, dur, _) {
        final maxMs = dur.inMilliseconds.toDouble();
        return ValueListenableBuilder<Duration>(
          valueListenable: _position,
          builder: (context, pos, _) {
            final val =
                pos.inMilliseconds.toDouble().clamp(0.0, maxMs > 0 ? maxMs : 1.0);
            return Row(
              children: [
                Text(
                  FormatUtils.formatDurationObj(pos),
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
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 5),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 10),
                      activeTrackColor: BiliTheme.biliPink,
                      inactiveTrackColor: Colors.white24,
                      thumbColor: Colors.white,
                    ),
                    child: Slider(
                      min: 0,
                      max: maxMs > 0 ? maxMs : 1.0,
                      value: val,
                      onChanged: (v) =>
                          _player.seek(Duration(milliseconds: v.round())),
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
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return BiliPressScale(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.42),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _circleNavBtn(IconData icon, VoidCallback? onTap) {
    return BiliPressScale(
      enabled: onTap != null,
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: onTap != null ? 0.2 : 0.07),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          color: onTap != null ? Colors.white : Colors.white30,
          size: 20,
        ),
      ),
    );
  }
}

class _HeartBurst extends StatefulWidget {
  final Offset position;
  final VoidCallback onFinished;

  const _HeartBurst({
    super.key,
    required this.position,
    required this.onFinished,
  });

  @override
  State<_HeartBurst> createState() => _HeartBurstState();
}

class _HeartBurstState extends State<_HeartBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onFinished();
      })
      ..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.position.dx - 38,
      top: widget.position.dy - 38,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            final t = _ctrl.value;
            final scale = t < 0.35
                ? 0.85 + (t / 0.35) * 0.35
                : 1.2 - ((t - 0.35) / 0.65) * 0.15;
            final opacity = t < 0.6 ? 1.0 : (1.0 - (t - 0.6) / 0.4).clamp(0.0, 1.0);
            final dy = -t * 28;
            return Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(
                scale: scale,
                child: Transform.rotate(
                  angle: -math.pi / 16,
                  child: Opacity(
                    opacity: opacity,
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: BiliTheme.biliPink,
                      size: 76,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
