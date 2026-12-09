import 'package:material_ui/material_ui.dart';
import '../../core/api/user_api.dart';
import '../../core/api/video_api.dart';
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

class SpacePage extends StatefulWidget {
  final int mid;
  final String? initialName;

  const SpacePage({super.key, required this.mid, this.initialName});

  @override
  State<SpacePage> createState() => _SpacePageState();
}

class _SpacePageState extends State<SpacePage> {
  UpSpaceInfo? _info;
  final List<VideoItem> _videos = [];
  int _total = 0;
  int _page = 1;
  String _order = 'pubdate';
  bool _loading = true;
  bool _loadingMore = false;
  bool _following = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
    });
    try {
      final info = await UserApi.fetchUpSpaceInfo(widget.mid);
      final arc = await UserApi.fetchUpVideos(
        mid: widget.mid,
        page: 1,
        order: _order,
        ownerName: info.name,
      );
      if (!mounted) return;
      setState(() {
        _info = info;
        _following = info.isFollowed;
        _videos
          ..clear()
          ..addAll(arc.items);
        _total = arc.total;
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

  Future<void> _loadVideos({bool append = false}) async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final arc = await UserApi.fetchUpVideos(
        mid: widget.mid,
        page: _page,
        order: _order,
        ownerName: _info?.name ?? widget.initialName ?? '',
      );
      if (!mounted) return;
      setState(() {
        if (!append) _videos.clear();
        _videos.addAll(arc.items);
        _total = arc.total;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _toggleFollow() async {
    if (!AppState.instance.isLoggedIn) {
      final ok = await QrLoginDialog.show(context);
      if (ok != true) return;
    }
    final next = !_following;
    try {
      await VideoApi.modifyFollow(fid: widget.mid, follow: next);
      if (mounted) {
        setState(() => _following = next);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('操作失败：$e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = _info;

    return Scaffold(
      appBar: AppBar(
        title: Text(info?.name ?? widget.initialName ?? 'UP 主空间'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || info == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('空间信息加载失败：$_error'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _loadAll,
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final cols =
                        calcVideoGridCrossAxisCount(constraints.maxWidth);
                    return CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: Column(
                            children: [
                              // Top Banner
                              if (info.topPhoto.isNotEmpty)
                                SizedBox(
                                  height: 140,
                                  width: double.infinity,
                                  child: BiliImage(
                                    url: info.topPhoto,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.all(20),
                                color: theme.colorScheme.surface,
                                child: Row(
                                  children: [
                                    BiliAvatar(url: info.face, radius: 34),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                info.name,
                                                style: TextStyle(
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.w700,
                                                  color: info.isVip
                                                      ? BiliTheme.biliPink
                                                      : null,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              BiliLevelBadge(level: info.level),
                                              if (info.isVip) ...[
                                                const SizedBox(width: 6),
                                                BiliVipBadge(label: info.vipLabel),
                                              ],
                                            ],
                                          ),
                                          if (info.sign.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              info.sign,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 8),
                                          Text(
                                            '关注 ${FormatUtils.formatCount(info.following)}  ·  粉丝 ${FormatUtils.formatCount(info.follower)}  ·  投稿 $_total',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () async {
                                        if (!AppState.instance.isLoggedIn) {
                                          final ok =
                                              await QrLoginDialog.show(context);
                                          if (ok != true) return;
                                        }
                                        if (!context.mounted) return;
                                        AppNavigator.openDirectChat(
                                          context,
                                          mid: info.mid,
                                          name: info.name,
                                          avatar: info.face,
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.mail_outline_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('发私信'),
                                    ),
                                    const SizedBox(width: 8),
                                    FilledButton(
                                      onPressed: _toggleFollow,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _following
                                            ? theme.colorScheme
                                                .surfaceContainerHighest
                                            : theme.colorScheme.primary,
                                        foregroundColor: _following
                                            ? theme.colorScheme.onSurface
                                            : Colors.white,
                                      ),
                                      child: Text(_following ? '已关注' : '+ 关注'),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 14, 16, 4),
                                child: Row(
                                  children: [
                                    Text(
                                      'TA 的视频 ($_total)',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    ChoiceChip(
                                      label: const Text('最新发布'),
                                      selected: _order == 'pubdate',
                                      onSelected: (_) {
                                        if (_order != 'pubdate') {
                                          setState(() {
                                            _order = 'pubdate';
                                            _page = 1;
                                          });
                                          _loadVideos();
                                        }
                                      },
                                    ),
                                    const SizedBox(width: 8),
                                    ChoiceChip(
                                      label: const Text('最多播放'),
                                      selected: _order == 'click',
                                      onSelected: (_) {
                                        if (_order != 'click') {
                                          setState(() {
                                            _order = 'click';
                                            _page = 1;
                                          });
                                          _loadVideos();
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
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
                        if (_videos.length < _total)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 24),
                              child: Center(
                                child: _loadingMore
                                    ? const CircularProgressIndicator(
                                        strokeWidth: 2,
                                      )
                                    : TextButton.icon(
                                        onPressed: () {
                                          _page++;
                                          _loadVideos(append: true);
                                        },
                                        icon: const Icon(Icons.expand_more),
                                        label: const Text('加载更多视频'),
                                      ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
    );
  }
}
