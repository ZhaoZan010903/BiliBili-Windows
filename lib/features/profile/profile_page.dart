import 'package:material_ui/material_ui.dart';
import '../../core/api/user_api.dart';
import '../../core/constants/bili_constants.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/user_models.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_badges.dart';
import '../../widgets/video_card.dart';
import '../auth/qr_login_dialog.dart';
import 'skin_center_dialog.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage>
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
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final user = AppState.instance.currentUser;
        return Column(
          children: [
            // User Header Card
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
              color: theme.colorScheme.surface,
              child: user == null
                  ? Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor:
                              BiliTheme.biliPink.withValues(alpha: 0.14),
                          child: const Icon(
                            Icons.person_outline,
                            size: 30,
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
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                '扫码登录后即可同步观看历史、收藏夹、稍后再看、关注与大会员画质',
                                style: TextStyle(fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () => QrLoginDialog.show(context),
                          icon: const Icon(Icons.qr_code_scanner, size: 18),
                          label: const Text('扫码登录'),
                        ),
                      ],
                    )
                  : Row(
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
                                  Text(
                                    user.uname,
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: user.isVip
                                          ? BiliTheme.biliPink
                                          : null,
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
                                spacing: 18,
                                children: [
                                  Text(
                                    '硬币 ${user.money.toStringAsFixed(0)}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '关注 ${FormatUtils.formatCount(user.following)}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '粉丝 ${FormatUtils.formatCount(user.follower)}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '动态 ${FormatUtils.formatCount(user.dynamicCount)}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => SkinCenterDialog.show(context),
                          icon: const Icon(Icons.checkroom_outlined, size: 16),
                          label: const Text('个性皮肤'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () => AppNavigator.openSpace(
                            context,
                            user.mid,
                            uname: user.uname,
                          ),
                          child: const Text('个人空间'),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () async {
                            await AppState.instance.logout();
                          },
                          icon: const Icon(Icons.logout, size: 17),
                          label: const Text('退出登录'),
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
                children: const [
                  _HistoryTab(),
                  _WatchLaterTab(),
                  _FavoritesTab(),
                  _FollowingsTab(),
                  _SettingsTab(),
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
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('请先登录查看$label', style: const TextStyle(fontSize: 15)),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => QrLoginDialog.show(context),
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('扫码登录'),
          ),
        ],
      ),
    );
  }
}

class _HistoryTab extends StatefulWidget {
  const _HistoryTab();

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab>
    with AutomaticKeepAliveClientMixin {
  final List<VideoItem> _items = [];
  int _max = 0;
  int _viewAt = 0;
  bool _hasMore = true;
  bool _loading = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (AppState.instance.isLoggedIn) _load(reset: true);
    AppState.instance.addListener(_onAuth);
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_onAuth);
    super.dispose();
  }

  void _onAuth() {
    if (AppState.instance.isLoggedIn && _items.isEmpty) _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (!AppState.instance.isLoggedIn || _loading) return;
    setState(() {
      _loading = true;
      if (reset) {
        _items.clear();
        _max = 0;
        _viewAt = 0;
        _hasMore = true;
      }
    });
    try {
      final res = await UserApi.fetchHistory(max: _max, viewAt: _viewAt);
      if (!mounted) return;
      setState(() {
        _items.addAll(res.items);
        _max = res.max;
        _viewAt = res.viewAt;
        _hasMore = res.hasMore;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!AppState.instance.isLoggedIn) {
      return const _LoginRequiredHint(label: '观看历史');
    }
    if (_items.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
        return CustomScrollView(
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
                  ),
                ),
              ),
            ),
            if (_hasMore)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Center(
                    child: TextButton.icon(
                      onPressed: () => _load(),
                      icon: const Icon(Icons.expand_more),
                      label: const Text('加载更早历史'),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _WatchLaterTab extends StatefulWidget {
  const _WatchLaterTab();

  @override
  State<_WatchLaterTab> createState() => _WatchLaterTabState();
}

class _WatchLaterTabState extends State<_WatchLaterTab>
    with AutomaticKeepAliveClientMixin {
  List<VideoItem> _items = [];
  bool _loading = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (AppState.instance.isLoggedIn) _load();
    AppState.instance.addListener(_onAuth);
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_onAuth);
    super.dispose();
  }

  void _onAuth() {
    if (AppState.instance.isLoggedIn && _items.isEmpty) _load();
  }

  Future<void> _load() async {
    if (!AppState.instance.isLoggedIn) return;
    setState(() => _loading = true);
    try {
      final list = await UserApi.fetchWatchLater();
      if (mounted) {
        setState(() {
          _items = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!AppState.instance.isLoggedIn) {
      return const _LoginRequiredHint(label: '稍后再看');
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_items.isEmpty) return const Center(child: Text('稍后再看列表为空'));

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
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
        );
      },
    );
  }
}

class _FavoritesTab extends StatefulWidget {
  const _FavoritesTab();

  @override
  State<_FavoritesTab> createState() => _FavoritesTabState();
}

class _FavoritesTabState extends State<_FavoritesTab>
    with AutomaticKeepAliveClientMixin {
  List<FavFolder> _folders = [];
  int? _activeFolderId;
  List<VideoItem> _items = [];
  bool _loading = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (AppState.instance.isLoggedIn) _loadFolders();
    AppState.instance.addListener(_onAuth);
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_onAuth);
    super.dispose();
  }

  void _onAuth() {
    if (AppState.instance.isLoggedIn && _folders.isEmpty) _loadFolders();
  }

  Future<void> _loadFolders() async {
    final user = AppState.instance.currentUser;
    if (user == null) return;
    setState(() => _loading = true);
    try {
      final folders = await UserApi.fetchFavFolders(user.mid);
      if (!mounted) return;
      setState(() {
        _folders = folders;
        _activeFolderId = folders.isNotEmpty ? folders.first.id : null;
      });
      if (_activeFolderId != null) {
        await _loadFolderItems(_activeFolderId!);
      } else {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadFolderItems(int mediaId) async {
    setState(() => _loading = true);
    try {
      final res = await UserApi.fetchFavFolderItems(mediaId: mediaId);
      if (mounted) {
        setState(() {
          _items = res.items;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!AppState.instance.isLoggedIn) {
      return const _LoginRequiredHint(label: '我的收藏');
    }

    return Column(
      children: [
        if (_folders.isNotEmpty)
          SizedBox(
            height: 50,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: _folders.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final f = _folders[index];
                final selected = f.id == _activeFolderId;
                return ChoiceChip(
                  label: Text('${f.title} (${f.mediaCount})'),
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
              ? const Center(child: CircularProgressIndicator())
              : _items.isEmpty
                  ? const Center(child: Text('该收藏夹暂无视频'))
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
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _FollowingsTab extends StatefulWidget {
  const _FollowingsTab();

  @override
  State<_FollowingsTab> createState() => _FollowingsTabState();
}

class _FollowingsTabState extends State<_FollowingsTab>
    with AutomaticKeepAliveClientMixin {
  List<BiliRelationUser> _users = [];
  bool _loading = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (AppState.instance.isLoggedIn) _load();
    AppState.instance.addListener(_onAuth);
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_onAuth);
    super.dispose();
  }

  void _onAuth() {
    if (AppState.instance.isLoggedIn && _users.isEmpty) _load();
  }

  Future<void> _load() async {
    final user = AppState.instance.currentUser;
    if (user == null) return;
    setState(() => _loading = true);
    try {
      final list = await UserApi.fetchFollowings(mid: user.mid);
      if (mounted) {
        setState(() {
          _users = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!AppState.instance.isLoggedIn) {
      return const _LoginRequiredHint(label: '关注列表');
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_users.isEmpty) return const Center(child: Text('暂无关注的 UP 主'));

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _users.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final u = _users[index];
        return Card(
          child: ListTile(
            leading: BiliAvatar(url: u.face, radius: 22),
            title: Text(u.uname, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
              u.sign.isEmpty ? '这个人很懒，什么都没有写' : u.sign,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => AppNavigator.openSpace(context, u.mid, uname: u.uname),
          ),
        );
      },
    );
  }
}

class _SettingsTab extends StatelessWidget {
  const _SettingsTab();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final state = AppState.instance;
        final dm = state.danmakuSettings;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.checkroom_outlined),
                        title: const Text('主题皮肤与个性装扮'),
                        subtitle: Text('当前皮肤：${state.skin.name}（${state.skin.subtitle}）'),
                        trailing: FilledButton.tonal(
                          onPressed: () => SkinCenterDialog.show(context),
                          child: const Text('切换皮肤'),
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
                      ListTile(
                        leading: const Icon(Icons.high_quality_outlined),
                        title: const Text('默认偏好画质'),
                        subtitle: const Text('实际画质受当前登录账号权限及片源支持决定'),
                        trailing: DropdownButton<int>(
                          value: state.defaultQuality,
                          underline: const SizedBox(),
                          items: const [120, 116, 112, 80, 64, 32]
                              .map(
                                (qn) => DropdownMenuItem(
                                  value: qn,
                                  child: Text(
                                    BiliConstants.qualityLabels[qn] ?? '$qn',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) state.setDefaultQuality(v);
                          },
                        ),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: const Icon(Icons.subtitles_outlined),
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
                        const Text(
                          '播放器快捷键说明',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text('• Space：播放 / 暂停'),
                        const Text('• ← / →：快退 / 快进 5 秒'),
                        const Text('• ↑ / ↓：调节音量 ±5%'),
                        const Text('• F / 双击画面：进入或退出全屏，Esc 退出全屏'),
                        const Text('• D：开关弹幕，M：静音切换'),
                        const Text('• Ctrl + K：快速聚焦全局搜索'),
                      ],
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
}
