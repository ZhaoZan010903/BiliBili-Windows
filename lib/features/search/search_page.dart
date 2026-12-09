import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../core/api/search_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/user_models.dart';
import '../../models/video_models.dart';
import '../../widgets/video_card.dart';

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

  List<HotSearchWord> _hotWords = [];
  List<String> _suggestions = [];
  Timer? _debounce;

  String _activeKeyword = '';
  bool _hasSearched = false;
  bool _loading = false;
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
    _tabController = TabController(length: 5, vsync: this)
      ..addListener(() {
        if (!_tabController.indexIsChanging && _hasSearched) {
          _performSearch(_activeKeyword, resetPage: true);
        }
      });
    _loadHotWords();
    if (widget.initialKeyword.trim().isNotEmpty) {
      _performSearch(widget.initialKeyword.trim());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _tabController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadHotWords() async {
    final words = await SearchApi.fetchHotWords();
    if (mounted) {
      setState(() => _hotWords = words);
    }
  }

  void _onInputChanged(String text) {
    _debounce?.cancel();
    if (text.trim().isEmpty) {
      setState(() => _suggestions = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 260), () async {
      final list = await SearchApi.fetchSuggestions(text.trim());
      if (mounted) {
        setState(() => _suggestions = list);
      }
    });
  }

  Future<void> _performSearch(
    String keyword, {
    bool resetPage = true,
    bool append = false,
  }) async {
    final kw = keyword.trim();
    if (kw.isEmpty) return;
    _controller.text = kw;
    _focusNode.unfocus();

    // Direct BV jump support
    final bvMatch = RegExp(r'^(BV[0-9A-Za-z]{10})$').firstMatch(kw);
    if (bvMatch != null) {
      AppNavigator.openVideo(context, bvid: bvMatch.group(1)!);
      return;
    }

    await AppState.instance.addSearchHistory(kw);

    setState(() {
      _activeKeyword = kw;
      _hasSearched = true;
      _suggestions = [];
      if (resetPage) _page = 1;
      if (!append) _loading = true;
      _error = null;
    });

    try {
      switch (_tabController.index) {
        case 0:
          final res = await SearchApi.searchVideos(
            keyword: kw,
            order: _videoOrder,
            duration: _videoDuration,
            page: _page,
          );
          if (!mounted) return;
          setState(() {
            if (append) {
              _videos.addAll(res);
            } else {
              _videos = res;
            }
            _loading = false;
          });
        case 1:
          final res = await SearchApi.searchPgc(
            keyword: kw,
            searchType: 'media_bangumi',
            page: _page,
          );
          if (!mounted) return;
          setState(() {
            _bangumis = append ? [..._bangumis, ...res] : res;
            _loading = false;
          });
        case 2:
          final res = await SearchApi.searchPgc(
            keyword: kw,
            searchType: 'media_ft',
            page: _page,
          );
          if (!mounted) return;
          setState(() {
            _movies = append ? [..._movies, ...res] : res;
            _loading = false;
          });
        case 3:
          final res = await SearchApi.searchUsers(keyword: kw, page: _page);
          if (!mounted) return;
          setState(() {
            _users = append ? [..._users, ...res] : res;
            _loading = false;
          });
        case 4:
          final res = await SearchApi.searchLive(keyword: kw, page: _page);
          if (!mounted) return;
          setState(() {
            _liveRooms = append ? [..._liveRooms, ...res] : res;
            _loading = false;
          });
      }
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
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    onChanged: _onInputChanged,
                    onSubmitted: (v) => _performSearch(v),
                    decoration: InputDecoration(
                      hintText: '搜索视频、番剧、UP主、直播间或直接输入 BV 号...',
                      prefixIcon: const Icon(Icons.search, size: 19),
                      suffixIcon: _controller.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 16),
                              onPressed: () {
                                _controller.clear();
                                setState(() {
                                  _suggestions = [];
                                  _hasSearched = false;
                                });
                              },
                            )
                          : null,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () => _performSearch(_controller.text),
                child: const Text('搜索'),
              ),
            ],
          ),
        ),
        bottom: _hasSearched
            ? TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: const [
                  Tab(text: '视频'),
                  Tab(text: '番剧'),
                  Tab(text: '影视'),
                  Tab(text: 'UP主'),
                  Tab(text: '直播'),
                ],
              )
            : null,
      ),
      body: Stack(
        children: [
          if (!_hasSearched)
            _buildDiscoveryBody(theme)
          else
            _buildResultBody(theme),
          if (_suggestions.isNotEmpty && _focusNode.hasFocus)
            Positioned(
              left: 56,
              right: 90,
              top: 4,
              child: Material(
                elevation: 8,
                borderRadius: BorderRadius.circular(12),
                color: theme.colorScheme.surface,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _suggestions.length,
                    itemBuilder: (context, index) {
                      final term = _suggestions[index];
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.search, size: 17),
                        title: Text(term),
                        onTap: () => _performSearch(term),
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDiscoveryBody(ThemeData theme) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final history = AppState.instance.searchHistory;
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (history.isNotEmpty) ...[
              Row(
                children: [
                  const Text(
                    '搜索历史',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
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
                      (word) => InputChip(
                        label: Text(word),
                        onPressed: () => _performSearch(word),
                        onDeleted: () =>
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
            if (_hotWords.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text('正在获取热搜词...'),
              )
            else
              Wrap(
                spacing: 12,
                runSpacing: 10,
                children: List.generate(_hotWords.length, (index) {
                  final w = _hotWords[index];
                  return ActionChip(
                    avatar: Text(
                      '${index + 1}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: index < 3
                            ? BiliTheme.biliPink
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    label: Text(w.showName),
                    onPressed: () => _performSearch(w.keyword),
                  );
                }),
              ),
          ],
        );
      },
    );
  }

  Widget _buildResultBody(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('搜索失败：$_error'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => _performSearch(_activeKeyword),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }

    switch (_tabController.index) {
      case 0:
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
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
                  const SizedBox(width: 12),
                  DropdownButton<int>(
                    value: _videoDuration,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('全部时长')),
                      DropdownMenuItem(value: 1, child: Text('10分钟以下')),
                      DropdownMenuItem(value: 2, child: Text('10-30分钟')),
                      DropdownMenuItem(value: 3, child: Text('30-60分钟')),
                      DropdownMenuItem(value: 4, child: Text('60分钟以上')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _videoDuration = v);
                        _performSearch(_activeKeyword);
                      }
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: _videos.isEmpty
                  ? const Center(child: Text('未找到相关视频'))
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
                                    final v = _videos[index];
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
                                  childCount: _videos.length,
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
                                      _performSearch(
                                        _activeKeyword,
                                        resetPage: false,
                                        append: true,
                                      );
                                    },
                                    icon: const Icon(Icons.expand_more),
                                    label: const Text('加载下一页'),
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
      case 1:
      case 2:
        final list = _tabController.index == 1 ? _bangumis : _movies;
        if (list.isEmpty) return const Center(child: Text('未找到相关番剧/影视'));
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final b = list[index];
            return Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => AppNavigator.openBangumi(context, b),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      BiliImage(
                        url: b.cover,
                        width: 100,
                        height: 136,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              b.title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (b.score.isNotEmpty)
                              Text(
                                '评分 ${b.score}',
                                style: const TextStyle(
                                  color: Color(0xFFFF9800),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            const SizedBox(height: 6),
                            Text(
                              b.desc,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      case 3:
        if (_users.isEmpty) return const Center(child: Text('未找到相关 UP 主'));
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: _users.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final u = _users[index];
            return Card(
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: BiliAvatar(url: u.face, radius: 24),
                title: Text(
                  u.uname,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '粉丝 ${FormatUtils.formatCount(u.fans)} · 投稿 ${u.videos}\n${u.sign}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => AppNavigator.openSpace(context, u.mid, uname: u.uname),
              ),
            );
          },
        );
      case 4:
        if (_liveRooms.isEmpty) return const Center(child: Text('未找到相关直播间'));
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: _liveRooms.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final room = _liveRooms[index];
            return Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(12),
                leading: BiliImage(
                  url: room.cover,
                  width: 112,
                  height: 68,
                  borderRadius: BorderRadius.circular(8),
                ),
                title: Text(room.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${room.uname} · ${room.areaName}'),
                trailing: Text(
                  FormatUtils.formatCount(room.online),
                  style: const TextStyle(color: BiliTheme.biliPink),
                ),
                onTap: () => AppNavigator.openLiveRoom(context, room),
              ),
            );
          },
        );
      default:
        return const SizedBox.shrink();
    }
  }
}
