import 'package:material_ui/material_ui.dart';
import '../../core/api/feed_api.dart';
import '../../core/constants/bili_constants.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_skeleton.dart';
import '../../widgets/video_card.dart';

class PartitionsPage extends StatefulWidget {
  const PartitionsPage({super.key});

  @override
  State<PartitionsPage> createState() => _PartitionsPageState();
}

class _PartitionsPageState extends State<PartitionsPage> {
  int _selectedRid = 1; // 默认动画分区
  int _sortMode = 0; // 0: 分区最新, 1: 近期热门
  final List<VideoItem> _items = [];
  bool _loading = true;
  int _page = 1;
  String? _error;

  static IconData _iconFor(String key) {
    return switch (key) {
      'all' => Icons.apps_rounded,
      'animation' => Icons.auto_awesome_rounded,
      'music' => Icons.music_note_rounded,
      'dance' => Icons.accessibility_new_rounded,
      'game' => Icons.sports_esports_rounded,
      'knowledge' => Icons.school_rounded,
      'tech' => Icons.memory_rounded,
      'sports' => Icons.sports_basketball_rounded,
      'car' => Icons.directions_car_rounded,
      'life' => Icons.coffee_rounded,
      'food' => Icons.restaurant_rounded,
      'animal' => Icons.pets_rounded,
      'kichiku' => Icons.theater_comedy_rounded,
      'fashion' => Icons.checkroom_rounded,
      'entertainment' => Icons.star_rounded,
      'cinephile' => Icons.movie_rounded,
      _ => Icons.category_rounded,
    };
  }

  @override
  void initState() {
    super.initState();
    _loadFeed();
  }

  Future<void> _loadFeed({bool append = false}) async {
    if (!append) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 1;
      });
    }
    try {
      final list = _sortMode == 0
          ? await FeedApi.fetchRegionFeed(
              rid: _selectedRid,
              page: _page,
              pageSize: 24,
            )
          : await FeedApi.fetchRegionHot(rid: _selectedRid);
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
    final theme = Theme.of(context);
    final partitions = BiliConstants.partitions.where((p) => p.rid != 0).toList();

    return Row(
      children: [
        // Left partition rail
        Container(
          width: 148,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              right: BorderSide(color: theme.dividerColor.withValues(alpha: 0.6)),
            ),
          ),
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            itemCount: partitions.length,
            itemBuilder: (context, index) {
              final p = partitions[index];
              final selected = p.rid == _selectedRid;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: ListTile(
                  dense: true,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  selected: selected,
                  selectedTileColor: BiliTheme.biliPink.withValues(alpha: 0.12),
                  selectedColor: BiliTheme.biliPink,
                  leading: Icon(_iconFor(p.iconName), size: 18),
                  title: Text(
                    p.name,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  onTap: () {
                    if (!selected) {
                      setState(() => _selectedRid = p.rid);
                      _loadFeed();
                    }
                  },
                ),
              );
            },
          ),
        ),
        // Right partition feed
        Expanded(
          child: Column(
            children: [
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    Text(
                      '${partitions.firstWhere((p) => p.rid == _selectedRid).name}分区',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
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
                      icon: const Icon(Icons.refresh),
                      onPressed: () => _loadFeed(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const BiliVideoSkeletonGrid(itemCount: 12)
                    : _error != null && _items.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('加载失败：$_error'),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed: _loadFeed,
                                  child: const Text('重试'),
                                ),
                              ],
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final cols = calcVideoGridCrossAxisCount(
                                constraints.maxWidth,
                              );
                              return CustomScrollView(
                                slivers: [
                                  SliverPadding(
                                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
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
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: const EdgeInsets.only(bottom: 24),
                                      child: Center(
                                        child: TextButton.icon(
                                          onPressed: () {
                                            _page++;
                                            _loadFeed(append: true);
                                          },
                                          icon: const Icon(Icons.expand_more),
                                          label: const Text('加载更多'),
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
          ),
        ),
      ],
    );
  }
}
