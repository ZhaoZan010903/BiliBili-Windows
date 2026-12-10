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

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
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
          padding: const EdgeInsets.symmetric(horizontal: 20),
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
            children: const [
              _RecommendTab(),
              _PopularTab(),
              _RankingTab(),
              _BangumiTab(),
              _LiveTab(),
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
  bool _loadingMore = false;
  int _freshIdx = 1;
  double _refreshTurns = 0;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadRecommend(isRefresh: false);
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 320 &&
        !_loadingMore &&
        !_loading) {
      _loadMore();
    }
  }

  Future<void> _loadRecommend({required bool isRefresh}) async {
    if (isRefresh && _loading) return;
    final targetIdx = isRefresh ? _freshIdx + 1 : _freshIdx;
    setState(() {
      _loading = true;
      _error = null;
      _freshIdx = targetIdx;
    });
    try {
      final list =
          await FeedApi.fetchRecommend(freshIdx: targetIdx, pageSize: 24);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(list);
        _loading = false;
        _freshIdx = targetIdx + 1;
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e);
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading) return;
    setState(() => _loadingMore = true);
    try {
      final list =
          await FeedApi.fetchRecommend(freshIdx: _freshIdx, pageSize: 20);
      if (!mounted) return;
      final existing = _items.map((e) => e.bvid).toSet();
      final dedup = list.where((e) => existing.add(e.bvid)).toList();
      setState(() {
        _items.addAll(dedup);
        _freshIdx++;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final reduce = BiliMotion.reduceMotion(context);
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0) * AppState.instance.fontScale;

    if (_error != null && _items.isEmpty && !_loading) {
      return _ErrorRetryView(
        message: _error!,
        onRetry: () => _loadRecommend(isRefresh: false),
      );
    }

    return Stack(
      children: [
        if (_loading)
          const BiliVideoSkeletonGrid(itemCount: 12)
        else
          LayoutBuilder(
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
                              return VideoCard(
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
                              );
                            },
                            childCount: _items.length,
                          ),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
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
                              switchInCurve: BiliMotion.easeOut,
                              switchOutCurve: BiliMotion.easeOut,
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
          ),
        // Official Bilibili right-edge floating tool stack (回到顶部 + 40px vertical 换一换)
        Positioned(
          right: 20,
          bottom: 20,
          child: Builder(
            builder: (context) {
              final theme = Theme.of(context);
              final isDark = theme.brightness == Brightness.dark;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BiliBackToTopButton(controller: _scrollController),
                  const SizedBox(height: 8),
                  Tooltip(
                    message: '换一换',
                    excludeFromSemantics: true,
                    child: BiliPressScale(
                      semanticLabel: '换一换',
                      enabled: !_loading,
                      onTap: _loading
                          ? null
                          : () {
                              if (!reduce) {
                                setState(() => _refreshTurns += 1.0);
                              }
                              _loadRecommend(isRefresh: true);
                            },
                      child: Container(
                        width: 40,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: isDark
                              ? BiliTheme.darkCard
                              : BiliTheme.lightCanvas,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark
                                ? BiliTheme.darkDivider
                                : BiliTheme.lightDivider,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black
                                  .withValues(alpha: isDark ? 0.30 : 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedRotation(
                              turns: reduce ? 0 : _refreshTurns,
                              duration: BiliMotion.resolveDuration(
                                context,
                                const Duration(milliseconds: 250),
                              ),
                              curve: BiliMotion.easeOut,
                              child: BiliRefreshVectorIcon(
                                color: theme.colorScheme.onSurface,
                                size: 15,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '换\n一\n换',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.2,
                                fontWeight: FontWeight.w500,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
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
    if (append && _loadingMore) return;
    if (!append) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        _page = 1;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      List<VideoItem> list;
      if (_subMode == 0) {
        list = await FeedApi.fetchPopular(page: _page, pageSize: 24);
      } else if (_subMode == 1) {
        final weekly = await FeedApi.fetchWeeklyLatest();
        _weeklyLabel = FormatUtils.safeText(weekly.label, '每周必看');
        list = weekly.list;
      } else {
        list = await FeedApi.fetchPrecious();
      }
      if (!mounted) return;
      setState(() {
        if (!append) {
          _items
            ..clear()
            ..addAll(list);
        } else {
          final existing = _items.map((e) => e.bvid).toSet();
          _items.addAll(list.where((e) => existing.add(e.bvid)));
        }
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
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
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0) * AppState.instance.fontScale;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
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
              IconButton(
                tooltip: '刷新',
                icon: BiliRefreshVectorIcon(
                  color: Theme.of(context).colorScheme.onSurface,
                  size: 17,
                ),
                onPressed: () => _loadData(),
              ),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              _loading
                  ? const BiliVideoSkeletonGrid(
                      itemCount: 12,
                      padding: EdgeInsets.all(16),
                    )
                  : _error != null && _items.isEmpty
                      ? _ErrorRetryView(message: _error!, onRetry: _loadData)
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = calcVideoGridCrossAxisCount(
                              constraints.maxWidth,
                            );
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
                                          final video = _items[index];
                                          return VideoCard(
                                            video: video,
                                            onTap: () => AppNavigator.openVideo(
                                              context,
                                              bvid: video.bvid,
                                              aid: video.aid,
                                              cid: video.cid,
                                              title: video.title,
                                              cover: video.cover,
                                            ),
                                            onUpTap: () =>
                                                AppNavigator.openSpace(
                                              context,
                                              video.ownerMid,
                                              uname: video.ownerName,
                                            ),
                                          );
                                        },
                                        childCount: _items.length,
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
                                  if (_subMode == 0)
                                    SliverToBoxAdapter(
                                      child: Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 24),
                                        child: Center(
                                          child: AnimatedSwitcher(
                                            duration:
                                                BiliMotion.resolveDuration(
                                              context,
                                              BiliMotion.hover,
                                            ),
                                            switchInCurve: BiliMotion.easeOut,
                                            switchOutCurve: BiliMotion.easeOut,
                                            child: _loadingMore
                                                ? const KeyedSubtree(
                                                    key:
                                                        ValueKey('pop_loading'),
                                                    child:
                                                        BiliTvLoadingIndicator(
                                                      size: 26,
                                                    ),
                                                  )
                                                : TextButton.icon(
                                                    key: const ValueKey(
                                                      'pop_more',
                                                    ),
                                                    onPressed: () {
                                                      _page++;
                                                      _loadData(append: true);
                                                    },
                                                    icon: const Icon(
                                                      Icons.expand_more,
                                                    ),
                                                    label:
                                                        const Text('加载更多热门'),
                                                  ),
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await FeedApi.fetchRanking(rid: _selectedRid);
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0) * AppState.instance.fontScale;

    return Column(
      children: [
        SizedBox(
          height: 50,
          child: ListView.separated(
            controller: _chipScrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
              _loading
                  ? const BiliVideoSkeletonGrid(
                      itemCount: 12,
                      padding: EdgeInsets.all(16),
                    )
                  : _error != null && _items.isEmpty
                      ? _ErrorRetryView(message: _error!, onRetry: _loadRanking)
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = calcVideoGridCrossAxisCount(
                              constraints.maxWidth,
                            );
                            return Scrollbar(
                              controller: _scrollController,
                              child: GridView.builder(
                                controller: _scrollController,
                                padding: const EdgeInsets.all(16),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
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
                                  final video = _items[index];
                                  return VideoCard(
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
    if (append && _loadingMore) return;
    if (!append) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        _page = 1;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final list = await FeedApi.fetchPgcIndex(
        seasonType: _seasonType,
        page: _page,
      );
      if (!mounted) return;
      setState(() {
        if (!append) {
          _items
            ..clear()
            ..addAll(list);
        } else {
          final existing = _items.map((e) => e.seasonId).toSet();
          _items.addAll(list.where((e) => existing.add(e.seasonId)));
        }
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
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
    return Column(
      children: [
        SizedBox(
          height: 50,
          child: ListView.separated(
            controller: _chipScrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
              _loading
                  ? const BiliPosterSkeletonGrid(
                      itemCount: 12,
                      padding: EdgeInsets.all(16),
                    )
                  : _error != null && _items.isEmpty
                      ? _ErrorRetryView(message: _error!, onRetry: _loadData)
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = (constraints.maxWidth / 185)
                                .floor()
                                .clamp(2, 7);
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
                                          final item = _items[index];
                                          return _BangumiPosterCard(
                                            item: item,
                                            onTap: () =>
                                                AppNavigator.openBangumi(
                                              context,
                                              item,
                                            ),
                                          );
                                        },
                                        childCount: _items.length,
                                      ),
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: cols,
                                        mainAxisSpacing: 14,
                                        crossAxisSpacing: 14,
                                        childAspectRatio: 0.62,
                                      ),
                                    ),
                                  ),
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 24),
                                      child: Center(
                                        child: AnimatedSwitcher(
                                          duration: BiliMotion.resolveDuration(
                                            context,
                                            BiliMotion.hover,
                                          ),
                                          switchInCurve: BiliMotion.easeOut,
                                          switchOutCurve: BiliMotion.easeOut,
                                          child: _loadingMore
                                              ? const KeyedSubtree(
                                                  key: ValueKey('bgm_loading'),
                                                  child: BiliTvLoadingIndicator(
                                                    size: 26,
                                                  ),
                                                )
                                              : TextButton.icon(
                                                  key:
                                                      const ValueKey('bgm_more'),
                                                  onPressed: () {
                                                    _page++;
                                                    _loadData(append: true);
                                                  },
                                                  icon: const Icon(
                                                    Icons.expand_more,
                                                  ),
                                                  label:
                                                      const Text('加载更多番剧/影视'),
                                                ),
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
    final item = widget.item;
    final formattedScore = FormatUtils.formatScore(item.score);
    final reduce = BiliMotion.reduceMotion(context);
    final zoomDuration = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 200),
    );
    final hoverDuration = BiliMotion.resolveDuration(context, BiliMotion.hover);

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedScale(
                        scale: (_hovered && !reduce) ? 1.04 : 1.0,
                        duration: zoomDuration,
                        curve: BiliMotion.easeOut,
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
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              item.badge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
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
                                colors: [Colors.transparent, Color(0xCC000000)],
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  formattedScore,
                                  style: const TextStyle(
                                    color: Color(0xFFFFB800),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                    fontFeatures: [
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
              const SizedBox(height: 6),
              AnimatedDefaultTextStyle(
                duration: hoverDuration,
                curve: BiliMotion.easeOut,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: _hovered
                      ? BiliTheme.biliBlue
                      : theme.colorScheme.onSurface,
                ),
                child: Text(
                  FormatUtils.safeText(item.title, ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (item.indexShow.isNotEmpty)
                Text(
                  item.indexShow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurfaceVariant,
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
    if (append && _loadingMore) return;
    if (!append) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        _page = 1;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final list = await FeedApi.fetchLiveRooms(
        parentAreaId: _parentAreaId,
        page: _page,
      );
      if (!mounted) return;
      setState(() {
        if (!append) {
          _rooms
            ..clear()
            ..addAll(list);
        } else {
          final existing = _rooms.map((e) => e.roomId).toSet();
          _rooms.addAll(list.where((e) => existing.add(e.roomId)));
        }
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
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
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0) * AppState.instance.fontScale;

    return Column(
      children: [
        SizedBox(
          height: 50,
          child: ListView.separated(
            controller: _chipScrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
              _loading
                  ? const BiliVideoSkeletonGrid(
                      itemCount: 12,
                      padding: EdgeInsets.all(16),
                    )
                  : _error != null && _rooms.isEmpty
                      ? _ErrorRetryView(message: _error!, onRetry: _loadRooms)
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = calcVideoGridCrossAxisCount(
                              constraints.maxWidth,
                            );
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
                                          final room = _rooms[index];
                                          return _LiveRoomCard(
                                            room: room,
                                            onTap: () =>
                                                AppNavigator.openLiveRoom(
                                              context,
                                              room,
                                            ),
                                          );
                                        },
                                        childCount: _rooms.length,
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
                                          extraInfoHeight: 8.0,
                                        ),
                                      ),
                                    ),
                                  ),
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 24),
                                      child: Center(
                                        child: AnimatedSwitcher(
                                          duration: BiliMotion.resolveDuration(
                                            context,
                                            BiliMotion.hover,
                                          ),
                                          switchInCurve: BiliMotion.easeOut,
                                          switchOutCurve: BiliMotion.easeOut,
                                          child: _loadingMore
                                              ? const KeyedSubtree(
                                                  key: ValueKey('live_loading'),
                                                  child: BiliTvLoadingIndicator(
                                                    size: 26,
                                                  ),
                                                )
                                              : TextButton.icon(
                                                  key: const ValueKey(
                                                    'live_more',
                                                  ),
                                                  onPressed: () {
                                                    _page++;
                                                    _loadRooms(append: true);
                                                  },
                                                  icon: const Icon(
                                                    Icons.expand_more,
                                                  ),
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
    final room = widget.room;
    final reduce = BiliMotion.reduceMotion(context);
    final zoomDuration = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 200),
    );
    final hoverDuration = BiliMotion.resolveDuration(context, BiliMotion.hover);

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedScale(
                        scale: (_hovered && !reduce) ? 1.04 : 1.0,
                        duration: zoomDuration,
                        curve: BiliMotion.easeOut,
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
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BiliLiveEqualizerIcon(
                                color: Colors.white,
                                size: 11,
                              ),
                              SizedBox(width: 4),
                              Text(
                                '直播中',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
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
                          height: 28,
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 5),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Color(0x99000000)],
                            ),
                          ),
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  FormatUtils.safeText(room.areaName, ''),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const BiliPlayCountIcon(
                                color: Colors.white,
                                size: 13,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                room.watchedText.isNotEmpty
                                    ? room.watchedText
                                    : FormatUtils.formatCount(room.online),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontFeatures: [FontFeature.tabularFigures()],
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
              const SizedBox(height: 8),
              AnimatedDefaultTextStyle(
                duration: hoverDuration,
                curve: BiliMotion.easeOut,
                style:
                    (theme.textTheme.titleSmall ?? const TextStyle(fontSize: 14))
                        .copyWith(
                  color: _hovered
                      ? BiliTheme.biliBlue
                      : theme.colorScheme.onSurface,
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
                      style: TextStyle(
                        fontSize: 12,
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

  const _ErrorRetryView({required this.message, required this.onRetry});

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
