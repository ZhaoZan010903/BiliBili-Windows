import 'package:material_ui/material_ui.dart';
import '../../core/api/feed_api.dart';
import '../../core/constants/bili_constants.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/format_utils.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_icons.dart';
import '../../widgets/bili_skeleton.dart';
import '../../widgets/video_card.dart';

class PartitionsPage extends StatefulWidget {
  const PartitionsPage({super.key});

  @override
  State<PartitionsPage> createState() => _PartitionsPageState();
}

class _PartitionsPageState extends State<PartitionsPage> {
  final ScrollController _railScrollController = ScrollController();
  final ScrollController _gridScrollController = ScrollController();

  int _selectedRid = 1; // 默认动画分区
  int _sortMode = 0; // 0: 分区最新, 1: 近期热门
  final List<VideoItem> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 1;
  int _loadSeq = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _gridScrollController.addListener(_onGridScroll);
    _loadFeed();
  }

  @override
  void dispose() {
    _gridScrollController.removeListener(_onGridScroll);
    _railScrollController.dispose();
    _gridScrollController.dispose();
    super.dispose();
  }

  void _onGridScroll() {
    if (!_gridScrollController.hasClients) return;
    if (_gridScrollController.position.pixels >=
            _gridScrollController.position.maxScrollExtent - 300 &&
        _hasMore &&
        !_loading &&
        !_loadingMore &&
        _sortMode == 0) {
      _loadFeed(append: true);
    }
  }

  Future<void> _loadFeed({bool append = false}) async {
    if (append && (!_hasMore || _loading || _loadingMore || _sortMode == 1)) {
      return;
    }
    final seq = ++_loadSeq;
    final nextPage = append ? _page + 1 : 1;

    if (!append) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        _page = 1;
        _hasMore = _sortMode == 0;
      });
      if (_gridScrollController.hasClients) {
        _gridScrollController.jumpTo(0);
      }
    } else {
      setState(() => _loadingMore = true);
    }

    try {
      final list = _sortMode == 0
          ? await FeedApi.fetchRegionFeed(
              rid: _selectedRid,
              page: nextPage,
              pageSize: 24,
            )
          : await FeedApi.fetchRegionHot(rid: _selectedRid);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _page = nextPage;
        if (!append) {
          _items
            ..clear()
            ..addAll(list);
          // 近期热门 is a single-page ranking API — disable pagination cleanly
          _hasMore = _sortMode == 0 && list.isNotEmpty;
        } else {
          final existing = _items.map((e) => e.bvid).toSet();
          final dedup =
              list.where((e) => existing.add(e.bvid)).toList(growable: false);
          _items.addAll(dedup);
          _hasMore = dedup.isNotEmpty;
        }
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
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
    final isDark = theme.brightness == Brightness.dark;
    final partitions =
        BiliConstants.partitions.where((p) => p.rid != 0).toList();
    final activeIndex = partitions
        .indexWhere((p) => p.rid == _selectedRid)
        .clamp(0, partitions.length - 1);
    final activePartition = partitions[activeIndex];
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0) * AppState.instance.fontScale;
    const railSlotHeight = 40.0;

    return Row(
      children: [
        // Left partition rail (dedicated ScrollController + Scrollbar + spring pill)
        Container(
          width: 148,
          decoration: BoxDecoration(
            color: isDark ? BiliTheme.darkSidebar : BiliTheme.lightBg,
            border: Border(
              right:
                  BorderSide(color: theme.dividerColor.withValues(alpha: 0.7)),
            ),
          ),
          child: Scrollbar(
            controller: _railScrollController,
            child: SingleChildScrollView(
              controller: _railScrollController,
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final p in partitions)
                        _PartitionRailTile(
                          partition: p,
                          height: railSlotHeight,
                          selected: p.rid == _selectedRid,
                          onTap: () {
                            if (p.rid != _selectedRid) {
                              setState(() => _selectedRid = p.rid);
                              _loadFeed();
                            }
                          },
                        ),
                    ],
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    child: BiliSpringPillIndicator(
                      index: activeIndex,
                      slotHeight: railSlotHeight,
                      pillWidth: 3.0,
                      pillHeight: 18.0,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Right partition feed (separate dedicated ScrollController + Scrollbar)
        Expanded(
          child: Column(
            children: [
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: theme.dividerColor.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${activePartition.name}分区',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    ChoiceChip(
                      label: const Text('最新投稿'),
                      selected: _sortMode == 0,
                      onSelected: (_) {
                        if (_sortMode != 0) {
                          setState(() => _sortMode = 0);
                          _loadFeed();
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('近期热门'),
                      selected: _sortMode == 1,
                      onSelected: (_) {
                        if (_sortMode != 1) {
                          setState(() => _sortMode = 1);
                          _loadFeed();
                        }
                      },
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '刷新',
                      icon: BiliRefreshVectorIcon(
                        color: theme.colorScheme.onSurface,
                        size: 17,
                      ),
                      onPressed: () => _loadFeed(),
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
                            padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
                          )
                        : _error != null && _items.isEmpty
                            ? BiliEmptyStateIllustration(
                                type: BiliEmptyIllustrationType.networkError,
                                message: '加载失败：$_error',
                                actionLabel: '重试',
                                onAction: _loadFeed,
                              )
                            : _items.isEmpty
                                ? BiliEmptyStateIllustration(
                                    type: BiliEmptyIllustrationType.empty,
                                    message: '该分区暂无内容',
                                    actionLabel: '刷新试试',
                                    onAction: _loadFeed,
                                  )
                                : LayoutBuilder(
                                    builder: (context, constraints) {
                                      final cols = calcVideoGridCrossAxisCount(
                                        constraints.maxWidth,
                                      );
                                      return Scrollbar(
                                        controller: _gridScrollController,
                                        child: CustomScrollView(
                                          controller: _gridScrollController,
                                          slivers: [
                                            SliverPadding(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                16,
                                                12,
                                                16,
                                                16,
                                              ),
                                              sliver: SliverGrid(
                                                key: ValueKey<String>(
                                                  '${_selectedRid}_$_sortMode',
                                                ),
                                                delegate:
                                                    SliverChildBuilderDelegate(
                                                  (context, index) {
                                                    final video = _items[index];
                                                    return BiliStaggerItem(
                                                      index: index,
                                                      child: VideoCard(
                                                        video: video,
                                                        onTap: () =>
                                                            AppNavigator
                                                                .openVideo(
                                                          context,
                                                          bvid: video.bvid,
                                                          aid: video.aid,
                                                          cid: video.cid,
                                                          title: video.title,
                                                          cover: video.cover,
                                                        ),
                                                        onUpTap: () =>
                                                            AppNavigator
                                                                .openSpace(
                                                          context,
                                                          video.ownerMid,
                                                          uname:
                                                              video.ownerName,
                                                        ),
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
                                            SliverToBoxAdapter(
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 24,
                                                ),
                                                child: Center(
                                                  child: _loadingMore
                                                      ? const BiliTvLoadingIndicator(
                                                          size: 26,
                                                        )
                                                      : _hasMore
                                                          ? TextButton.icon(
                                                              onPressed: () =>
                                                                  _loadFeed(
                                                                append: true,
                                                              ),
                                                              icon: const Icon(
                                                                Icons
                                                                    .expand_more,
                                                              ),
                                                              label: const Text(
                                                                '加载更多',
                                                              ),
                                                            )
                                                          : Text(
                                                              _sortMode == 1
                                                                  ? '已展示全部近期热门'
                                                                  : '没有更多内容了',
                                                              style: TextStyle(
                                                                fontSize: 12.5,
                                                                color: theme
                                                                    .colorScheme
                                                                    .onSurfaceVariant,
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
                      child:
                          BiliBackToTopButton(controller: _gridScrollController),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PartitionRailTile extends StatefulWidget {
  final BiliPartition partition;
  final double height;
  final bool selected;
  final VoidCallback onTap;

  const _PartitionRailTile({
    required this.partition,
    required this.height,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_PartitionRailTile> createState() => _PartitionRailTileState();
}

class _PartitionRailTileState extends State<_PartitionRailTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final selected = widget.selected;
    final primary = theme.colorScheme.primary;
    final bg = selected
        ? primary.withValues(alpha: isDark ? 0.16 : 0.11)
        : (_hovered
            ? (isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.black.withValues(alpha: 0.04))
            : Colors.transparent);

    return SizedBox(
      height: widget.height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: BiliPressScale(
            pressedScale: 0.97,
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
              curve: BiliMotion.easeOutExpo,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(BiliTheme.rMd),
              ),
              child: Row(
                children: [
                  BiliPartitionVectorIcon(
                    rid: widget.partition.rid,
                    color: selected
                        ? primary
                        : (_hovered
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.onSurfaceVariant),
                    size: 17,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.partition.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BiliTheme.textStyle(
                        fontSize: 13.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w400,
                        color: selected
                            ? primary
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
