import 'package:material_ui/material_ui.dart';
import '../../core/api/user_api.dart';
import '../../core/api/video_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_scroll.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/user_models.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_badges.dart';
import '../../widgets/bili_icons.dart';
import '../../widgets/bili_window_controls.dart';
import '../../widgets/bili_skeleton.dart';
import '../../widgets/video_card.dart';
import '../auth/qr_login_dialog.dart';

class SpacePage extends StatefulWidget {
  final int mid;
  final String? initialName;

  const SpacePage({super.key, required this.mid, this.initialName});

  @override
  State<SpacePage> createState() => _SpacePageState();
}

class _SpacePageState extends State<SpacePage> {
  final ScrollController _scrollController = BiliScrollController();

  UpSpaceInfo? _info;
  final List<VideoItem> _videos = [];
  int _total = 0;
  int _page = 1;
  int _videosSeq = 0;
  String _order = 'pubdate';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _following = false;
  bool _followBusy = false;
  int _followerDelta = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    final seq = ++_videosSeq;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _hasMore = true;
      _error = null;
      _page = 1;
    });
    try {
      final info = await UserApi.fetchUpSpaceInfo(widget.mid);
      if (!mounted || seq != _videosSeq) return;
      final arc = await UserApi.fetchUpVideos(
        mid: widget.mid,
        page: 1,
        order: _order,
        ownerName: info.name,
      );
      if (!mounted || seq != _videosSeq) return;
      setState(() {
        _info = info;
        _following = info.isFollowed;
        _followerDelta = 0;
        _videos
          ..clear()
          ..addAll(arc.items);
        _total = arc.total;
        _page = 1;
        _hasMore = arc.items.isNotEmpty && _videos.length < arc.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _videosSeq) return;
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e);
      });
    }
  }

  Future<void> _loadVideos({bool append = false}) async {
    if (append && (_loadingMore || !_hasMore)) return;
    final seq = ++_videosSeq;
    final targetPage = append ? _page + 1 : 1;
    setState(() {
      _loadingMore = true;
      if (!append) _hasMore = true;
    });
    try {
      final arc = await UserApi.fetchUpVideos(
        mid: widget.mid,
        page: targetPage,
        order: _order,
        ownerName: _info?.name ?? widget.initialName ?? '',
      );
      if (!mounted || seq != _videosSeq) return;
      setState(() {
        _page = targetPage;
        if (!append) {
          _videos
            ..clear()
            ..addAll(arc.items);
          _hasMore = arc.items.isNotEmpty && _videos.length < arc.total;
        } else {
          final existing = _videos.map((v) => v.bvid).toSet();
          final added = arc.items
              .where((v) => existing.add(v.bvid))
              .toList(growable: false);
          _videos.addAll(added);
          _hasMore = added.isNotEmpty && _videos.length < arc.total;
        }
        _total = arc.total;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || seq != _videosSeq) return;
      setState(() => _loadingMore = false);
      BiliToast.show(
        context,
        '视频列表加载失败：${FormatUtils.friendlyError(e)}',
        isError: true,
      );
    }
  }

  Future<void> _toggleFollow() async {
    if (_followBusy) return;
    _followBusy = true;
    try {
      if (!AppState.instance.isLoggedIn) {
        final ok = await QrLoginDialog.show(context);
        if (!mounted || ok != true) return;
        await _loadAll();
        if (!mounted) return;
        // If user just signed into their own space account, don't self-follow
        if (widget.mid == AppState.instance.currentUser?.mid) return;
        if (_following) {
          BiliToast.show(context, '已关注该 UP 主');
          return;
        }
      }
      final next = !_following;
      await VideoApi.modifyFollow(fid: widget.mid, follow: next);
      if (!mounted) return;
      setState(() {
        _following = next;
        _followerDelta += next ? 1 : -1;
      });
      BiliToast.show(context, next ? '关注成功' : '已取消关注');
    } catch (e) {
      if (mounted) {
        BiliToast.show(
          context,
          '操作失败：${FormatUtils.friendlyError(e)}',
          isError: true,
        );
      }
    } finally {
      _followBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = _info;
    final safeAppBarTitle = FormatUtils.safeText(
      info?.name,
      FormatUtils.safeText(widget.initialName, 'UP 主空间'),
    );
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return Scaffold(
      appBar: BiliWindowAppBar(
        title: Text(
          safeAppBarTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: _loading
          ? const BiliVideoSkeletonGrid(
              itemCount: 12,
              padding: EdgeInsets.all(16),
            )
          : _error != null || info == null
              ? BiliEmptyStateIllustration(
                  type: BiliEmptyIllustrationType.networkError,
                  message:
                      '空间信息加载失败：${FormatUtils.safeText(_error, '请稍后重试')}',
                  actionLabel: '重试',
                  onAction: _loadAll,
                )
              : ValueListenableBuilder<BiliUser?>(
                  valueListenable: AppState.instance.authNotifier,
                  builder: (context, currentUser, _) {
                    final isSelf =
                        widget.mid > 0 && currentUser?.mid == widget.mid;
                    final displayName =
                        FormatUtils.safeText(info.name, '用户 ${info.mid}');
                    final displaySign = FormatUtils.safeText(info.sign, '');
                    final displayFollowers =
                        (info.follower + _followerDelta).clamp(0, 1 << 30);

                    return Stack(
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = calcVideoGridCrossAxisCount(
                              constraints.maxWidth,
                            );
                            return Scrollbar(
                              controller: _scrollController,
                              child: CustomScrollView(
                                controller: _scrollController,
                                slivers: [
                                  SliverToBoxAdapter(
                                    child: Column(
                                      children: [
                                        // Top Banner
                                        if (info.topPhoto.isNotEmpty)
                                          SizedBox(
                                            height: 140,
                                            width: double.infinity,
                                            child: BiliImage(
                                              url: info.topPhoto,
                                              fit: BoxFit.cover,
                                              thumbType: BiliThumbType.banner,
                                            ),
                                          ),
                                        Container(
                                          padding: const EdgeInsets.all(20),
                                          color: theme.colorScheme.surface,
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              BiliAvatar(
                                                url: info.face,
                                                radius: 34,
                                              ),
                                              const SizedBox(width: 16),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Flexible(
                                                          child: Text(
                                                            displayName,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                              fontSize: 20,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color: info.isVip
                                                                  ? BiliTheme
                                                                      .biliPink
                                                                  : null,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(width: 8),
                                                        BiliLevelBadge(
                                                          level: info.level,
                                                        ),
                                                        if (info.isVip) ...[
                                                          const SizedBox(
                                                            width: 6,
                                                          ),
                                                          BiliVipBadge(
                                                            label:
                                                                info.vipLabel,
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                    if (displaySign
                                                        .isNotEmpty) ...[
                                                      const SizedBox(height: 4),
                                                      Text(
                                                        displaySign,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 13,
                                                          color: theme
                                                              .colorScheme
                                                              .onSurfaceVariant,
                                                        ),
                                                      ),
                                                    ],
                                                    const SizedBox(height: 8),
                                                    Text(
                                                      '关注 ${FormatUtils.formatCount(info.following)}  ·  粉丝 ${FormatUtils.formatCount(displayFollowers)}  ·  投稿 $_total',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 13,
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
                                              if (!isSelf) ...[
                                                const SizedBox(width: 12),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 8,
                                                  alignment: WrapAlignment.end,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    BiliPressScale(
                                                      child:
                                                          OutlinedButton.icon(
                                                        onPressed: () async {
                                                          if (!AppState.instance
                                                              .isLoggedIn) {
                                                            final ok =
                                                                await QrLoginDialog
                                                                    .show(
                                                              context,
                                                            );
                                                            if (ok != true) {
                                                              return;
                                                            }
                                                          }
                                                          if (!context
                                                              .mounted) {
                                                            return;
                                                          }
                                                          if (widget.mid ==
                                                              AppState
                                                                  .instance
                                                                  .currentUser
                                                                  ?.mid) {
                                                            return;
                                                          }
                                                          AppNavigator
                                                              .openDirectChat(
                                                            context,
                                                            mid: info.mid,
                                                            name: displayName,
                                                            avatar: info.face,
                                                          );
                                                        },
                                                        icon:
                                                            BiliMessageEnvelopeIcon(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurface,
                                                          size: 16,
                                                        ),
                                                        label:
                                                            const Text('发私信'),
                                                      ),
                                                    ),
                                                    _SpaceFollowButton(
                                                      following: _following,
                                                      followerCount:
                                                          displayFollowers,
                                                      onToggleFollow:
                                                          _toggleFollow,
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            16,
                                            14,
                                            16,
                                            4,
                                          ),
                                          child: Row(
                                            children: [
                                              Text(
                                                isSelf
                                                    ? '我的视频 ($_total)'
                                                    : 'TA 的视频 ($_total)',
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w700,
                                                  fontFeatures: [
                                                    FontFeature
                                                        .tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 16),
                                              ChoiceChip(
                                                label: const Text('最新发布'),
                                                selected: _order == 'pubdate',
                                                onSelected: (_) {
                                                  if (_order != 'pubdate') {
                                                    setState(() {
                                                      _order = 'pubdate';
                                                    });
                                                    _loadVideos();
                                                  }
                                                },
                                              ),
                                              const SizedBox(width: 8),
                                              ChoiceChip(
                                                label: const Text('最多播放'),
                                                selected: _order == 'click',
                                                onSelected: (_) {
                                                  if (_order != 'click') {
                                                    setState(() {
                                                      _order = 'click';
                                                    });
                                                    _loadVideos();
                                                  }
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (_videos.isEmpty && !_loadingMore)
                                    const SliverToBoxAdapter(
                                      child: Padding(
                                        padding:
                                            EdgeInsets.symmetric(vertical: 32),
                                        child: BiliEmptyStateIllustration(
                                          type: BiliEmptyIllustrationType.empty,
                                          message: '暂无投稿视频',
                                        ),
                                      ),
                                    )
                                  else
                                    SliverPadding(
                                      padding: const EdgeInsets.all(16),
                                      sliver: SliverGrid(
                                        delegate: SliverChildBuilderDelegate(
                                          (context, index) {
                                            final v = _videos[index];
                                            return VideoCard(
                                              video: v,
                                              onTap: () =>
                                                  AppNavigator.openVideo(
                                                context,
                                                bvid: v.bvid,
                                                aid: v.aid,
                                                title: v.title,
                                                cover: v.cover,
                                              ),
                                            );
                                          },
                                          childCount: _videos.length,
                                        ),
                                        gridDelegate:
                                            SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: cols,
                                          mainAxisSpacing: 18,
                                          crossAxisSpacing: 16,
                                          childAspectRatio:
                                              calcVideoCardAspectRatio(
                                            constraints.maxWidth,
                                            cols,
                                            horizontalPadding: 32.0,
                                            textScale: textScale,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (_hasMore && _videos.length < _total)
                                    SliverToBoxAdapter(
                                      child: Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 24),
                                        child: Center(
                                          child: _loadingMore
                                              ? const BiliTvLoadingIndicator(
                                                  size: 26,
                                                )
                                              : TextButton.icon(
                                                  onPressed: () => _loadVideos(
                                                    append: true,
                                                  ),
                                                  icon: const Icon(
                                                    Icons.expand_more,
                                                  ),
                                                  label: const Text('加载更多视频'),
                                                ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                        Positioned(
                          right: 20,
                          bottom: 20,
                          child: BiliBackToTopButton(
                            controller: _scrollController,
                          ),
                        ),
                      ],
                    );
                  },
                ),
    );
  }
}

class _SpaceFollowButton extends StatefulWidget {
  final bool following;
  final int followerCount;
  final VoidCallback onToggleFollow;

  const _SpaceFollowButton({
    required this.following,
    required this.followerCount,
    required this.onToggleFollow,
  });

  @override
  State<_SpaceFollowButton> createState() => _SpaceFollowButtonState();
}

class _SpaceFollowButtonState extends State<_SpaceFollowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final animDuration = BiliMotion.resolveDuration(context, BiliMotion.press);

    if (!widget.following) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: BiliPressScale(
          semanticLabel:
              '关注，当前粉丝 ${FormatUtils.formatCount(widget.followerCount)}',
          onTap: widget.onToggleFollow,
          child: AnimatedContainer(
            duration: animDuration,
            curve: BiliMotion.easeOutExpo,
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: _hovered ? BiliTheme.biliBlueHover : BiliTheme.biliBlue,
              borderRadius: BorderRadius.circular(BiliTheme.rSm),
            ),
            alignment: Alignment.center,
            child: Text(
              '+ 关注 ${FormatUtils.formatCount(widget.followerCount)}',
              style: BiliTheme.textStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: BiliOriginMenuButton<String>(
        tooltip: '关注选项',
        minWidth: 132,
        items: const [
          BiliOriginMenuItem<String>(
            value: 'unfollow',
            label: '取消关注',
            icon: Icons.person_remove_outlined,
            destructive: true,
          ),
        ],
        onSelected: (value) {
          if (value == 'unfollow') {
            widget.onToggleFollow();
          }
        },
        child: AnimatedContainer(
          duration: animDuration,
          curve: BiliMotion.easeOutExpo,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: _hovered
                ? theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.85)
                : theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(BiliTheme.rSm),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '已关注',
                style: BiliTheme.textStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: _hovered
                      ? theme.colorScheme.onSurface
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: _hovered
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
