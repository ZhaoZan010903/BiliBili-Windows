import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api/search_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_scroll.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/user_models.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_icons.dart';
import '../../widgets/bili_window_controls.dart';
import '../../widgets/bili_skeleton.dart';
import '../../widgets/video_card.dart';
import '../../widgets/section_tabs.dart';

class SearchPage extends StatefulWidget {
  final String initialKeyword;

  const SearchPage({super.key, this.initialKeyword = ''});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _controller;
  late final TabController _tabController;
  final FocusNode _focusNode = FocusNode();
  final LayerLink _searchFieldLink = LayerLink();
  final Object _searchTapGroupId = Object();
  final ValueNotifier<double> _searchFieldWidth = ValueNotifier<double>(480.0);

  final ScrollController _discoveryScroll = BiliScrollController();
  final ScrollController _suggestionsScroll = BiliScrollController();
  final ScrollController _videoScroll = BiliScrollController();
  final ScrollController _bangumiScroll = BiliScrollController();
  final ScrollController _movieScroll = BiliScrollController();
  final ScrollController _userScroll = BiliScrollController();
  final ScrollController _liveScroll = BiliScrollController();

  List<HotSearchWord> _hotWords = [];
  bool _loadingHotWords = true;
  List<String> _suggestions = [];
  int _suggestSeq = 0;
  Timer? _debounce;

  String _activeKeyword = '';
  int _activeTabIndex = 0;
  bool _hasSearched = false;
  bool _loading = false;
  bool _loadingMore = false;
  int _searchSeq = 0;
  String? _error;

  String _videoOrder = 'totalrank';
  int _videoDuration = 0;
  int _page = 1;

  List<VideoItem> _videos = [];
  List<BangumiItem> _bangumis = [];
  List<BangumiItem> _movies = [];
  List<BiliRelationUser> _users = [];
  List<LiveRoomItem> _liveRooms = [];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialKeyword);
    _focusNode.addListener(_onFocusChanged);
    _tabController = TabController(
      length: 5,
      vsync: this,
      animationDuration: const Duration(milliseconds: 200),
    )..addListener(_onTabChanged);
    _loadHotWords();

    final initial = widget.initialKeyword.trim();
    if (initial.isNotEmpty) {
      // Schedule post-frame so direct BV jumps never push synchronously during initState/build
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _performSearch(initial, recordHistory: true);
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging &&
        _hasSearched &&
        _tabController.index != _activeTabIndex) {
      _activeTabIndex = _tabController.index;
      _performSearch(
        _activeKeyword,
        resetPage: true,
        tabIndex: _tabController.index,
      );
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.removeListener(_onFocusChanged);
    _tabController.removeListener(_onTabChanged);
    _controller.dispose();
    _tabController.dispose();
    _focusNode.dispose();
    _searchFieldWidth.dispose();
    _discoveryScroll.dispose();
    _suggestionsScroll.dispose();
    _videoScroll.dispose();
    _bangumiScroll.dispose();
    _movieScroll.dispose();
    _userScroll.dispose();
    _liveScroll.dispose();
    super.dispose();
  }

  Future<void> _loadHotWords() async {
    if (mounted && !_loadingHotWords) {
      setState(() => _loadingHotWords = true);
    }
    try {
      final words = await SearchApi.fetchHotWords();
      if (!mounted) return;
      setState(() {
        _hotWords = words;
        _loadingHotWords = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingHotWords = false);
    }
  }

  void _onInputChanged(String text) {
    _debounce?.cancel();
    final seq = ++_suggestSeq;
    final trimmed = text.trim();
    if (trimmed.isEmpty || trimmed.contains('://') || trimmed.length > 100) {
      setState(() => _suggestions = []);
      return;
    }
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 260), () async {
      final list = await SearchApi.fetchSuggestions(trimmed);
      if (!mounted ||
          seq != _suggestSeq ||
          !_focusNode.hasFocus ||
          _controller.text.trim() != trimmed) {
        return;
      }
      setState(() => _suggestions = list);
    });
  }

  Future<void> _performSearch(
    String keyword, {
    bool resetPage = true,
    bool append = false,
    bool recordHistory = false,
    int? tabIndex,
  }) async {
    // Cancel pending suggestion debounce immediately so stale popups never appear over results
    _debounce?.cancel();
    _suggestSeq++;

    final kw = keyword.trim();
    if (kw.isEmpty) return;
    if (append && (_loading || _loadingMore)) return;

    final targetTab = tabIndex ?? _tabController.index;
    final targetPage = append ? _page + 1 : 1;
    _controller.text = kw;
    _focusNode.unfocus();

    if (AppNavigator.openVideoAddress(context, kw)) {
      setState(() => _suggestions = []);
      return;
    }

    final seq = ++_searchSeq;
    setState(() {
      _activeKeyword = kw;
      _activeTabIndex = targetTab;
      _hasSearched = true;
      _suggestions = [];
      if (resetPage && !append) _page = 1;
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _loadingMore = false;
      }
      _error = null;
    });

    if (recordHistory) {
      unawaited(AppState.instance.addSearchHistory(kw));
    }

    try {
      switch (targetTab) {
        case 0:
          final res = await SearchApi.searchVideos(
            keyword: kw,
            order: _videoOrder,
            duration: _videoDuration,
            page: targetPage,
          );
          if (!mounted || seq != _searchSeq) return;
          setState(() {
            _page = targetPage;
            if (append) {
              final existing = _videos.map((v) => v.bvid).toSet();
              _videos.addAll(res.where((v) => existing.add(v.bvid)));
            } else {
              _videos = res;
            }
            _loading = false;
            _loadingMore = false;
          });
        case 1:
          final res = await SearchApi.searchPgc(
            keyword: kw,
            searchType: 'media_bangumi',
            page: targetPage,
          );
          if (!mounted || seq != _searchSeq) return;
          setState(() {
            _page = targetPage;
            _bangumis = append ? [..._bangumis, ...res] : res;
            _loading = false;
            _loadingMore = false;
          });
        case 2:
          final res = await SearchApi.searchPgc(
            keyword: kw,
            searchType: 'media_ft',
            page: targetPage,
          );
          if (!mounted || seq != _searchSeq) return;
          setState(() {
            _page = targetPage;
            _movies = append ? [..._movies, ...res] : res;
            _loading = false;
            _loadingMore = false;
          });
        case 3:
          final res = await SearchApi.searchUsers(
            keyword: kw,
            page: targetPage,
          );
          if (!mounted || seq != _searchSeq) return;
          setState(() {
            _page = targetPage;
            _users = append ? [..._users, ...res] : res;
            _loading = false;
            _loadingMore = false;
          });
        case 4:
          final res = await SearchApi.searchLive(keyword: kw, page: targetPage);
          if (!mounted || seq != _searchSeq) return;
          setState(() {
            _page = targetPage;
            _liveRooms = append ? [..._liveRooms, ...res] : res;
            _loading = false;
            _loadingMore = false;
          });
      }
    } catch (e) {
      if (!mounted || seq != _searchSeq) return;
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
    final theme = Theme.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Scaffold(
          appBar: BiliWindowAppBar(
            interactiveTitle: true,
            title: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Row(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        if ((_searchFieldWidth.value - constraints.maxWidth)
                                .abs() >
                            0.5) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) {
                              _searchFieldWidth.value = constraints.maxWidth;
                            }
                          });
                        }
                        return TapRegion(
                          groupId: _searchTapGroupId,
                          onTapOutside: (_) {
                            if (_focusNode.hasFocus) _focusNode.unfocus();
                          },
                          child: CompositedTransformTarget(
                            link: _searchFieldLink,
                            child: SizedBox(
                              height: 38,
                              child: TextField(
                                controller: _controller,
                                focusNode: _focusNode,
                                onChanged: _onInputChanged,
                                onSubmitted: (v) =>
                                    _performSearch(v, recordHistory: true),
                                decoration: InputDecoration(
                                  hintText: '搜索或粘贴视频、评论链接',
                                  prefixIcon: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: BiliSearchVectorIcon(
                                      size: 17,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  suffixIcon: _controller.text.isNotEmpty
                                      ? IconButton(
                                          tooltip: '清空',
                                          icon: const Icon(
                                            Icons.clear,
                                            size: 16,
                                          ),
                                          onPressed: () {
                                            _debounce?.cancel();
                                            _suggestSeq++;
                                            _searchSeq++;
                                            _controller.clear();
                                            setState(() {
                                              _activeKeyword = '';
                                              _page = 1;
                                              _loading = false;
                                              _loadingMore = false;
                                              _suggestions = [];
                                              _hasSearched = false;
                                              _error = null;
                                            });
                                          },
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  BiliPressScale(
                    child: FilledButton(
                      onPressed: () =>
                          _performSearch(_controller.text, recordHistory: true),
                      child: const Text('搜索'),
                    ),
                  ),
                ],
              ),
            ),
            bottom: _hasSearched
                ? SectionTabs(
                    controller: _tabController,
                    onTap: (idx) {
                      if (_hasSearched && idx != _activeTabIndex) {
                        _activeTabIndex = idx;
                        _performSearch(
                          _activeKeyword,
                          resetPage: true,
                          tabIndex: idx,
                        );
                      }
                    },
                    tabs: const [
                      Tab(text: '视频'),
                      Tab(text: '番剧'),
                      Tab(text: '影视'),
                      Tab(text: 'UP 主'),
                      Tab(text: '直播'),
                    ],
                  )
                : null,
          ),
          body: !_hasSearched
              ? _buildDiscoveryBody(theme)
              : _buildResultBody(theme),
        ),
        Positioned(
          left: 0,
          top: 0,
          child: CompositedTransformFollower(
            link: _searchFieldLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomLeft,
            followerAnchor: Alignment.topLeft,
            offset: const Offset(0, 6),
            child: ValueListenableBuilder<double>(
              valueListenable: _searchFieldWidth,
              builder: (context, fieldWidth, _) {
                return SizedBox(
                  width: fieldWidth,
                  child: TextFieldTapRegion(
                    child: TapRegion(
                      groupId: _searchTapGroupId,
                      child: BiliOriginPopover(
                        visible: _suggestions.isNotEmpty && _focusNode.hasFocus,
                        origin: Alignment.topCenter,
                        builder: (_) => Material(
                          color: Colors.transparent,
                          child: Container(
                            constraints: const BoxConstraints(maxHeight: 320),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(
                                BiliTheme.rMd,
                              ),
                              border: Border.all(color: theme.dividerColor),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: theme.brightness == Brightness.dark
                                        ? 0.42
                                        : 0.14,
                                  ),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                BiliTheme.rMd,
                              ),
                              child: Scrollbar(
                                controller: _suggestionsScroll,
                                child: ListView.builder(
                                  controller: _suggestionsScroll,
                                  shrinkWrap: true,
                                  itemCount: _suggestions.length,
                                  itemBuilder: (context, index) {
                                    final term = _suggestions[index];
                                    return ListTile(
                                      dense: true,
                                      leading: BiliSearchVectorIcon(
                                        size: 16,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                      title: Text(
                                        term,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      onTap: () => _performSearch(
                                        term,
                                        recordHistory: true,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDiscoveryBody(ThemeData theme) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final history = AppState.instance.searchHistory;
        return Scrollbar(
          controller: _discoveryScroll,
          child: ListView(
            controller: _discoveryScroll,
            padding: const EdgeInsets.all(24),
            children: [
              if (history.isNotEmpty) ...[
                Row(
                  children: [
                    const Text(
                      '搜索历史',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => AppState.instance.clearSearchHistory(),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('清空'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: history
                      .map(
                        (word) => _SearchHistoryChip(
                          label: word,
                          onTap: () =>
                              _performSearch(word, recordHistory: true),
                          onDelete: () =>
                              AppState.instance.removeSearchHistory(word),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 28),
              ],
              const Text(
                'bilibili 热搜',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              if (_loadingHotWords)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: BiliTvLoadingIndicator(
                      size: 32,
                      label: '加载热搜…',
                    ),
                  ),
                )
              else if (_hotWords.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Text(
                        '暂未获取到热搜榜单',
                        style: TextStyle(
                          fontSize: 13,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: _loadHotWords,
                        icon: const Icon(Icons.refresh, size: 15),
                        label: const Text('重试'),
                      ),
                    ],
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 780),
                  child: _buildHotTrendingTwoColumnList(theme),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHotTrendingTwoColumnList(ThemeData theme) {
    final items = _hotWords.take(10).toList(growable: false);
    final rowCount = (items.length + 1) ~/ 2;
    return Column(
      children: List.generate(rowCount, (row) {
        final leftIdx = row * 2;
        final rightIdx = leftIdx + 1;
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              Expanded(
                child: _SearchHotTrendingItem(
                  rank: leftIdx + 1,
                  word: items[leftIdx],
                  onTap: () => _performSearch(
                    items[leftIdx].keyword,
                    recordHistory: true,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: rightIdx < items.length
                    ? _SearchHotTrendingItem(
                        rank: rightIdx + 1,
                        word: items[rightIdx],
                        onTap: () => _performSearch(
                          items[rightIdx].keyword,
                          recordHistory: true,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildResultBody(ThemeData theme) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final error = _error == null
        ? null
        : BiliEmptyStateIllustration(
            type: BiliEmptyIllustrationType.networkError,
            message: '搜索失败：$_error',
            actionLabel: '重试',
            onAction: () => _performSearch(_activeKeyword),
          );
    if (_activeTabIndex != 0) {
      if (_loading) {
        if (_activeTabIndex == 1 || _activeTabIndex == 2) {
          return const BiliSearchPosterSkeleton();
        }
        return const BiliListSkeleton(
          itemCount: 6,
          padding: EdgeInsets.all(16),
          avatarSize: 44,
        );
      }
      if (error != null) return error;
    }

    switch (_activeTabIndex) {
      case 0:
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final entry in const [
                      ('totalrank', '综合排序'),
                      ('click', '最多播放'),
                      ('pubdate', '最新发布'),
                      ('dm', '最多弹幕'),
                      ('stow', '最多收藏'),
                    ])
                      ChoiceChip(
                        label: Text(entry.$2),
                        selected: _videoOrder == entry.$1,
                        onSelected: (_) {
                          setState(() => _videoOrder = entry.$1);
                          _performSearch(_activeKeyword);
                        },
                      ),
                    const SizedBox(width: 8),
                    _buildDurationMenuButton(theme),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const BiliVideoSkeletonGrid()
                  : error ??
                        (_videos.isEmpty
                            ? const BiliEmptyStateIllustration(
                                type: BiliEmptyIllustrationType.searchEmpty,
                                message: '未找到相关视频',
                                subtitle: '换个关键词或调整时长筛选',
                              )
                            : Stack(
                                children: [
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      return Scrollbar(
                                        controller: _videoScroll,
                                        child: CustomScrollView(
                                          controller: _videoScroll,
                                          slivers: [
                                            SliverPadding(
                                              padding: videoGridPadding,
                                              sliver: SliverGrid(
                                                delegate: SliverChildBuilderDelegate((
                                                  context,
                                                  index,
                                                ) {
                                                  final v = _videos[index];
                                                  return BiliStaggerItem(
                                                    index: index,
                                                    child: VideoCard(
                                                      video: v,
                                                      onTap: () =>
                                                          AppNavigator.openVideo(
                                                            context,
                                                            bvid: v.bvid,
                                                            aid: v.aid,
                                                            title: v.title,
                                                            cover: v.cover,
                                                          ),
                                                      onUpTap: () =>
                                                          AppNavigator.openSpace(
                                                            context,
                                                            v.ownerMid,
                                                            uname: v.ownerName,
                                                          ),
                                                    ),
                                                  );
                                                }, childCount: _videos.length),
                                                gridDelegate: videoGridDelegate(
                                                  constraints.maxWidth,
                                                  textScale,
                                                ),
                                              ),
                                            ),
                                            SliverToBoxAdapter(
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 24,
                                                ),
                                                child: Center(
                                                  child: AnimatedSwitcher(
                                                    duration:
                                                        BiliMotion.resolveDuration(
                                                          context,
                                                          BiliMotion.hover,
                                                        ),
                                                    switchInCurve:
                                                        BiliMotion.easeOutExpo,
                                                    switchOutCurve:
                                                        BiliMotion.easeOutExit,
                                                    child: _loadingMore
                                                        ? const KeyedSubtree(
                                                            key: ValueKey(
                                                              'search_loading',
                                                            ),
                                                            child:
                                                                BiliTvLoadingIndicator(
                                                                  size: 26,
                                                                ),
                                                          )
                                                        : TextButton.icon(
                                                            key: const ValueKey(
                                                              'search_more',
                                                            ),
                                                            onPressed: () {
                                                              _performSearch(
                                                                _activeKeyword,
                                                                resetPage:
                                                                    false,
                                                                append: true,
                                                              );
                                                            },
                                                            icon: const Icon(
                                                              Icons.expand_more,
                                                            ),
                                                            label: const Text(
                                                              '加载下一页',
                                                            ),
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
                                    child: BiliBackToTopButton(
                                      controller: _videoScroll,
                                    ),
                                  ),
                                ],
                              )),
            ),
          ],
        );
      case 1:
      case 2:
        final isBangumi = _activeTabIndex == 1;
        final list = isBangumi ? _bangumis : _movies;
        final controller = isBangumi ? _bangumiScroll : _movieScroll;
        if (list.isEmpty) {
          return BiliEmptyStateIllustration(
            type: BiliEmptyIllustrationType.searchEmpty,
            message: isBangumi ? '未找到相关番剧' : '未找到相关影视',
            subtitle: '换个关键词试试',
          );
        }
        return Scrollbar(
          controller: controller,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: ListView.separated(
                controller: controller,
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final b = list[index];
                  final scoreText = FormatUtils.formatScore(b.score);
                  final descText = FormatUtils.safeText(b.desc, '');
                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(BiliTheme.rMd),
                      onTap: () => AppNavigator.openBangumi(context, b),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            BiliImage(
                              url: b.cover,
                              width: 100,
                              height: 136,
                              thumbType: BiliThumbType.poster,
                              borderRadius: BorderRadius.circular(
                                BiliTheme.rSm,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    FormatUtils.safeText(b.title, ''),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (scoreText.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      '评分 $scoreText',
                                      style: const TextStyle(
                                        color: Color(0xFFFF9800),
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                  if (descText.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      descText,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      case 3:
        if (_users.isEmpty) {
          return const BiliEmptyStateIllustration(
            type: BiliEmptyIllustrationType.searchEmpty,
            message: '未找到相关 UP 主',
            subtitle: '检查昵称或换个关键词试试',
          );
        }
        return Scrollbar(
          controller: _userScroll,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: ListView.separated(
                controller: _userScroll,
                padding: const EdgeInsets.all(16),
                itemCount: _users.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final u = _users[index];
                  final sign = FormatUtils.safeText(u.sign, '');
                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: BiliAvatar(url: u.face, radius: 24),
                      title: Text(
                        FormatUtils.safeText(u.uname, 'UP 主'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        sign.isEmpty
                            ? '粉丝 ${FormatUtils.formatCount(u.fans)} · 投稿 ${u.videos}'
                            : '粉丝 ${FormatUtils.formatCount(u.fans)} · 投稿 ${u.videos}\n$sign',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => AppNavigator.openSpace(
                        context,
                        u.mid,
                        uname: u.uname,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      case 4:
        if (_liveRooms.isEmpty) {
          return const BiliEmptyStateIllustration(
            type: BiliEmptyIllustrationType.searchEmpty,
            message: '未找到相关直播间',
            subtitle: '换个关键词试试',
          );
        }
        return Scrollbar(
          controller: _liveScroll,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: ListView.separated(
                controller: _liveScroll,
                padding: const EdgeInsets.all(16),
                itemCount: _liveRooms.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final room = _liveRooms[index];
                  final area = FormatUtils.safeText(room.areaName, '');
                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(BiliTheme.rMd),
                      onTap: () => AppNavigator.openLiveRoom(context, room),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Stack(
                              children: [
                                BiliImage(
                                  url: room.cover,
                                  width: 160,
                                  height: 90,
                                  thumbType: BiliThumbType.smallThumb,
                                  borderRadius: BorderRadius.circular(
                                    BiliTheme.rSm,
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
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        BiliLiveEqualizerIcon(
                                          color: Colors.white,
                                          size: 10,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          '直播中',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: SizedBox(
                                height: 90,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      FormatUtils.safeText(room.title, '直播间'),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        height: 1.35,
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        BiliAvatar(url: room.face, radius: 10),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            FormatUtils.safeText(
                                              room.uname,
                                              '',
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                        if (area.isNotEmpty) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: theme
                                                  .colorScheme
                                                  .surfaceContainerHighest,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    BiliTheme.rXs,
                                                  ),
                                            ),
                                            child: Text(
                                              area,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                        const SizedBox(width: 12),
                                        const BiliPlayCountIcon(
                                          color: BiliTheme.biliPink,
                                          size: 13,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          room.watchedText.isNotEmpty
                                              ? room.watchedText
                                              : FormatUtils.formatCount(
                                                  room.online,
                                                ),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: BiliTheme.biliPink,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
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
              ),
            ),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildDurationMenuButton(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    const options = <(int, String)>[
      (0, '全部时长'),
      (1, '10分钟以下'),
      (2, '10-30分钟'),
      (3, '30-60分钟'),
      (4, '60分钟以上'),
    ];
    final currentLabel = options
        .firstWhere((e) => e.$1 == _videoDuration, orElse: () => options.first)
        .$2;
    final active = _videoDuration != 0;

    return BiliOriginMenuButton<int>(
      minWidth: 138,
      tooltip: '按视频时长筛选',
      items: [
        for (final opt in options)
          BiliOriginMenuItem<int>(
            value: opt.$1,
            label: opt.$2,
            selected: opt.$1 == _videoDuration,
          ),
      ],
      onSelected: (v) {
        if (v != _videoDuration) {
          setState(() => _videoDuration = v);
          _performSearch(_activeKeyword);
        }
      },
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active
              ? theme.colorScheme.primary.withValues(
                  alpha: isDark ? 0.22 : 0.12,
                )
              : (isDark ? BiliTheme.darkFill : BiliTheme.lightBg),
          borderRadius: BorderRadius.circular(BiliTheme.rSm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              currentLabel,
              style: BiliTheme.textStyle(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                color: active
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: active
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchHistoryChip extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _SearchHistoryChip({
    required this.label,
    required this.onTap,
    required this.onDelete,
  });

  @override
  State<_SearchHistoryChip> createState() => _SearchHistoryChipState();
}

class _SearchHistoryChipState extends State<_SearchHistoryChip> {
  bool _hovered = false;
  bool _deleteHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final bg = _hovered
        ? (isDark ? BiliTheme.darkCard : BiliTheme.lightFill)
        : (isDark ? BiliTheme.darkFill : BiliTheme.lightBg);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _deleteHovered = false;
      }),
      child: BiliPressScale(
        pressedScale: 0.97,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
          curve: BiliMotion.easeOutExpo,
          padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(BiliTheme.rSm),
            border: Border.all(
              color: _hovered
                  ? primary.withValues(alpha: 0.35)
                  : theme.dividerColor.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BiliTheme.textStyle(
                    fontSize: 12.5,
                    color: _hovered ? primary : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _deleteHovered = true),
                onExit: (_) => setState(() => _deleteHovered = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onDelete,
                  child: AnimatedOpacity(
                    opacity: _hovered ? 1.0 : 0.45,
                    duration: BiliMotion.resolveDuration(
                      context,
                      const Duration(milliseconds: 120),
                    ),
                    child: Container(
                      width: 18,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _deleteHovered
                            ? theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.16 : 0.10,
                              )
                            : Colors.transparent,
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 13,
                        color: _deleteHovered
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchHotTrendingItem extends StatefulWidget {
  final int rank;
  final HotSearchWord word;
  final VoidCallback onTap;

  const _SearchHotTrendingItem({
    required this.rank,
    required this.word,
    required this.onTap,
  });

  @override
  State<_SearchHotTrendingItem> createState() => _SearchHotTrendingItemState();
}

class _SearchHotTrendingItemState extends State<_SearchHotTrendingItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final rankColor = switch (widget.rank) {
      1 => const Color(0xFFFF4D4F),
      2 => const Color(0xFFFF661A),
      3 => const Color(0xFFFF922B),
      _ => isDark ? BiliTheme.darkTextMuted : BiliTheme.lightTextMuted,
    };

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
          curve: BiliMotion.easeOutExpo,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: _hovered
                ? theme.colorScheme.surfaceContainerHighest
                : Colors.transparent,
            borderRadius: BorderRadius.circular(BiliTheme.rSm),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  '${widget.rank}',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: widget.rank <= 3
                        ? FontWeight.w700
                        : FontWeight.w400,
                    color: rankColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  widget.word.showName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: _hovered
                        ? BiliTheme.linkColorFor(theme.brightness)
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (widget.word.iconUrl.isNotEmpty) ...[
                const SizedBox(width: 6),
                BiliImage(
                  url: widget.word.iconUrl,
                  width: 15,
                  height: 15,
                  fit: BoxFit.contain,
                  thumbType: BiliThumbType.micro,
                  borderRadius: BorderRadius.circular(3),
                  errorWidget: const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
