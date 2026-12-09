import 'package:material_ui/material_ui.dart';
import '../../core/api/feed_api.dart';
import '../../core/constants/bili_constants.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_skeleton.dart';
import '../../widgets/video_card.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with SingleTickerProviderStateMixin {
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
              bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.5)),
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
    _loadInitial();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 320 &&
        !_loadingMore &&
        !_loading) {
      _loadMore();
    }
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
      _freshIdx = 1;
    });
    try {
      final list = await FeedApi.fetchRecommend(freshIdx: _freshIdx, pageSize: 24);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(list);
        _loading = false;
        _freshIdx++;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final list = await FeedApi.fetchRecommend(freshIdx: _freshIdx, pageSize: 20);
      if (!mounted) return;
      final existing = _items.map((e) => e.bvid).toSet();
      final dedup = list.where((e) => !existing.contains(e.bvid)).toList();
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
    if (_loading) {
      return const BiliVideoSkeletonGrid(itemCount: 12);
    }
    if (_error != null && _items.isEmpty) {
      return _ErrorRetryView(message: _error!, onRetry: _loadInitial);
    }

    return Stack(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
            return RefreshIndicator(
              onRefresh: _loadInitial,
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
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisSpacing: 20,
                        crossAxisSpacing: 16,
                        childAspectRatio: calcVideoCardAspectRatio(
                          constraints.maxWidth,
                          cols,
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Center(
                        child: _loadingMore
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.2),
                              )
                            : TextButton.icon(
                                onPressed: _loadMore,
                                icon: const Icon(Icons.expand_more),
                                label: const Text('加载更多推荐'),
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
          child: BiliPressScale(
            onTap: () {
              setState(() => _refreshTurns += 1.0);
              _loadInitial();
            },
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(12),
              color: Theme.of(context).colorScheme.surface,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedRotation(
                      turns: _refreshTurns,
                      duration: const Duration(milliseconds: 320),
                      curve: BiliMotion.easeOut,
                      child: const Icon(Icons.refresh_rounded, size: 18),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '换一换',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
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
}

class _PopularTab extends StatefulWidget {
  const _PopularTab();

  @override
  State<_PopularTab> createState() => _PopularTabState();
}

class _PopularTabState extends State<_PopularTab>
    with AutomaticKeepAliveClientMixin {
  int _subMode = 0; // 0: 综合热门, 1: 每周必看, 2: 入站必刷
  String _weeklyLabel = '每周必看';
  final List<VideoItem> _items = [];
  bool _loading = true;
  int _page = 1;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData({bool append = false}) async {
    if (!append) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 1;
      });
    }
    try {
      List<VideoItem> list;
      if (_subMode == 0) {
        list = await FeedApi.fetchPopular(page: _page, pageSize: 24);
      } else if (_subMode == 1) {
        final weekly = await FeedApi.fetchWeeklyLatest();
        _weeklyLabel = weekly.label;
        list = weekly.list;
      } else {
        list = await FeedApi.fetchPrecious();
      }
      if (!mounted) return;
      setState(() {
        if (!append) _items.clear();
        _items.addAll(list);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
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
                label: Text(_subMode == 1 ? _weeklyLabel : '每周必看'),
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
              const Spacer(),
              IconButton(
                tooltip: '刷新',
                icon: const Icon(Icons.refresh),
                onPressed: () => _loadData(),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const BiliVideoSkeletonGrid(itemCount: 12)
              : _error != null && _items.isEmpty
                  ? _ErrorRetryView(message: _error!, onRetry: _loadData)
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols =
                            calcVideoGridCrossAxisCount(constraints.maxWidth);
                        return CustomScrollView(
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
                                  mainAxisSpacing: 18,
                                  crossAxisSpacing: 16,
                                  childAspectRatio: calcVideoCardAspectRatio(
                                    constraints.maxWidth,
                                    cols,
                                  ),
                                ),
                              ),
                            ),
                            if (_subMode == 0)
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 24),
                                  child: Center(
                                    child: TextButton.icon(
                                      onPressed: () {
                                        _page++;
                                        _loadData(append: true);
                                      },
                                      icon: const Icon(Icons.expand_more),
                                      label: const Text('加载更多热门'),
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

class _RankingTab extends StatefulWidget {
  const _RankingTab();

  @override
  State<_RankingTab> createState() => _RankingTabState();
}

class _RankingTabState extends State<_RankingTab>
    with AutomaticKeepAliveClientMixin {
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
        _error = e.toString();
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
          child: _loading
              ? const BiliVideoSkeletonGrid(itemCount: 12)
              : _error != null && _items.isEmpty
                  ? _ErrorRetryView(message: _error!, onRetry: _loadRanking)
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols =
                            calcVideoGridCrossAxisCount(constraints.maxWidth);
                        return GridView.builder(
                          padding: const EdgeInsets.all(16),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisSpacing: 18,
                            crossAxisSpacing: 16,
                            childAspectRatio: calcVideoCardAspectRatio(
                              constraints.maxWidth,
                              cols,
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
                        );
                      },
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
  int _seasonType = 1;
  final List<BangumiItem> _items = [];
  bool _loading = true;
  int _page = 1;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData({bool append = false}) async {
    if (!append) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 1;
      });
    }
    try {
      final list = await FeedApi.fetchPgcIndex(
        seasonType: _seasonType,
        page: _page,
      );
      if (!mounted) return;
      setState(() {
        if (!append) _items.clear();
        _items.addAll(list);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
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
          child: _loading
              ? const BiliVideoSkeletonGrid(itemCount: 12)
              : _error != null && _items.isEmpty
                  ? _ErrorRetryView(message: _error!, onRetry: _loadData)
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = (constraints.maxWidth / 185).floor().clamp(2, 7);
                        return CustomScrollView(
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
                                          AppNavigator.openBangumi(context, item),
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
                                padding: const EdgeInsets.only(bottom: 24),
                                child: Center(
                                  child: TextButton.icon(
                                    onPressed: () {
                                      _page++;
                                      _loadData(append: true);
                                    },
                                    icon: const Icon(Icons.expand_more),
                                    label: const Text('加载更多番剧/影视'),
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

class _BangumiPosterCard extends StatelessWidget {
  final BangumiItem item;
  final VoidCallback onTap;

  const _BangumiPosterCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    BiliImage(
                      url: item.cover,
                      fit: BoxFit.cover,
                      thumbType: BiliThumbType.poster,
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
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            item.badge,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    if (item.score.isNotEmpty)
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
                                '${item.score}分',
                                style: const TextStyle(
                                  color: Color(0xFFFFB800),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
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
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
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
    );
  }
}

class _LiveTab extends StatefulWidget {
  const _LiveTab();

  @override
  State<_LiveTab> createState() => _LiveTabState();
}

class _LiveTabState extends State<_LiveTab> with AutomaticKeepAliveClientMixin {
  int _parentAreaId = 0;
  final List<LiveRoomItem> _rooms = [];
  bool _loading = true;
  int _page = 1;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadRooms();
  }

  Future<void> _loadRooms({bool append = false}) async {
    if (!append) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 1;
      });
    }
    try {
      final list = await FeedApi.fetchLiveRooms(
        parentAreaId: _parentAreaId,
        page: _page,
      );
      if (!mounted) return;
      setState(() {
        if (!append) _rooms.clear();
        _rooms.addAll(list);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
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
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null && _rooms.isEmpty
                  ? _ErrorRetryView(message: _error!, onRetry: _loadRooms)
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols =
                            calcVideoGridCrossAxisCount(constraints.maxWidth);
                        return CustomScrollView(
                          slivers: [
                            SliverPadding(
                              padding: const EdgeInsets.all(16),
                              sliver: SliverGrid(
                                delegate: SliverChildBuilderDelegate(
                                  (context, index) {
                                    final room = _rooms[index];
                                    return _LiveRoomCard(
                                      room: room,
                                      onTap: () => AppNavigator.openLiveRoom(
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
                                  childAspectRatio: calcVideoCardAspectRatio(
                                    constraints.maxWidth,
                                    cols,
                                  ),
                                ),
                              ),
                            ),
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 24),
                                child: Center(
                                  child: TextButton.icon(
                                    onPressed: () {
                                      _page++;
                                      _loadRooms(append: true);
                                    },
                                    icon: const Icon(Icons.expand_more),
                                    label: const Text('加载更多直播间'),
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

class _LiveRoomCard extends StatelessWidget {
  final LiveRoomItem room;
  final VoidCallback onTap;

  const _LiveRoomCard({required this.room, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    BiliImage(
                      url: room.cover,
                      fit: BoxFit.cover,
                      thumbType: BiliThumbType.cover,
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
                            Icon(Icons.sensors, size: 12, color: Colors.white),
                            SizedBox(width: 3),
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
                            Text(
                              room.areaName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                              ),
                            ),
                            const Spacer(),
                            const Icon(
                              Icons.remove_red_eye_outlined,
                              size: 13,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              room.watchedText.isNotEmpty
                                  ? room.watchedText
                                  : FormatUtils.formatCount(room.online),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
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
            Text(
              room.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                BiliAvatar(url: room.face, radius: 9),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    room.uname,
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
    );
  }
}

class _ErrorRetryView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorRetryView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 46, color: BiliTheme.biliPink),
            const SizedBox(height: 12),
            Text(
              '加载失败：$message',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('重新加载'),
            ),
          ],
        ),
      ),
    );
  }
}
