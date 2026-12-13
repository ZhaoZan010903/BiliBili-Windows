import 'package:material_ui/material_ui.dart';
import '../../core/api/user_api.dart';
import '../../core/constants/bili_constants.dart';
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
import '../../widgets/bili_skeleton.dart';
import '../../widgets/video_card.dart';
import '../auth/qr_login_dialog.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _activeTabIndex = 0;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 5,
      vsync: this,
      animationDuration: const Duration(milliseconds: 200),
    )..addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (_tabController.index != _activeTabIndex && mounted) {
      setState(() => _activeTabIndex = _tabController.index);
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<BiliUser?>(
      valueListenable: AppState.instance.authNotifier,
      builder: (context, user, _) {
        final mid = user?.mid ?? 0;
        return Column(
          children: [
            // User Header Card
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
              color: theme.colorScheme.surface,
              child: user == null
                  ? Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: BiliTheme.biliPink.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: BiliTheme.biliPink.withValues(alpha: 0.25),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: const BiliTvMark(
                            size: 27,
                            color: BiliTheme.biliPink,
                          ),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '未登录哔哩哔哩账号',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                '扫码登录后即可同步观看历史、收藏夹、稍后再看、关注与大会员画质',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton.icon(
                          onPressed: () => QrLoginDialog.show(context),
                          icon: const Icon(Icons.qr_code_scanner, size: 18),
                          label: const Text('扫码登录'),
                        ),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        BiliAvatar(
                          url: user.face,
                          radius: 30,
                          onTap: () => AppNavigator.openSpace(
                            context,
                            user.mid,
                            uname: user.uname,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      FormatUtils.safeText(
                                        user.uname,
                                        '用户 ${user.mid}',
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: user.isVip
                                            ? BiliTheme.biliPink
                                            : null,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  BiliLevelBadge(level: user.level),
                                  if (user.isVip) ...[
                                    const SizedBox(width: 6),
                                    BiliVipBadge(label: user.vipLabel),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 16,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    '硬币 ${FormatUtils.formatCoinBalance(user.money)}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '关注 ${FormatUtils.formatCount(user.following)}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '粉丝 ${FormatUtils.formatCount(user.follower)}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '动态 ${FormatUtils.formatCount(user.dynamicCount)}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          flex: 0,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.end,
                            children: [
                              OutlinedButton(
                                onPressed: () => AppNavigator.openSpace(
                                  context,
                                  user.mid,
                                  uname: user.uname,
                                ),
                                child: const Text('个人空间'),
                              ),
                              TextButton.icon(
                                onPressed: _loggingOut
                                    ? null
                                    : () async {
                                        setState(() => _loggingOut = true);
                                        try {
                                          await AppState.instance.logout();
                                        } finally {
                                          if (mounted) {
                                            setState(() => _loggingOut = false);
                                          }
                                        }
                                      },
                                icon: const Icon(Icons.logout, size: 17),
                                label: Text(_loggingOut ? '正在退出...' : '退出登录'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
            Container(
              color: theme.colorScheme.surface,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: const [
                  Tab(text: '历史记录'),
                  Tab(text: '稍后再看'),
                  Tab(text: '我的收藏'),
                  Tab(text: '我的关注'),
                  Tab(text: '应用设置'),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  TickerMode(
                    enabled: _activeTabIndex == 0,
                    child: _HistoryTab(key: ValueKey('history_$mid')),
                  ),
                  TickerMode(
                    enabled: _activeTabIndex == 1,
                    child: _WatchLaterTab(key: ValueKey('watch_later_$mid')),
                  ),
                  TickerMode(
                    enabled: _activeTabIndex == 2,
                    child: _FavoritesTab(key: ValueKey('favorites_$mid')),
                  ),
                  TickerMode(
                    enabled: _activeTabIndex == 3,
                    child: _FollowingsTab(key: ValueKey('followings_$mid')),
                  ),
                  TickerMode(
                    enabled: _activeTabIndex == 4,
                    child: const _SettingsTab(),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LoginRequiredHint extends StatelessWidget {
  final String label;

  const _LoginRequiredHint({required this.label});

  @override
  Widget build(BuildContext context) {
    return BiliEmptyStateIllustration(
      type: BiliEmptyIllustrationType.loginRequired,
      message: '请先登录查看$label',
      actionLabel: '扫码登录',
      onAction: () => QrLoginDialog.show(context),
    );
  }
}

class _TabErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _TabErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return BiliEmptyStateIllustration(
      type: BiliEmptyIllustrationType.networkError,
      message: '加载失败：$message',
      actionLabel: '重试',
      onAction: onRetry,
    );
  }
}

class _HistoryTab extends StatefulWidget {
  const _HistoryTab({super.key});

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scrollController = BiliScrollController();
  final List<VideoItem> _items = [];
  int _lastMid = 0;
  int _max = 0;
  int _viewAt = 0;
  bool _hasMore = true;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _lastMid = AppState.instance.currentMid;
    if (AppState.instance.isLoggedIn) _load(reset: true);
    AppState.instance.authNotifier.addListener(_onAuth);
  }

  @override
  void dispose() {
    AppState.instance.authNotifier.removeListener(_onAuth);
    _scrollController.dispose();
    super.dispose();
  }

  void _onAuth() {
    final nextMid = AppState.instance.currentMid;
    if (nextMid == _lastMid) return;
    _lastMid = nextMid;
    setState(() {
      _items.clear();
      _max = 0;
      _viewAt = 0;
      _hasMore = true;
      _loading = false;
      _loadingMore = false;
      _error = null;
    });
    if (nextMid > 0) _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (!AppState.instance.isLoggedIn) return;
    if (reset && _loading) return;
    if (!reset && (_loading || _loadingMore || !_hasMore)) return;

    final midAtCall = AppState.instance.currentMid;
    setState(() {
      if (reset) {
        _loading = true;
        _loadingMore = false;
        _error = null;
        _items.clear();
        _max = 0;
        _viewAt = 0;
        _hasMore = true;
      } else {
        _loadingMore = true;
      }
    });
    try {
      final res = await UserApi.fetchHistory(max: _max, viewAt: _viewAt);
      if (!mounted || AppState.instance.currentMid != midAtCall) return;
      setState(() {
        _items.addAll(res.items);
        _max = res.max;
        _viewAt = res.viewAt;
        _hasMore = res.hasMore;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || AppState.instance.currentMid != midAtCall) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (reset) _error = FormatUtils.friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!AppState.instance.isLoggedIn) {
      return const _LoginRequiredHint(label: '观看历史');
    }
    if (_items.isEmpty && _loading) {
      return const BiliVideoSkeletonGrid(
        itemCount: 12,
        padding: EdgeInsets.all(16),
      );
    }
    if (_error != null && _items.isEmpty) {
      return _TabErrorView(
        message: _error!,
        onRetry: () => _load(reset: true),
      );
    }
    if (_items.isEmpty) {
      return const BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.empty,
        message: '暂无观看历史',
      );
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return Stack(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
            return Scrollbar(
              controller: _scrollController,
              child: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.all(16),
                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final v = _items[index];
                          return VideoCard(
                            video: v,
                            showProgress: true,
                            onTap: () => AppNavigator.openVideo(
                              context,
                              bvid: v.bvid,
                              aid: v.aid,
                              cid: v.cid,
                              title: v.title,
                              cover: v.cover,
                            ),
                            onUpTap: () => AppNavigator.openSpace(
                              context,
                              v.ownerMid,
                              uname: v.ownerName,
                            ),
                          );
                        },
                        childCount: _items.length,
                      ),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisSpacing: 18,
                        crossAxisSpacing: 16,
                        childAspectRatio: calcVideoCardAspectRatio(
                          constraints.maxWidth,
                          cols,
                          horizontalPadding: 32.0,
                          textScale: textScale,
                        ),
                      ),
                    ),
                  ),
                  if (_hasMore)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: Center(
                          child: _loadingMore
                              ? const BiliTvLoadingIndicator(size: 26)
                              : TextButton.icon(
                                  onPressed: () => _load(),
                                  icon: const Icon(Icons.expand_more),
                                  label: const Text('加载更早历史'),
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
          child: BiliBackToTopButton(controller: _scrollController),
        ),
      ],
    );
  }
}

class _WatchLaterTab extends StatefulWidget {
  const _WatchLaterTab({super.key});

  @override
  State<_WatchLaterTab> createState() => _WatchLaterTabState();
}

class _WatchLaterTabState extends State<_WatchLaterTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scrollController = BiliScrollController();
  List<VideoItem> _items = [];
  int _lastMid = 0;
  bool _loading = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _lastMid = AppState.instance.currentMid;
    if (AppState.instance.isLoggedIn) _load();
    AppState.instance.authNotifier.addListener(_onAuth);
  }

  @override
  void dispose() {
    AppState.instance.authNotifier.removeListener(_onAuth);
    _scrollController.dispose();
    super.dispose();
  }

  void _onAuth() {
    final nextMid = AppState.instance.currentMid;
    if (nextMid == _lastMid) return;
    _lastMid = nextMid;
    setState(() {
      _items = [];
      _loading = false;
      _error = null;
    });
    if (nextMid > 0) _load();
  }

  Future<void> _load() async {
    if (!AppState.instance.isLoggedIn) return;
    final midAtCall = AppState.instance.currentMid;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await UserApi.fetchWatchLater();
      if (!mounted || AppState.instance.currentMid != midAtCall) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || AppState.instance.currentMid != midAtCall) return;
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!AppState.instance.isLoggedIn) {
      return const _LoginRequiredHint(label: '稍后再看');
    }
    if (_loading) {
      return const BiliVideoSkeletonGrid(
        itemCount: 12,
        padding: EdgeInsets.all(16),
      );
    }
    if (_error != null && _items.isEmpty) {
      return _TabErrorView(message: _error!, onRetry: _load);
    }
    if (_items.isEmpty) {
      return const BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.empty,
        message: '稍后再看列表为空',
        subtitle: '在视频卡片右上角点击「稍后再看」即可添加',
      );
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return Stack(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
            return Scrollbar(
              controller: _scrollController,
              child: GridView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 18,
                  crossAxisSpacing: 16,
                  childAspectRatio: calcVideoCardAspectRatio(
                    constraints.maxWidth,
                    cols,
                    horizontalPadding: 32.0,
                    textScale: textScale,
                  ),
                ),
                itemCount: _items.length,
                itemBuilder: (context, index) {
                  final v = _items[index];
                  return VideoCard(
                    video: v,
                    onTap: () => AppNavigator.openVideo(
                      context,
                      bvid: v.bvid,
                      aid: v.aid,
                      cid: v.cid,
                      title: v.title,
                      cover: v.cover,
                    ),
                    onUpTap: () => AppNavigator.openSpace(
                      context,
                      v.ownerMid,
                      uname: v.ownerName,
                    ),
                  );
                },
              ),
            );
          },
        ),
        Positioned(
          right: 20,
          bottom: 20,
          child: BiliBackToTopButton(controller: _scrollController),
        ),
      ],
    );
  }
}

class _FavoritesTab extends StatefulWidget {
  const _FavoritesTab({super.key});

  @override
  State<_FavoritesTab> createState() => _FavoritesTabState();
}

class _FavoritesTabState extends State<_FavoritesTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _folderScrollController = BiliScrollController();
  final ScrollController _gridScrollController = BiliScrollController();
  List<FavFolder> _folders = [];
  int? _activeFolderId;
  List<VideoItem> _items = [];
  int _lastMid = 0;
  int _folderLoadSeq = 0;
  bool _loading = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _lastMid = AppState.instance.currentMid;
    if (AppState.instance.isLoggedIn) _loadFolders();
    AppState.instance.authNotifier.addListener(_onAuth);
  }

  @override
  void dispose() {
    AppState.instance.authNotifier.removeListener(_onAuth);
    _folderScrollController.dispose();
    _gridScrollController.dispose();
    super.dispose();
  }

  void _onAuth() {
    final nextMid = AppState.instance.currentMid;
    if (nextMid == _lastMid) return;
    _lastMid = nextMid;
    _folderLoadSeq++;
    setState(() {
      _folders = [];
      _activeFolderId = null;
      _items = [];
      _loading = false;
      _error = null;
    });
    if (nextMid > 0) _loadFolders();
  }

  Future<void> _loadFolders() async {
    final user = AppState.instance.currentUser;
    if (user == null) return;
    final midAtCall = user.mid;
    final seq = ++_folderLoadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final folders = await UserApi.fetchFavFolders(user.mid);
      if (!mounted ||
          seq != _folderLoadSeq ||
          AppState.instance.currentMid != midAtCall) {
        return;
      }
      setState(() {
        _folders = folders;
        _activeFolderId = folders.isNotEmpty ? folders.first.id : null;
      });
      if (_activeFolderId != null) {
        await _loadFolderItems(_activeFolderId!);
      } else {
        setState(() => _loading = false);
      }
    } catch (e) {
      if (!mounted ||
          seq != _folderLoadSeq ||
          AppState.instance.currentMid != midAtCall) {
        return;
      }
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e);
      });
    }
  }

  Future<void> _loadFolderItems(int mediaId) async {
    final midAtCall = AppState.instance.currentMid;
    final seq = ++_folderLoadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await UserApi.fetchFavFolderItems(mediaId: mediaId);
      if (!mounted ||
          seq != _folderLoadSeq ||
          _activeFolderId != mediaId ||
          AppState.instance.currentMid != midAtCall) {
        return;
      }
      setState(() {
        _items = res.items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted ||
          seq != _folderLoadSeq ||
          _activeFolderId != mediaId ||
          AppState.instance.currentMid != midAtCall) {
        return;
      }
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!AppState.instance.isLoggedIn) {
      return const _LoginRequiredHint(label: '我的收藏');
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return Column(
      children: [
        if (_folders.isNotEmpty)
          SizedBox(
            height: 50,
            child: ListView.separated(
              controller: _folderScrollController,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: _folders.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final f = _folders[index];
                final selected = f.id == _activeFolderId;
                return ChoiceChip(
                  label: Text(
                    '${f.title} (${f.mediaCount})',
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  selected: selected,
                  onSelected: (_) {
                    if (!selected) {
                      setState(() => _activeFolderId = f.id);
                      _loadFolderItems(f.id);
                    }
                  },
                );
              },
            ),
          ),
        Expanded(
          child: _loading
              ? const BiliVideoSkeletonGrid(
                  itemCount: 12,
                  padding: EdgeInsets.all(16),
                )
              : _error != null && _items.isEmpty
                  ? _TabErrorView(
                      message: _error!,
                      onRetry: () {
                        if (_activeFolderId != null) {
                          _loadFolderItems(_activeFolderId!);
                        } else {
                          _loadFolders();
                        }
                      },
                    )
                  : _items.isEmpty
                      ? const BiliEmptyStateIllustration(
                          type: BiliEmptyIllustrationType.empty,
                          message: '该收藏夹暂无视频',
                        )
                      : Stack(
                          children: [
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final cols = calcVideoGridCrossAxisCount(
                                  constraints.maxWidth,
                                );
                                return Scrollbar(
                                  controller: _gridScrollController,
                                  child: GridView.builder(
                                    controller: _gridScrollController,
                                    padding: const EdgeInsets.all(16),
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
                                    itemCount: _items.length,
                                    itemBuilder: (context, index) {
                                      final v = _items[index];
                                      return VideoCard(
                                        video: v,
                                        onTap: () => AppNavigator.openVideo(
                                          context,
                                          bvid: v.bvid,
                                          aid: v.aid,
                                          title: v.title,
                                          cover: v.cover,
                                        ),
                                        onUpTap: () => AppNavigator.openSpace(
                                          context,
                                          v.ownerMid,
                                          uname: v.ownerName,
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                            Positioned(
                              right: 20,
                              bottom: 20,
                              child: BiliBackToTopButton(
                                controller: _gridScrollController,
                              ),
                            ),
                          ],
                        ),
        ),
      ],
    );
  }
}

class _FollowingsTab extends StatefulWidget {
  const _FollowingsTab({super.key});

  @override
  State<_FollowingsTab> createState() => _FollowingsTabState();
}

class _FollowingsTabState extends State<_FollowingsTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scrollController = BiliScrollController();
  List<BiliRelationUser> _users = [];
  int _lastMid = 0;
  bool _loading = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _lastMid = AppState.instance.currentMid;
    if (AppState.instance.isLoggedIn) _load();
    AppState.instance.authNotifier.addListener(_onAuth);
  }

  @override
  void dispose() {
    AppState.instance.authNotifier.removeListener(_onAuth);
    _scrollController.dispose();
    super.dispose();
  }

  void _onAuth() {
    final nextMid = AppState.instance.currentMid;
    if (nextMid == _lastMid) return;
    _lastMid = nextMid;
    setState(() {
      _users = [];
      _loading = false;
      _error = null;
    });
    if (nextMid > 0) _load();
  }

  Future<void> _load() async {
    final user = AppState.instance.currentUser;
    if (user == null) return;
    final midAtCall = user.mid;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await UserApi.fetchFollowings(mid: user.mid);
      if (!mounted || AppState.instance.currentMid != midAtCall) return;
      setState(() {
        _users = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || AppState.instance.currentMid != midAtCall) return;
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!AppState.instance.isLoggedIn) {
      return const _LoginRequiredHint(label: '关注列表');
    }
    if (_loading) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: const BiliListSkeleton(
            itemCount: 6,
            padding: EdgeInsets.all(16),
            avatarSize: 44,
          ),
        ),
      );
    }
    if (_error != null && _users.isEmpty) {
      return _TabErrorView(message: _error!, onRetry: _load);
    }
    if (_users.isEmpty) {
      return const BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.empty,
        message: '暂无关注的 UP 主',
      );
    }

    return Scrollbar(
      controller: _scrollController,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView.separated(
            controller: _scrollController,
            padding: const EdgeInsets.all(16),
            itemCount: _users.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final u = _users[index];
              return Card(
                child: ListTile(
                  leading: BiliAvatar(url: u.face, radius: 22),
                  title: Text(
                    FormatUtils.safeText(u.uname, 'UP 主'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    FormatUtils.safeText(u.sign, '这个人很懒，什么都没有写'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      AppNavigator.openSpace(context, u.mid, uname: u.uname),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SettingsTab extends StatefulWidget {
  const _SettingsTab();

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  final ScrollController _scrollController = BiliScrollController();
  late final Listenable _settingsListenable;

  static const List<(List<String>, String)> _shortcuts = [
    (['Space'], '播放 / 暂停'),
    (['←', '→'], '快退 / 快进 5 秒'),
    (['长按 →'], '按住 2x 倍速播放'),
    (['↑', '↓'], '调节音量 ±5%'),
    (['F', 'W', 'T'], '全屏 / 网页全屏 / 宽屏'),
    (['D', 'C', 'M'], '弹幕 / 字幕 / 静音'),
    (['Q'], '长按一键三连'),
    (['[', ']'], '上一P / 下一P'),
    ([',', '.'], '逐帧后退 / 前进'),
    (['S'], '保存当前画面截图'),
    (['Ctrl', 'K'], '快速聚焦全局搜索'),
    (['?'], '打开快捷键帮助面板'),
  ];

  @override
  void initState() {
    super.initState();
    _settingsListenable = Listenable.merge([
      AppState.instance.themeNotifier,
      AppState.instance.danmakuNotifier,
      AppState.instance,
    ]);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settingsListenable,
      builder: (context, _) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final state = AppState.instance;
        final dm = state.danmakuSettings;
        final qualityLabel = BiliConstants.qualityLabels[state.defaultQuality] ??
            '画质 ${state.defaultQuality}';

        return Scrollbar(
          controller: _scrollController,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.all(20),
                children: [
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: Icon(
                            state.isDark
                                ? Icons.dark_mode_outlined
                                : Icons.light_mode_outlined,
                          ),
                          title: const Text('外观模式'),
                          subtitle: Text(
                            state.isDark ? '当前：深色模式（夜间护眼）' : '当前：浅色模式（简洁纯白）',
                          ),
                          trailing: SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(
                                value: false,
                                icon: Icon(Icons.light_mode_outlined, size: 16),
                                label: Text('浅色'),
                              ),
                              ButtonSegment(
                                value: true,
                                icon: Icon(Icons.dark_mode_outlined, size: 16),
                                label: Text('深色'),
                              ),
                            ],
                            selected: {state.isDark},
                            onSelectionChanged: (set) =>
                                state.setDarkMode(set.first),
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.format_size_rounded),
                          title: const Text('界面字号缩放'),
                          subtitle: const Text('调节全局标题与正文字号大小'),
                          trailing: SegmentedButton<double>(
                            segments: const [
                              ButtonSegment(value: 0.94, label: Text('紧凑')),
                              ButtonSegment(value: 1.0, label: Text('标准')),
                              ButtonSegment(value: 1.08, label: Text('舒适')),
                            ],
                            selected: {
                              state.fontScale < 0.97
                                  ? 0.94
                                  : (state.fontScale > 1.04 ? 1.08 : 1.0),
                            },
                            onSelectionChanged: (set) =>
                                state.setFontScale(set.first),
                          ),
                        ),
                        const Divider(height: 1),
                        const _MotionSettings(),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.high_quality_outlined),
                          title: const Text('默认偏好画质'),
                          subtitle: const Text('实际画质受当前登录账号权限及片源支持决定'),
                          trailing: BiliOriginMenuButton<int>(
                            minWidth: 168,
                            maxHeight: 360,
                            tooltip: '选择默认偏好画质',
                            items: [
                              for (final entry
                                  in BiliConstants.qualityLabels.entries)
                                BiliOriginMenuItem<int>(
                                  value: entry.key,
                                  label: entry.value,
                                  selected: entry.key == state.defaultQuality,
                                ),
                            ],
                            onSelected: (qn) => state.setDefaultQuality(qn),
                            child: Container(
                              height: 34,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? BiliTheme.darkFill
                                    : BiliTheme.lightFill,
                                borderRadius:
                                    BorderRadius.circular(BiliTheme.rSm),
                                border: Border.all(
                                  color: theme.dividerColor
                                      .withValues(alpha: 0.8),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    qualityLabel,
                                    style: BiliTheme.textStyle(
                                      fontSize: 12.5,
                                      color: theme.colorScheme.onSurface,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 16,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        SwitchListTile(
                          secondary: BiliDanmakuToggleIcon(
                            enabled: dm.enabled,
                            color: theme.colorScheme.onSurfaceVariant,
                            size: 20,
                          ),
                          title: const Text('默认开启弹幕'),
                          value: dm.enabled,
                          onChanged: (v) => state.updateDanmakuSettings(
                            dm.copyWith(enabled: v),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.keyboard_outlined,
                                size: 18,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                '播放器与全局快捷键',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final twoCol = constraints.maxWidth >= 500 * MediaQuery.textScalerOf(context).scale(1);
                              final itemWidth = twoCol
                                  ? (constraints.maxWidth - 16) / 2
                                  : constraints.maxWidth;
                              return Wrap(
                                spacing: 16,
                                runSpacing: 10,
                                children: [
                                  for (final item in _shortcuts)
                                    SizedBox(
                                      width: itemWidth,
                                      child: Row(
                                        children: [
                                          for (int i = 0;
                                              i < item.$1.length;
                                              i++) ...[
                                            if (i > 0)
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 3,
                                                ),
                                                child: Text(
                                                  item.$1.first == 'Ctrl'
                                                      ? '+'
                                                      : '/',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: theme.colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                                ),
                                              ),
                                            _KeycapBadge(label: item.$1[i]),
                                          ],
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              item.$2,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: BiliTheme.textStyle(
                                                fontSize: 12.5,
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MotionSettings extends StatefulWidget {
  const _MotionSettings();

  @override
  State<_MotionSettings> createState() => _MotionSettingsState();
}

class _MotionSettingsState extends State<_MotionSettings> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() => setState(() {});

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final reduced = BiliMotion.reduceMotion(context);
    final hz = View.of(context).display.refreshRate;
    final frequency = hz.isFinite && hz > 0 ? ' · ${hz.round()} Hz' : '';
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.monitor_rounded),
          title: const Text('界面刷新率'),
          subtitle: const Text('跟随显示器，静止时按需绘制'),
          trailing: Text(
            '自适应$frequency',
            style: BiliTheme.textStyle(
              color: Theme.of(context).colorScheme.primary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const Divider(height: 1),
        SwitchListTile(
          secondary: const Icon(Icons.mouse_outlined),
          title: const Text('平滑滚动'),
          subtitle: Text(reduced ? '减少动态效果时暂停' : '滚轮平滑减速，触控板和拖动保持跟手'),
          value: !reduced && state.smoothWheel,
          onChanged: reduced ? null : state.setSmoothWheel,
        ),
        const Divider(height: 1),
        SwitchListTile(
          secondary: const Icon(Icons.motion_photos_off_outlined),
          title: const Text('减少动态效果'),
          subtitle: Text(reduced && !state.reduceMotion
              ? 'Windows 已关闭动画效果'
              : '简化页面切换、按压和卡片动画'),
          value: state.reduceMotion,
          onChanged: state.setReduceMotion,
        ),
      ],
    );
  }
}

class _KeycapBadge extends StatelessWidget {
  final String label;

  const _KeycapBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      constraints: const BoxConstraints(minWidth: 24),
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDark ? BiliTheme.darkFill : BiliTheme.lightBg,
        borderRadius: BorderRadius.circular(BiliTheme.rXs),
        border: Border.all(
          color: isDark ? BiliTheme.darkDivider : BiliTheme.lightBorderBold,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.08),
            offset: const Offset(0, 1),
            blurRadius: 0,
          ),
        ],
      ),
      child: Text(
        label,
        style: BiliTheme.textStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurface,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
