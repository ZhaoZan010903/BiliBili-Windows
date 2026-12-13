import 'package:material_ui/material_ui.dart';

import '../../core/api/feed_api.dart';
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
  final _recommendKey = GlobalKey<_RecommendTabState>();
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
          height: 52,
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
          child: Row(
            children: [
              Expanded(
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
              if (_activeTabIndex == 0)
                Padding(
                  padding: const EdgeInsets.only(left: 8, right: 14),
                  child: _RefreshFeedButton(
                    onRefresh: () async {
                      await _recommendKey.currentState?._loadRecommend(
                        isRefresh: true,
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              TickerMode(
                enabled: _activeTabIndex == 0,
                child: _RecommendTab(key: _recommendKey),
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
  const _RecommendTab({super.key});

  @override
  State<_RecommendTab> createState() => _RecommendTabState();
}

class _RecommendTabState extends State<_RecommendTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scrollController = BiliScrollController();
  final List<VideoItem> _items = [];
  bool _loading = true;
  bool _requestInFlight = false;
  bool _loadingMore = false;
  bool _didInitialAnimate = false;
  int _loadSeq = 0;
  int _freshIdx = 1;
  int? _lastAuthMid;
  bool _autoLoad = true;
  int _feedRevision = 0;
  final Set<String> _seenBvids = {};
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
    if (_autoLoad &&
        _scrollController.position.pixels >=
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
      if (force) {
        _items.clear();
        _seenBvids.clear();
      }
      _loading = _items.isEmpty;
      _loadingMore = false;
      _requestInFlight = true;
      _error = null;
    });
    try {
      final list = await FeedApi.fetchRecommend(
        freshIdx: targetIdx,
        pageSize: 24,
      );
      if (!mounted || seq != _loadSeq) return;
      if (list.isEmpty) {
        setState(() {
          _requestInFlight = false;
          _loading = false;
          _error = '暂时没有新推荐';
        });
        if (_items.isNotEmpty) BiliToast.show(context, _error!);
        return;
      }
      setState(() {
        _feedRevision++;
        _didInitialAnimate = false;
        _autoLoad = true;
        _seenBvids.clear();
        _items
          ..clear()
          ..addAll(list.where((item) => _seenBvids.add(item.bvid)));
        _loading = false;
        _requestInFlight = false;
        _freshIdx = targetIdx + 1;
      });
      if (_scrollController.hasClients && _scrollController.offset != 0) {
        _scrollController.jumpTo(0);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && seq == _loadSeq) _didInitialAnimate = true;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _requestInFlight = false;
        _error = FormatUtils.friendlyError(e);
      });
      if (_items.isNotEmpty) BiliToast.show(context, _error!, isError: true);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _requestInFlight) return;
    final seq = _loadSeq;
    final targetIdx = _freshIdx;
    setState(() => _loadingMore = true);
    try {
      final list = await FeedApi.fetchRecommend(
        freshIdx: targetIdx,
        pageSize: 20,
      );
      if (!mounted || seq != _loadSeq) return;
      final dedup = list.where((e) => _seenBvids.add(e.bvid)).toList();
      setState(() {
        _items.addAll(dedup);
        _autoLoad = dedup.isNotEmpty;
        _freshIdx = targetIdx + 1;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loadingMore = false;
        _autoLoad = false;
      });
      BiliToast.show(context, FormatUtils.friendlyError(error), isError: true);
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
        key: const ValueKey('rec_grid'),
        builder: (context, constraints) {
          final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
          return Scrollbar(
            controller: _scrollController,
            child: RefreshIndicator(
              onRefresh: () => _loadRecommend(isRefresh: true),
              child: CustomScrollView(
                controller: _scrollController,
                scrollCacheExtent: const ScrollCacheExtent.pixels(360),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final video = _items[index];
                          return BiliStaggerItem(
                            key: ValueKey((_feedRevision, video.bvid)),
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
                                  label: Text(_autoLoad ? '加载更多推荐' : '点击继续加载'),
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
          layoutBuilder: _feedLayout,
          switchInCurve: BiliMotion.easeOutExpo,
          switchOutCurve: BiliMotion.easeOutExit,
          child: body,
        ),
        if (!_loading && _requestInFlight)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(minHeight: 2),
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

class _RefreshFeedButton extends StatefulWidget {
  final Future<void> Function() onRefresh;

  const _RefreshFeedButton({required this.onRefresh});

  @override
  State<_RefreshFeedButton> createState() => _RefreshFeedButtonState();
}

class _RefreshFeedButtonState extends State<_RefreshFeedButton> {
  double _turns = 0;
  bool _busy = false;

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() {
      _turns++;
      _busy = true;
    });
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BiliPressScale(
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: theme.colorScheme.onSurfaceVariant,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
          minimumSize: const Size(0, 32),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(BiliTheme.rMd),
          ),
        ),
        onPressed: _busy ? null : _refresh,
        icon: AnimatedRotation(
          turns: _turns,
          duration: BiliMotion.resolveDuration(context, BiliMotion.drawer),
          curve: BiliMotion.easeOutQuint,
          child: BiliRefreshVectorIcon(
            color: _busy
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
            size: 16,
          ),
        ),
        label: const Text('换一换'),
      ),
    );
  }
}

// Keep a single ScrollPosition attached to each tab, including rapid switches
// between a skeleton and a cached response. Only the incoming view fades in.
Widget _feedLayout(Widget? current, List<Widget> previous) =>
    current ?? const SizedBox.shrink();

class _PopularTab extends StatefulWidget {
  const _PopularTab();

  @override
  State<_PopularTab> createState() => _PopularTabState();
}

class _PopularTabState extends State<_PopularTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _chipScrollController = BiliScrollController();
  final ScrollController _scrollController = BiliScrollController();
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
        if (!append) _error = FormatUtils.friendlyError(e);
      });
      if (append) {
        BiliToast.show(context, FormatUtils.friendlyError(e), isError: true);
      }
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
    } else if (_error != null) {
      content = _ErrorRetryView(
        key: const ValueKey('pop_error'),
        message: _error!,
        onRetry: _loadData,
      );
    } else if (_items.isEmpty) {
      content = BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.empty,
        message: '当前分类暂无内容',
        actionLabel: '重新加载',
        onAction: _loadData,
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
                layoutBuilder: _feedLayout,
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
  final ScrollController _chipScrollController = BiliScrollController();
  final ScrollController _scrollController = BiliScrollController();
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
    } else if (_error != null) {
      content = _ErrorRetryView(
        key: const ValueKey('rank_error'),
        message: _error!,
        onRetry: _loadRanking,
      );
    } else if (_items.isEmpty) {
      content = BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.empty,
        message: '当前分类暂无内容',
        actionLabel: '重新加载',
        onAction: _loadRanking,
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
          height: 38 + 16 * textScale,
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
                layoutBuilder: _feedLayout,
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
  final ScrollController _chipScrollController = BiliScrollController();
  final ScrollController _scrollController = BiliScrollController();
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
        if (!append) _error = FormatUtils.friendlyError(e);
      });
      if (append) {
        BiliToast.show(context, FormatUtils.friendlyError(e), isError: true);
      }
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
    } else if (_error != null) {
      content = _ErrorRetryView(
        key: const ValueKey('bgm_error'),
        message: _error!,
        onRetry: _loadData,
      );
    } else if (_items.isEmpty) {
      content = BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.empty,
        message: '当前分类暂无内容',
        actionLabel: '重新加载',
        onAction: _loadData,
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
          height: 38 + 16 * textScale,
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
                layoutBuilder: _feedLayout,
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
                                borderRadius: BorderRadius.circular(
                                  BiliTheme.rXs,
                                ),
                              ),
                              child: Text(
                                item.badge,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BiliTheme.textStyle(
                                  color: Colors.white,
                                  fontSize: 12,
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
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                  color: _hovered
                      ? linkHoverColor
                      : theme.colorScheme.onSurface,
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
                            fontSize: 12.5,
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
  final ScrollController _chipScrollController = BiliScrollController();
  final ScrollController _scrollController = BiliScrollController();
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
        if (!append) _error = FormatUtils.friendlyError(e);
      });
      if (append) {
        BiliToast.show(context, FormatUtils.friendlyError(e), isError: true);
      }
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
    } else if (_error != null) {
      content = _ErrorRetryView(
        key: const ValueKey('live_error'),
        message: _error!,
        onRetry: _loadRooms,
      );
    } else if (_rooms.isEmpty) {
      content = BiliEmptyStateIllustration(
        type: BiliEmptyIllustrationType.empty,
        message: '当前分类暂无内容',
        actionLabel: '重新加载',
        onAction: _loadRooms,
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
          height: 38 + 16 * textScale,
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
                layoutBuilder: _feedLayout,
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
                              borderRadius: BorderRadius.circular(
                                BiliTheme.rXs,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const BiliLiveEqualizerIcon(
                                  color: Colors.white,
                                  size: 13,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '直播中',
                                  style: BiliTheme.textStyle(
                                    color: Colors.white,
                                    fontSize: 12,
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
                                        fontSize: 12.5,
                                        height: 1.15,
                                      ),
                                    ),
                                  )
                                else
                                  const Spacer(),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      const Icon(
                                        Icons.local_fire_department_rounded,
                                        color: Colors.white,
                                        size: 15,
                                      ),
                                      const SizedBox(width: 3),
                                      Flexible(
                                        child: Text(
                                          room.watchedText.isNotEmpty
                                              ? room.watchedText
                                              : FormatUtils.formatCount(
                                                  room.online,
                                                ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: BiliTheme.textStyle(
                                            color: Colors.white,
                                            fontSize: 12.5,
                                            height: 1.15,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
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
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              VideoCardTitle(
                title: FormatUtils.safeText(room.title, ''),
                hovered: _hovered,
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  BiliAvatar(url: room.face, radius: 10),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      FormatUtils.safeText(room.uname, ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BiliTheme.textStyle(
                        fontSize: 13,
                        height: 18 / 13,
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
