import 'package:material_ui/material_ui.dart';
import '../../core/api/feed_api.dart';
import '../../core/constants/bili_constants.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_icons.dart';
import '../../widgets/bili_skeleton.dart';
import '../../widgets/video_card.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _activeTabIndex = 0;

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
    if (_activeTabIndex != _tabController.index && mounted) {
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
    return Column(
      children: [
        Container(
          height: 48,
          // 10px container padding + 14px tab labelPadding = 24px optical left edge
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border(
              bottom: BorderSide(
                color: theme.dividerColor.withValues(alpha: 0.5),
              ),
            ),
          ),
          alignment: Alignment.centerLeft,
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: const EdgeInsets.symmetric(horizontal: 14),
            tabs: const [
              Tab(text: '推荐'),
              Tab(text: '热门'),
              Tab(text: '排行榜'),
              Tab(text: '番剧影视'),
              Tab(text: '直播'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              TickerMode(
                enabled: _activeTabIndex == 0,
                child: const _RecommendTab(),
              ),
              TickerMode(
                enabled: _activeTabIndex == 1,
                child: const _PopularTab(),
              ),
              TickerMode(
                enabled: _activeTabIndex == 2,
                child: const _RankingTab(),
              ),
              TickerMode(
                enabled: _activeTabIndex == 3,
                child: const _BangumiTab(),
              ),
              TickerMode(
                enabled: _activeTabIndex == 4,
                child: const _LiveTab(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RecommendTab extends StatefulWidget {
  const _RecommendTab();

  @override
  State<_RecommendTab> createState() => _RecommendTabState();
}

class _RecommendTabState extends State<_RecommendTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scrollController = ScrollController();
  final List<VideoItem> _items = [];
  bool _loading = true;
  bool _requestInFlight = false;
  bool _loadingMore = false;
  bool _didInitialAnimate = false;
  int _loadSeq = 0;
  int _freshIdx = 1;
  int? _lastAuthMid;
  double _refreshTurns = 0;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _lastAuthMid = AppState.instance.currentUser?.mid;
    AppState.instance.authNotifier.addListener(_onAuthChanged);
    _scrollController.addListener(_onScroll);
    _loadRecommend(isRefresh: false);
  }

  @override
  void dispose() {
    AppState.instance.authNotifier.removeListener(_onAuthChanged);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onAuthChanged() {
    final nextMid = AppState.instance.currentUser?.mid;
    if (nextMid == _lastAuthMid) return;
    _lastAuthMid = nextMid;
    _freshIdx = 1;
    _loadRecommend(isRefresh: false, force: true);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 320 &&
        !_loadingMore &&
        !_loading &&
        !_requestInFlight) {
      _loadMore();
    }
  }

  Future<void> _loadRecommend({
    required bool isRefresh,
    bool force = false,
  }) async {
    if (!force && _requestInFlight) return;
    final seq = ++_loadSeq;
    final targetIdx = isRefresh ? _freshIdx : 1;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _requestInFlight = true;
      _didInitialAnimate = false;
      _error = null;
    });
    try {
      final list =
          await FeedApi.fetchRecommend(freshIdx: targetIdx, pageSize: 24);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _items
          ..clear()
          ..addAll(list);
        _loading = false;
        _requestInFlight = false;
        _freshIdx = targetIdx + 1;
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      if (list.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && seq == _loadSeq) {
            _didInitialAnimate = true;
          }
        });
      }
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _requestInFlight = false;
        _error = FormatUtils.friendlyError(e);
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _requestInFlight) return;
    final seq = _loadSeq;
    final targetIdx = _freshIdx;
    setState(() => _loadingMore = true);
    try {
      final list =
          await FeedApi.fetchRecommend(freshIdx: targetIdx, pageSize: 20);
      if (!mounted || seq != _loadSeq) return;
      final existing = _items.map((e) => e.bvid).toSet();
      final dedup = list.where((e) => existing.add(e.bvid)).toList();
      setState(() {
        _items.addAll(dedup);
        _freshIdx = targetIdx + 1;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final reduce = BiliMotion.reduceMotion(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final swapIn = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 180),
    );
    final swapOut = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 120),
    );

    Widget body;
    if (_loading) {
      body = const BiliVideoSkeletonGrid(
        key: ValueKey('rec_skeleton'),
        itemCount: 12,
        padding: EdgeInsets.fromLTRB(24, 16, 24, 16),
      );
    } else if (_error != null && _items.isEmpty) {
      body = _ErrorRetryView(
        key: const ValueKey('rec_error'),
        message: _error!,
        onRetry: () => _loadRecommend(isRefresh: false),
      );
    } else {
      body = LayoutBuilder(
        key: ValueKey('rec_grid_$_loadSeq'),
        builder: (context, constraints) {
          final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
          return Scrollbar(
            controller: _scrollController,
            child: RefreshIndicator(
              onRefresh: () => _loadRecommend(isRefresh: true),
              child: CustomScrollView(
                controller: _scrollController,
                scrollCacheExtent: const ScrollCacheExtent.pixels(700),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final video = _items[index];
                          return BiliStaggerItem(
                            index: index,
                            enabled: !_didInitialAnimate,
                            child: VideoCard(
                              video: video,
                              onTap: () => AppNavigator.openVideo(
                                context,
                                bvid: video.bvid,
                                aid: video.aid,
                                cid: video.cid,
                                title: video.title,
                                cover: video.cover,
                              ),
                              onUpTap: () => AppNavigator.openSpace(
                                context,
                                video.ownerMid,
                                uname: video.ownerName,
                              ),
                            ),
                          );
                        },
                        childCount: _items.length,
                      ),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisSpacing: 20,
                        crossAxisSpacing: 16,
                        childAspectRatio: calcVideoCardAspectRatio(
                          constraints.maxWidth,
                          cols,
                          horizontalPadding: 48.0,
                          textScale: textScale,
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: BiliMotion.resolveDuration(
                            context,
                            BiliMotion.hover,
                          ),
                          switchInCurve: BiliMotion.easeOutExpo,
                          switchOutCurve: BiliMotion.easeOutExit,
                          child: _loadingMore
                              ? const KeyedSubtree(
                                  key: ValueKey('rec_loading'),
                                  child: BiliTvLoadingIndicator(size: 26),
                                )
                              : TextButton.icon(
                                  key: const ValueKey('rec_more'),
                                  onPressed: _loadMore,
                                  icon: const Icon(Icons.expand_more),
                                  label: const Text('加载更多推荐'),
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    return Stack(
      children: [
        AnimatedSwitcher(
          duration: swapIn,
          reverseDuration: swapOut,
          switchInCurve: BiliMotion.easeOutExpo,
          switchOutCurve: BiliMotion.easeOutExit,
          child: body,
        ),
        // Official Bilibili right-edge floating tool stack (回到顶部 + 40px vertical 换一换)
        Positioned(
          right: 20,
          bottom: 20,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BiliBackToTopButton(controller: _scrollController),
              const SizedBox(height: 8),
              _FloatingRefreshButton(
                enabled: !_loading,
                turns: reduce ? 0 : _refreshTurns,
                onTap: () {
                  if (!reduce) {
                    setState(() => _refreshTurns += 1.0);
                  }
                  _loadRecommend(isRefresh: true);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FloatingRefreshButton extends StatefulWidget {
  final bool enabled;
  final double turns;
  final VoidCallback onTap;

  const _FloatingRefreshButton({
    required this.enabled,
    required this.turns,
    required this.onTap,
  });

  @override
  State<_FloatingRefreshButton> createState() => _FloatingRefreshButtonState();
}

class _FloatingRefreshButtonState extends State<_FloatingRefreshButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final activeHover = _hovered && widget.enabled;
    final fg = activeHover ? primary : theme.colorScheme.onSurface;

    return BiliTooltip(
      message: '换一换',
      preferBelow: false,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: BiliPressScale(
          semanticLabel: '换一换',
          enabled: widget.enabled,
          onTap: widget.enabled ? widget.onTap : null,
          child: AnimatedContainer(
            duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
            curve: BiliMotion.easeOutExpo,
            width: 40,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: activeHover
                  ? (isDark ? BiliTheme.darkFill : BiliTheme.lightBg)
                  : (isDark ? BiliTheme.darkCard : BiliTheme.lightCanvas),
              borderRadius: BorderRadius.circular(BiliTheme.rMd),
              border: Border.all(
                color: activeHover
                    ? primary.withValues(alpha: 0.48)
                    : (isDark ? BiliTheme.darkDivider : BiliTheme.lightDivider),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: activeHover
                        ? (isDark ? 0.42 : 0.13)
                        : (isDark ? 0.30 : 0.08),
                  ),
                  blurRadius: activeHover ? 14 : 10,
                  offset: Offset(0, activeHover ? 4 : 3),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedRotation(
                  turns: widget.turns,
                  duration: BiliMotion.resolveDuration(
                    context,
                    const Duration(milliseconds: 250),
                  ),
                  curve: BiliMotion.easeOutExpo,
                  child: BiliRefreshVectorIcon(
                    color: fg,
                    size: 15,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '换\n一\n换',
                  textAlign: TextAlign.center,
                  style: BiliTheme.textStyle(
                    fontSize: 11,
                    height: 1.2,
                    fontWeight: FontWeight.w400,
                    color: fg,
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

class _PopularTab extends StatefulWidget {
  const _PopularTab();

  @override
  State<_PopularTab> createState() => _PopularTabState();
}

class _PopularTabState extends State<_PopularTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _chipScrollController = ScrollController();
  final ScrollController _scrollController = ScrollController();
  int _subMode = 0; // 0: 综合热门, 1: 每周必看, 2: 入站必刷
  String _weeklyLabel = '每周必看';
  final List<VideoItem> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _didInitialAnimate = false;
  int _loadSeq = 0;
  int _page = 1;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _chipScrollController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool append = false}) async {
    if (append && (_loading || _loadingMore)) return;
    final targetPage = append ? _page + 1 : 1;
    final mode = _subMode;
    final seq = append ? _loadSeq : ++_loadSeq;
    if (!append) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _didInitialAnimate = false;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      List<VideoItem> list;
      String? nextWeeklyLabel;
      if (mode == 0) {
        list = await FeedApi.fetchPopular(page: targetPage, pageSize: 24);
      } else if (mode == 1) {
        final weekly = await FeedApi.fetchWeeklyLatest();
        nextWeeklyLabel = FormatUtils.safeText(weekly.label, '每周必看');
        list = weekly.list;
      } else {
        list = await FeedApi.fetchPrecious();
      }
      if (!mounted || seq != _loadSeq || mode != _subMode) return;
      setState(() {
        if (nextWeeklyLabel != null) {
          _weeklyLabel = nextWeeklyLabel;
        }
        if (!append) {
          _items
            ..clear()
            ..addAll(list);
        } else {
          final existing = _items.map((e) => e.bvid).toSet();
          _items.addAll(list.where((e) => existing.add(e.bvid)));
        }
        _page = targetPage;
        _loading = false;
        _loadingMore = false;
      });
      if (!append) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
        if (list.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && seq == _loadSeq) {
              _didInitialAnimate = true;
            }
          });
        }
      }
    } catch (e) {
      if (!mounted || seq != _loadSeq || mode != _subMode) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (!append) {
          _error = FormatUtils.friendlyError(e);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final swapIn = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 180),
    );
    final swapOut = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 120),
    );

    Widget content;
    if (_loading) {
      content = const BiliVideoSkeletonGrid(
        key: ValueKey('pop_skeleton'),
        itemCount: 12,
        padding: EdgeInsets.fromLTRB(24, 12, 24, 16),
      );
    } else if (_error != null && _items.isEmpty) {
      content = _ErrorRetryView(
        key: const ValueKey('pop_error'),
        message: _error!,
        onRetry: _loadData,
      );
    } else {
      content = LayoutBuilder(
        key: ValueKey('pop_grid_${_subMode}_$_loadSeq'),
        builder: (context, constraints) {
          final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
          return Scrollbar(
            controller: _scrollController,
            child: CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final video = _items[index];
                        return BiliStaggerItem(
                          index: index,
                          enabled: !_didInitialAnimate,
                          child: VideoCard(
                            video: video,
                            onTap: () => AppNavigator.openVideo(
                              context,
                              bvid: video.bvid,
                              aid: video.aid,
                              cid: video.cid,
                              title: video.title,
                              cover: video.cover,
                            ),
                            onUpTap: () => AppNavigator.openSpace(
                              context,
                              video.ownerMid,
                              uname: video.ownerName,
                            ),
                          ),
                        );
                      },
                      childCount: _items.length,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 20,
                      crossAxisSpacing: 16,
                      childAspectRatio: calcVideoCardAspectRatio(
                        constraints.maxWidth,
                        cols,
                        horizontalPadding: 48.0,
                        textScale: textScale,
                      ),
                    ),
                  ),
                ),
                if (_subMode == 0)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: BiliMotion.resolveDuration(
                            context,
                            BiliMotion.hover,
                          ),
                          switchInCurve: BiliMotion.easeOutExpo,
                          switchOutCurve: BiliMotion.easeOutExit,
                          child: _loadingMore
                              ? const KeyedSubtree(
                                  key: ValueKey('pop_loading'),
                                  child: BiliTvLoadingIndicator(size: 26),
                                )
                              : TextButton.icon(
                                  key: const ValueKey('pop_more'),
                                  onPressed: () => _loadData(append: true),
                                  icon: const Icon(Icons.expand_more),
                                  label: const Text('加载更多热门'),
                                ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 4),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: _chipScrollController,
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('综合热门'),
                        selected: _subMode == 0,
                        onSelected: (_) {
                          if (_subMode != 0) {
                            setState(() => _subMode = 0);
                            _loadData();
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 220),
                          child: Text(
                            _subMode == 1 ? _weeklyLabel : '每周必看',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        selected: _subMode == 1,
                        onSelected: (_) {
                          if (_subMode != 1) {
                            setState(() => _subMode = 1);
                            _loadData();
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('入站必刷'),
                        selected: _subMode == 2,
                        onSelected: (_) {
                          if (_subMode != 2) {
                            setState(() => _subMode = 2);
                            _loadData();
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              BiliTooltip(
                message: '刷新',
                child: BiliPressScale(
                  child: IconButton(
                    icon: BiliRefreshVectorIcon(
                      color: Theme.of(context).colorScheme.onSurface,
                      size: 17,
                    ),
                    onPressed: () => _loadData(),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              AnimatedSwitcher(
                duration: swapIn,
                reverseDuration: swapOut,
                switchInCurve: BiliMotion.easeOutExpo,
                switchOutCurve: BiliMotion.easeOutExit,
                child: content,
              ),
              Positioned(
                right: 20,
                bottom: 20,
                child: BiliBackToTopButton(controller: _scrollController),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RankingTab extends StatefulWidget {
  const _RankingTab();

  @override
  State<_RankingTab> createState() => _RankingTabState();
}

class _RankingTabState extends State<_RankingTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _chipScrollController = ScrollController();
  final ScrollController _scrollController = ScrollController();
  int _selectedRid = 0;
  List<VideoItem> _items = [];
  bool _loading = true;
  bool _didInitialAnimate = false;
  int _loadSeq = 0;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadRanking();
  }

  @override
  void dispose() {
    _chipScrollController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadRanking() async {
    final rid = _selectedRid;
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _didInitialAnimate = false;
      _error = null;
    });
    try {
      final list = await FeedApi.fetchRanking(rid: rid);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _items = list;
        _loading = false;
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      if (list.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && seq == _loadSeq) {
            _didInitialAnimate = true;
          }
        });
      }
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final swapIn = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 180),
    );
    final swapOut = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 120),
    );

    Widget content;
    if (_loading) {
      content = const BiliVideoSkeletonGrid(
        key: ValueKey('rank_skeleton'),
        itemCount: 12,
        padding: EdgeInsets.fromLTRB(24, 12, 24, 24),
      );
    } else if (_error != null && _items.isEmpty) {
      content = _ErrorRetryView(
        key: const ValueKey('rank_error'),
        message: _error!,
        onRetry: _loadRanking,
      );
    } else {
      content = LayoutBuilder(
        key: ValueKey('rank_grid_${_selectedRid}_$_loadSeq'),
        builder: (context, constraints) {
          final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
          return Scrollbar(
            controller: _scrollController,
            child: GridView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisSpacing: 20,
                crossAxisSpacing: 16,
                childAspectRatio: calcVideoCardAspectRatio(
                  constraints.maxWidth,
                  cols,
                  horizontalPadding: 48.0,
                  textScale: textScale,
                ),
              ),
              itemCount: _items.length,
              itemBuilder: (context, index) {
                final video = _items[index];
                return BiliStaggerItem(
                  index: index,
                  enabled: !_didInitialAnimate,
                  child: VideoCard(
                    video: video,
                    rankIndex: index + 1,
                    onTap: () => AppNavigator.openVideo(
                      context,
                      bvid: video.bvid,
                      aid: video.aid,
                      cid: video.cid,
                      title: video.title,
                      cover: video.cover,
                    ),
                    onUpTap: () => AppNavigator.openSpace(
                      context,
                      video.ownerMid,
                      uname: video.ownerName,
                    ),
                  ),
                );
              },
            ),
          );
        },
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 50,
          child: ListView.separated(
            controller: _chipScrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            itemCount: BiliConstants.partitions.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final part = BiliConstants.partitions[index];
              final selected = part.rid == _selectedRid;
              return ChoiceChip(
                label: Text(part.name),
                selected: selected,
                onSelected: (_) {
                  if (!selected) {
                    setState(() => _selectedRid = part.rid);
                    _loadRanking();
                  }
                },
              );
            },
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              AnimatedSwitcher(
                duration: swapIn,
                reverseDuration: swapOut,
                switchInCurve: BiliMotion.easeOutExpo,
                switchOutCurve: BiliMotion.easeOutExit,
                child: content,
              ),
              Positioned(
                right: 20,
                bottom: 20,
                child: BiliBackToTopButton(controller: _scrollController),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BangumiTab extends StatefulWidget {
  const _BangumiTab();

  @override
  State<_BangumiTab> createState() => _BangumiTabState();
}

class _BangumiTabState extends State<_BangumiTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _chipScrollController = ScrollController();
  final ScrollController _scrollController = ScrollController();
  int _seasonType = 1;
  final List<BangumiItem> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _didInitialAnimate = false;
  int _loadSeq = 0;
  int _page = 1;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _chipScrollController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool append = false}) async {
    if (append && (_loading || _loadingMore)) return;
    final targetPage = append ? _page + 1 : 1;
    final seasonType = _seasonType;
    final seq = append ? _loadSeq : ++_loadSeq;
    if (!append) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _didInitialAnimate = false;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final list = await FeedApi.fetchPgcIndex(
        seasonType: seasonType,
        page: targetPage,
      );
      if (!mounted || seq != _loadSeq || seasonType != _seasonType) return;
      setState(() {
        if (!append) {
          _items
            ..clear()
            ..addAll(list);
        } else {
          final existing = _items.map((e) => e.seasonId).toSet();
          _items.addAll(list.where((e) => existing.add(e.seasonId)));
        }
        _page = targetPage;
        _loading = false;
        _loadingMore = false;
      });
      if (!append) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
        if (list.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && seq == _loadSeq) {
              _didInitialAnimate = true;
            }
          });
        }
      }
    } catch (e) {
      if (!mounted || seq != _loadSeq || seasonType != _seasonType) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (!append) {
          _error = FormatUtils.friendlyError(e);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final swapIn = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 180),
    );
    final swapOut = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 120),
    );

    Widget content;
    if (_loading) {
      content = const BiliPosterSkeletonGrid(
        key: ValueKey('bgm_skeleton'),
        itemCount: 12,
        padding: EdgeInsets.fromLTRB(24, 12, 24, 16),
      );
    } else if (_error != null && _items.isEmpty) {
      content = _ErrorRetryView(
        key: const ValueKey('bgm_error'),
        message: _error!,
        onRetry: _loadData,
      );
    } else {
      content = LayoutBuilder(
        key: ValueKey('bgm_grid_${_seasonType}_$_loadSeq'),
        builder: (context, constraints) {
          final cols = calcPosterGridCrossAxisCount(constraints.maxWidth);
          return Scrollbar(
            controller: _scrollController,
            child: CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = _items[index];
                        return BiliStaggerItem(
                          index: index,
                          enabled: !_didInitialAnimate,
                          child: _BangumiPosterCard(
                            item: item,
                            onTap: () => AppNavigator.openBangumi(
                              context,
                              item,
                            ),
                          ),
                        );
                      },
                      childCount: _items.length,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 18,
                      crossAxisSpacing: 16,
                      childAspectRatio: calcPosterCardAspectRatio(
                        constraints.maxWidth,
                        cols,
                        horizontalPadding: 48.0,
                        spacing: 16.0,
                        textScale: textScale,
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: BiliMotion.resolveDuration(
                          context,
                          BiliMotion.hover,
                        ),
                        switchInCurve: BiliMotion.easeOutExpo,
                        switchOutCurve: BiliMotion.easeOutExit,
                        child: _loadingMore
                            ? const KeyedSubtree(
                                key: ValueKey('bgm_loading'),
                                child: BiliTvLoadingIndicator(size: 26),
                              )
                            : TextButton.icon(
                                key: const ValueKey('bgm_more'),
                                onPressed: () => _loadData(append: true),
                                icon: const Icon(Icons.expand_more),
                                label: const Text('加载更多番剧/影视'),
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 50,
          child: ListView.separated(
            controller: _chipScrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            itemCount: BiliConstants.pgcTypes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final pgc = BiliConstants.pgcTypes[index];
              final selected = pgc.seasonType == _seasonType;
              return ChoiceChip(
                label: Text(pgc.name),
                selected: selected,
                onSelected: (_) {
                  if (!selected) {
                    setState(() => _seasonType = pgc.seasonType);
                    _loadData();
                  }
                },
              );
            },
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              AnimatedSwitcher(
                duration: swapIn,
                reverseDuration: swapOut,
                switchInCurve: BiliMotion.easeOutExpo,
                switchOutCurve: BiliMotion.easeOutExit,
                child: content,
              ),
              Positioned(
                right: 20,
                bottom: 20,
                child: BiliBackToTopButton(controller: _scrollController),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BangumiPosterCard extends StatefulWidget {
  final BangumiItem item;
  final VoidCallback onTap;

  const _BangumiPosterCard({required this.item, required this.onTap});

  @override
  State<_BangumiPosterCard> createState() => _BangumiPosterCardState();
}

class _BangumiPosterCardState extends State<_BangumiPosterCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final linkHoverColor = BiliTheme.linkColorFor(theme.brightness);
    final item = widget.item;
    final formattedScore = FormatUtils.formatScore(item.score);
    final reduce = BiliMotion.reduceMotion(context);
    final hoverDuration = BiliMotion.resolveDuration(context, BiliMotion.hover);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: BiliPressScale(
          pressedScale: 0.985,
          semanticLabel: FormatUtils.safeText(item.title, ''),
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 3 / 4,
                child: AnimatedContainer(
                  duration: hoverDuration,
                  curve: BiliMotion.easeOutExpo,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(BiliTheme.rSm),
                    border: Border.all(
                      color: _hovered
                          ? primary.withValues(alpha: 0.42)
                          : theme.dividerColor.withValues(alpha: 0.35),
                    ),
                    boxShadow: _hovered
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.34 : 0.10,
                              ),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : const [],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(BiliTheme.rSm - 0.5),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AnimatedScale(
                          scale: (_hovered && !reduce) ? 1.04 : 1.0,
                          duration: hoverDuration,
                          curve: BiliMotion.easeOutExpo,
                          child: BiliImage(
                            url: item.cover,
                            fit: BoxFit.cover,
                            thumbType: BiliThumbType.poster,
                          ),
                        ),
                        if (item.badge.isNotEmpty)
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: BiliTheme.biliPink,
                                borderRadius:
                                    BorderRadius.circular(BiliTheme.rXs),
                              ),
                              child: Text(
                                item.badge,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BiliTheme.textStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                ),
                              ),
                            ),
                          ),
                        if (formattedScore.isNotEmpty)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(8, 16, 8, 6),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Color(0xCC000000),
                                  ],
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    formattedScore,
                                    style: BiliTheme.textStyle(
                                      color: const Color(0xFFFFB800),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                      height: 1.15,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              AnimatedDefaultTextStyle(
                duration: hoverDuration,
                curve: BiliMotion.easeOutExpo,
                style: BiliTheme.textStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                  color:
                      _hovered ? linkHoverColor : theme.colorScheme.onSurface,
                ),
                child: Text(
                  FormatUtils.safeText(item.title, ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 2),
              SizedBox(
                height: 18 * textScale.clamp(0.9, 2.0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: item.indexShow.isNotEmpty
                      ? Text(
                          item.indexShow,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BiliTheme.textStyle(
                            fontSize: 11.5,
                            height: 1.25,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveTab extends StatefulWidget {
  const _LiveTab();

  @override
  State<_LiveTab> createState() => _LiveTabState();
}

class _LiveTabState extends State<_LiveTab> with AutomaticKeepAliveClientMixin {
  final ScrollController _chipScrollController = ScrollController();
  final ScrollController _scrollController = ScrollController();
  int _parentAreaId = 0;
  final List<LiveRoomItem> _rooms = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _didInitialAnimate = false;
  int _loadSeq = 0;
  int _page = 1;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadRooms();
  }

  @override
  void dispose() {
    _chipScrollController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadRooms({bool append = false}) async {
    if (append && (_loading || _loadingMore)) return;
    final targetPage = append ? _page + 1 : 1;
    final areaId = _parentAreaId;
    final seq = append ? _loadSeq : ++_loadSeq;
    if (!append) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _didInitialAnimate = false;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final list = await FeedApi.fetchLiveRooms(
        parentAreaId: areaId,
        page: targetPage,
      );
      if (!mounted || seq != _loadSeq || areaId != _parentAreaId) return;
      setState(() {
        if (!append) {
          _rooms
            ..clear()
            ..addAll(list);
        } else {
          final existing = _rooms.map((e) => e.roomId).toSet();
          _rooms.addAll(list.where((e) => existing.add(e.roomId)));
        }
        _page = targetPage;
        _loading = false;
        _loadingMore = false;
      });
      if (!append) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
        if (list.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && seq == _loadSeq) {
              _didInitialAnimate = true;
            }
          });
        }
      }
    } catch (e) {
      if (!mounted || seq != _loadSeq || areaId != _parentAreaId) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (!append) {
          _error = FormatUtils.friendlyError(e);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final swapIn = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 180),
    );
    final swapOut = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 120),
    );

    Widget content;
    if (_loading) {
      content = const BiliVideoSkeletonGrid(
        key: ValueKey('live_skeleton'),
        itemCount: 12,
        padding: EdgeInsets.fromLTRB(24, 12, 24, 16),
        extraInfoHeight: 8.0,
      );
    } else if (_error != null && _rooms.isEmpty) {
      content = _ErrorRetryView(
        key: const ValueKey('live_error'),
        message: _error!,
        onRetry: _loadRooms,
      );
    } else {
      content = LayoutBuilder(
        key: ValueKey('live_grid_${_parentAreaId}_$_loadSeq'),
        builder: (context, constraints) {
          final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
          return Scrollbar(
            controller: _scrollController,
            child: CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final room = _rooms[index];
                        return BiliStaggerItem(
                          index: index,
                          enabled: !_didInitialAnimate,
                          child: _LiveRoomCard(
                            room: room,
                            onTap: () => AppNavigator.openLiveRoom(
                              context,
                              room,
                            ),
                          ),
                        );
                      },
                      childCount: _rooms.length,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 20,
                      crossAxisSpacing: 16,
                      childAspectRatio: calcVideoCardAspectRatio(
                        constraints.maxWidth,
                        cols,
                        horizontalPadding: 48.0,
                        textScale: textScale,
                        extraInfoHeight: 8.0,
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: BiliMotion.resolveDuration(
                          context,
                          BiliMotion.hover,
                        ),
                        switchInCurve: BiliMotion.easeOutExpo,
                        switchOutCurve: BiliMotion.easeOutExit,
                        child: _loadingMore
                            ? const KeyedSubtree(
                                key: ValueKey('live_loading'),
                                child: BiliTvLoadingIndicator(size: 26),
                              )
                            : TextButton.icon(
                                key: const ValueKey('live_more'),
                                onPressed: () => _loadRooms(append: true),
                                icon: const Icon(Icons.expand_more),
                                label: const Text('加载更多直播间'),
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 50,
          child: ListView.separated(
            controller: _chipScrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            itemCount: BiliConstants.liveAreas.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final area = BiliConstants.liveAreas[index];
              final selected = area.parentId == _parentAreaId;
              return ChoiceChip(
                label: Text(area.name),
                selected: selected,
                onSelected: (_) {
                  if (!selected) {
                    setState(() => _parentAreaId = area.parentId);
                    _loadRooms();
                  }
                },
              );
            },
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              AnimatedSwitcher(
                duration: swapIn,
                reverseDuration: swapOut,
                switchInCurve: BiliMotion.easeOutExpo,
                switchOutCurve: BiliMotion.easeOutExit,
                child: content,
              ),
              Positioned(
                right: 20,
                bottom: 20,
                child: BiliBackToTopButton(controller: _scrollController),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LiveRoomCard extends StatefulWidget {
  final LiveRoomItem room;
  final VoidCallback onTap;

  const _LiveRoomCard({required this.room, required this.onTap});

  @override
  State<_LiveRoomCard> createState() => _LiveRoomCardState();
}

class _LiveRoomCardState extends State<_LiveRoomCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final linkHoverColor = BiliTheme.linkColorFor(theme.brightness);
    final room = widget.room;
    final areaName = FormatUtils.safeText(room.areaName, '');
    final reduce = BiliMotion.reduceMotion(context);
    final hoverDuration = BiliMotion.resolveDuration(context, BiliMotion.hover);

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: BiliPressScale(
          pressedScale: 0.985,
          semanticLabel: FormatUtils.safeText(room.title, ''),
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: AnimatedContainer(
                  duration: hoverDuration,
                  curve: BiliMotion.easeOutExpo,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(BiliTheme.rSm),
                    border: Border.all(
                      color: _hovered
                          ? primary.withValues(alpha: 0.42)
                          : theme.dividerColor.withValues(alpha: 0.35),
                    ),
                    boxShadow: _hovered
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.34 : 0.10,
                              ),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : const [],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(BiliTheme.rSm - 0.5),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AnimatedScale(
                          scale: (_hovered && !reduce) ? 1.04 : 1.0,
                          duration: hoverDuration,
                          curve: BiliMotion.easeOutExpo,
                          child: BiliImage(
                            url: room.cover,
                            fit: BoxFit.cover,
                            thumbType: BiliThumbType.cover,
                          ),
                        ),
                        Positioned(
                          top: 6,
                          left: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: BiliTheme.biliPink,
                              borderRadius:
                                  BorderRadius.circular(BiliTheme.rXs),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const BiliLiveEqualizerIcon(
                                  color: Colors.white,
                                  size: 11,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '直播中',
                                  style: BiliTheme.textStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    height: 1.15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Color(0x99000000),
                                ],
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                if (areaName.isNotEmpty)
                                  Expanded(
                                    child: Text(
                                      areaName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: BiliTheme.textStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        height: 1.15,
                                      ),
                                    ),
                                  )
                                else
                                  const Spacer(),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.local_fire_department_rounded,
                                  color: Colors.white,
                                  size: 12.5,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  room.watchedText.isNotEmpty
                                      ? room.watchedText
                                      : FormatUtils.formatCount(room.online),
                                  style: BiliTheme.textStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    height: 1.15,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              AnimatedDefaultTextStyle(
                duration: hoverDuration,
                curve: BiliMotion.easeOutExpo,
                style: (theme.textTheme.titleSmall ??
                        BiliTheme.textStyle(fontSize: 14, height: 20 / 14))
                    .copyWith(
                  fontFamily: BiliTheme.fontFamily,
                  fontFamilyFallback: BiliTheme.fontFallback,
                  leadingDistribution: TextLeadingDistribution.even,
                  color:
                      _hovered ? linkHoverColor : theme.colorScheme.onSurface,
                ),
                child: Text(
                  FormatUtils.safeText(room.title, ''),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  BiliAvatar(url: room.face, radius: 9),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      FormatUtils.safeText(room.uname, ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BiliTheme.textStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorRetryView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorRetryView({
    super.key,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return BiliEmptyStateIllustration(
      type: BiliEmptyIllustrationType.networkError,
      message: '加载失败：$message',
      actionLabel: '重新加载',
      onAction: onRetry,
    );
  }
}
