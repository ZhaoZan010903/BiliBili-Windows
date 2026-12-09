import 'package:material_ui/material_ui.dart';
import '../../core/api/dynamic_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/dynamic_models.dart';
import '../auth/qr_login_dialog.dart';

class DynamicsPage extends StatefulWidget {
  const DynamicsPage({super.key});

  @override
  State<DynamicsPage> createState() => _DynamicsPageState();
}

class _DynamicsPageState extends State<DynamicsPage> {
  String _type = 'all'; // all, video, article
  final List<DynamicItem> _items = [];
  String _offset = '';
  bool _hasMore = true;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_onAuthChanged);
    if (AppState.instance.isLoggedIn) {
      _loadDynamics(reset: true);
    }
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (AppState.instance.isLoggedIn && _items.isEmpty && !_loading) {
      _loadDynamics(reset: true);
    } else if (!AppState.instance.isLoggedIn && _items.isNotEmpty) {
      setState(() => _items.clear());
    }
  }

  Future<void> _loadDynamics({bool reset = false}) async {
    if (!AppState.instance.isLoggedIn || _loading) return;
    if (!reset && !_hasMore) return;

    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _offset = '';
        _hasMore = true;
      }
    });

    try {
      final res = await DynamicApi.fetchDynamicFeed(
        type: _type,
        offset: _offset,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(res.items);
        _offset = res.offset;
        _hasMore = res.hasMore;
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
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        if (!AppState.instance.isLoggedIn) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.dynamic_feed_rounded,
                  size: 56,
                  color: BiliTheme.biliPink,
                ),
                const SizedBox(height: 12),
                const Text(
                  '登录后即可同步查看关注 UP 主的最新动态',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => QrLoginDialog.show(context),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('扫码登录哔哩哔哩'),
                ),
              ],
            ),
          );
        }

        return Column(
          children: [
            Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('全部动态'),
                    selected: _type == 'all',
                    onSelected: (_) {
                      if (_type != 'all') {
                        setState(() => _type = 'all');
                        _loadDynamics(reset: true);
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('视频投稿'),
                    selected: _type == 'video',
                    onSelected: (_) {
                      if (_type != 'video') {
                        setState(() => _type = 'video');
                        _loadDynamics(reset: true);
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('专栏图文'),
                    selected: _type == 'article',
                    onSelected: (_) {
                      if (_type != 'article') {
                        setState(() => _type = 'article');
                        _loadDynamics(reset: true);
                      }
                    },
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '刷新动态',
                    icon: const Icon(Icons.refresh),
                    onPressed: () => _loadDynamics(reset: true),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _items.isEmpty && _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null && _items.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('加载失败：$_error'),
                              const SizedBox(height: 12),
                              FilledButton(
                                onPressed: () => _loadDynamics(reset: true),
                                child: const Text('重试'),
                              ),
                            ],
                          ),
                        )
                      : Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 780),
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _items.length + (_hasMore ? 1 : 0),
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                if (index == _items.length) {
                                  return Center(
                                    child: _loading
                                        ? const Padding(
                                            padding: EdgeInsets.all(12),
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : TextButton.icon(
                                            onPressed: () => _loadDynamics(),
                                            icon: const Icon(Icons.expand_more),
                                            label: const Text('加载更多动态'),
                                          ),
                                  );
                                }
                                return _DynamicCard(item: _items[index]);
                              },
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

class _DynamicCard extends StatelessWidget {
  final DynamicItem item;
  final bool isNested;

  const _DynamicCard({required this.item, this.isNested = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Author header
        Row(
          children: [
            BiliAvatar(
              url: item.authorFace,
              radius: isNested ? 15 : 20,
              onTap: () => AppNavigator.openSpace(
                context,
                item.authorMid,
                uname: item.authorName,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => AppNavigator.openSpace(
                      context,
                      item.authorMid,
                      uname: item.authorName,
                    ),
                    child: Text(
                      item.authorName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    '${item.pubTime} ${item.pubAction}'.trim(),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (item.text.isNotEmpty) ...[
          const SizedBox(height: 10),
          SelectableText(
            item.text,
            style: const TextStyle(fontSize: 14, height: 1.5),
          ),
        ],
        if (item.video != null) ...[
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => AppNavigator.openVideo(
              context,
              bvid: item.video!.bvid,
              aid: item.video!.aid,
              title: item.video!.title,
              cover: item.video!.cover,
            ),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      BiliImage(
                        url: item.video!.cover,
                        width: 192,
                        height: 116,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      if (item.video!.durationText.isNotEmpty)
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              item.video!.durationText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.video!.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '${item.video!.playText} 播放 · ${item.video!.danmakuText} 弹幕',
                          style: TextStyle(
                            fontSize: 12,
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
        ],
        if (item.images.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: item.images.take(9).map((url) {
              final size = item.images.length == 1 ? 260.0 : 150.0;
              return BiliImage(
                url: url,
                width: size,
                height: size * 0.75,
                borderRadius: BorderRadius.circular(8),
              );
            }).toList(),
          ),
        ],
        if (item.origin != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: _DynamicCard(item: item.origin!, isNested: true),
          ),
        ],
        if (!isNested) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              _statPill(Icons.repeat_rounded, item.forwardCount, theme),
              const SizedBox(width: 24),
              _statPill(Icons.comment_outlined, item.commentCount, theme),
              const SizedBox(width: 24),
              _statPill(Icons.thumb_up_outlined, item.likeCount, theme),
            ],
          ),
        ],
      ],
    );

    if (isNested) return content;

    return Card(
      child: Padding(padding: const EdgeInsets.all(16), child: content),
    );
  }

  Widget _statPill(IconData icon, int count, ThemeData theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          FormatUtils.formatCount(count),
          style: TextStyle(
            fontSize: 12,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
