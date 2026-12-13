import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/dynamic_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_scroll.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/dynamic_models.dart';
import '../../models/user_models.dart';
import '../../widgets/bili_comment_section.dart' show BiliPhotoLightbox;
import '../../widgets/bili_icons.dart';
import '../../widgets/bili_skeleton.dart';
import '../auth/qr_login_dialog.dart';

class DynamicsPage extends StatefulWidget {
  const DynamicsPage({super.key});

  @override
  State<DynamicsPage> createState() => _DynamicsPageState();
}

class _DynamicsPageState extends State<DynamicsPage> {
  final ScrollController _upStripScrollController = BiliScrollController();
  final ScrollController _feedScrollController = BiliScrollController();

  String _type = 'all'; // all, video, article
  int? _selectedAuthorMid;
  int _lastMid = 0;
  int _loadSeq = 0;
  final List<DynamicItem> _items = [];
  final Set<String> _voting = {};
  String _offset = '';
  bool _hasMore = true;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _lastMid = AppState.instance.currentMid;
    AppState.instance.authNotifier.addListener(_onAuthChanged);
    if (AppState.instance.isLoggedIn) {
      _loadDynamics(reset: true);
    }
  }

  @override
  void dispose() {
    AppState.instance.authNotifier.removeListener(_onAuthChanged);
    _upStripScrollController.dispose();
    _feedScrollController.dispose();
    super.dispose();
  }

  void _onAuthChanged() {
    final nextMid = AppState.instance.currentMid;
    if (nextMid == _lastMid) return;
    _lastMid = nextMid;
    _loadSeq++;
    setState(() {
      _items.clear();
      _voting.clear();
      _selectedAuthorMid = null;
      _offset = '';
      _hasMore = true;
      _loading = false;
      _error = null;
    });
    if (nextMid > 0) {
      _loadDynamics(reset: true);
    }
  }

  Future<void> _loadDynamics({bool reset = false}) async {
    if (!AppState.instance.isLoggedIn) return;
    if (!reset && (_loading || !_hasMore)) return;

    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _selectedAuthorMid = null;
        _offset = '';
        _hasMore = true;
      }
    });

    try {
      final res = await DynamicApi.fetchDynamicFeed(
        type: _type,
        offset: _offset,
      );
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        final existing = _items.map((e) => e.idStr).toSet();
        final dedup = res.items.where((e) => existing.add(e.idStr)).toList();
        _items.addAll(dedup);
        _hasMore =
            res.hasMore &&
            res.offset.isNotEmpty &&
            res.offset != _offset &&
            dedup.isNotEmpty;
        _offset = res.offset;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _error = FormatUtils.friendlyError(e);
      });
    }
  }

  void _selectAuthor(int? mid) {
    if (_feedScrollController.hasClients) _feedScrollController.jumpTo(0);
    setState(() => _selectedAuthorMid = mid);
  }

  void _updateItem(String id, {bool? liked, int? comments}) {
    final index = _items.indexWhere((e) => e.idStr == id);
    if (index == -1) return;
    setState(() {
      _items[index] = _items[index].withFeedback(
        liked: liked,
        comments: comments,
      );
    });
  }

  Future<void> _toggleLike(DynamicItem item) async {
    final mid = _lastMid;
    if (item.likeDisabled || !_voting.add(item.idStr)) return;
    final liked = !item.liked;
    _updateItem(item.idStr, liked: liked);
    try {
      await DynamicApi.setLike(
        dynamicId: item.idStr,
        userMid: mid,
        liked: liked,
      );
      if (!mounted || mid != _lastMid) return;
      _updateItem(item.idStr, liked: liked);
    } catch (error) {
      if (!mounted || mid != _lastMid) return;
      _updateItem(item.idStr, liked: item.liked);
      final action = liked ? '点赞' : '取消点赞';
      BiliToast.show(
        context,
        '$action失败：${FormatUtils.friendlyError(error)}',
        isError: true,
      );
    } finally {
      if (mounted && mid == _lastMid) {
        setState(() => _voting.remove(item.idStr));
      }
    }
  }

  List<({int mid, String name, String face})> _extractAuthors() {
    final seen = <int>{};
    final authors = <({int mid, String name, String face})>[];
    for (final item in _items) {
      if (item.authorMid > 0 && seen.add(item.authorMid)) {
        authors.add((
          mid: item.authorMid,
          name: FormatUtils.safeText(item.authorName, 'UP 主'),
          face: item.authorFace,
        ));
      }
    }
    return authors;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<BiliUser?>(
      valueListenable: AppState.instance.authNotifier,
      builder: (context, user, _) {
        if (user == null) {
          return BiliEmptyStateIllustration(
            type: BiliEmptyIllustrationType.loginRequired,
            message: '登录后即可同步查看关注 UP 主的最新动态',
            actionLabel: '扫码登录哔哩哔哩',
            onAction: () => QrLoginDialog.show(context),
          );
        }

        final authors = _extractAuthors();
        final visibleItems = _selectedAuthorMid == null
            ? _items
            : _items
                  .where((it) => it.authorMid == _selectedAuthorMid)
                  .toList(growable: false);

        return Column(
          children: [
            Container(
              height: 58,
              padding: const EdgeInsets.symmetric(horizontal: 24),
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
                    icon: BiliRefreshVectorIcon(
                      color: theme.colorScheme.onSurface,
                      size: 17,
                    ),
                    onPressed: () => _loadDynamics(reset: true),
                  ),
                ],
              ),
            ),
            if (authors.isNotEmpty)
              Container(
                // Avatar, ring and spacing consume 66px before the label.
                height: 70 + MediaQuery.textScalerOf(context).scale(17),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: theme.dividerColor.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                child: Scrollbar(
                  controller: _upStripScrollController,
                  child: ListView.separated(
                    controller: _upStripScrollController,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 8,
                    ),
                    itemCount: authors.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        final selected = _selectedAuthorMid == null;
                        return _UpStripItem(
                          label: '全部动态',
                          selected: selected,
                          onTap: () => _selectAuthor(null),
                          avatar: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: selected
                                  ? theme.colorScheme.primary.withValues(
                                      alpha: 0.14,
                                    )
                                  : theme.colorScheme.surfaceContainerHighest,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.all_inclusive_rounded,
                              size: 18,
                              color: selected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      }
                      final a = authors[index - 1];
                      final selected = _selectedAuthorMid == a.mid;
                      return _UpStripItem(
                        label: a.name,
                        selected: selected,
                        onTap: () => _selectAuthor(selected ? null : a.mid),
                        avatar: BiliAvatar(url: a.face, radius: 17),
                      );
                    },
                  ),
                ),
              ),
            Expanded(
              child: Stack(
                children: [
                  _items.isEmpty && _loading
                      ? Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 780),
                            child: const BiliListSkeleton(
                              itemCount: 5,
                              padding: EdgeInsets.all(20),
                              avatarSize: 40,
                            ),
                          ),
                        )
                      : _error != null && _items.isEmpty
                      ? BiliEmptyStateIllustration(
                          type: BiliEmptyIllustrationType.networkError,
                          message: '加载失败：$_error',
                          actionLabel: '重试',
                          onAction: () => _loadDynamics(reset: true),
                        )
                      : visibleItems.isEmpty
                      ? const BiliEmptyStateIllustration(
                          type: BiliEmptyIllustrationType.empty,
                          message: '暂无动态内容',
                        )
                      : Scrollbar(
                          controller: _feedScrollController,
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 780),
                              child: ListView.separated(
                                controller: _feedScrollController,
                                padding: const EdgeInsets.all(16),
                                itemCount:
                                    visibleItems.length +
                                    (_hasMore && _selectedAuthorMid == null
                                        ? 1
                                        : 0),
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  if (index == visibleItems.length) {
                                    return Center(
                                      child: _loading
                                          ? const Padding(
                                              padding: EdgeInsets.all(12),
                                              child: BiliTvLoadingIndicator(
                                                size: 28,
                                              ),
                                            )
                                          : TextButton.icon(
                                              onPressed: () => _loadDynamics(),
                                              icon: const Icon(
                                                Icons.expand_more,
                                              ),
                                              label: Text(
                                                _error != null
                                                    ? '加载失败，点击重试'
                                                    : '加载更多动态',
                                              ),
                                            ),
                                    );
                                  }
                                  final item = visibleItems[index];
                                  return _DynamicCard(
                                    key: ValueKey(item.idStr),
                                    item: item,
                                    voting: _voting.contains(item.idStr),
                                    onLike: () => _toggleLike(item),
                                    onCommentCount: (total) {
                                      if (mounted) {
                                        _updateItem(
                                          item.idStr,
                                          comments: total,
                                        );
                                      }
                                    },
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                  Positioned(
                    right: 20,
                    bottom: 20,
                    child: BiliBackToTopButton(
                      controller: _feedScrollController,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _UpStripItem extends StatefulWidget {
  final Widget avatar;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _UpStripItem({
    required this.avatar,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_UpStripItem> createState() => _UpStripItemState();
}

class _UpStripItemState extends State<_UpStripItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final selected = widget.selected;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: BiliPressScale(
        pressedScale: 0.96,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
          curve: BiliMotion.easeOutExpo,
          width: 76,
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(BiliTheme.rMd),
            color: _hovered
                ? (isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.04))
                : Colors.transparent,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
                curve: BiliMotion.easeOutExpo,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? primary
                        : (_hovered
                              ? primary.withValues(alpha: 0.45)
                              : Colors.transparent),
                    width: 1.8,
                  ),
                ),
                child: widget.avatar,
              ),
              const SizedBox(height: 2),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 17 / 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  color: selected
                      ? primary
                      : (_hovered
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DynamicCard extends StatelessWidget {
  final DynamicItem item;
  final bool isNested;
  final bool voting;
  final VoidCallback? onLike;
  final ValueChanged<int>? onCommentCount;

  const _DynamicCard({
    super.key,
    required this.item,
    this.isNested = false,
    this.voting = false,
    this.onLike,
    this.onCommentCount,
  });

  void _openComments(BuildContext context) {
    if (!item.canComment) return;
    AppNavigator.openComments(
      context,
      oid: item.commentId,
      type: item.commentType,
      ownerMid: item.authorMid,
      ownerName: item.authorName,
      totalHint: item.commentCount,
      onTotalChanged: onCommentCount,
    );
  }

  Future<void> _copyLink(BuildContext context) async {
    try {
      await Clipboard.setData(
        ClipboardData(text: 'https://t.bilibili.com/${item.idStr}'),
      );
      if (context.mounted) BiliToast.show(context, '已复制动态链接');
    } on PlatformException {
      if (context.mounted) BiliToast.show(context, '复制失败，请重试', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final video = item.video;
    final statSegments = <String>[
      if (video != null && video.playText.trim().isNotEmpty)
        '${video.playText.trim()} 播放',
      if (video != null && video.danmakuText.trim().isNotEmpty)
        '${video.danmakuText.trim()} 弹幕',
    ];
    final pubMeta = '${item.pubTime} ${item.pubAction}'.trim();
    if (isNested && item.type == 'DYNAMIC_TYPE_NONE') {
      return Text(
        '原动态已删除或不可见',
        style: BiliTheme.textStyle(
          fontSize: 14,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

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
                  BiliHoverLink(
                    text: FormatUtils.safeText(item.authorName, 'UP 主'),
                    onTap: () => AppNavigator.openSpace(
                      context,
                      item.authorMid,
                      uname: item.authorName,
                    ),
                    style: BiliTheme.textStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  if (pubMeta.isNotEmpty)
                    Text(
                      pubMeta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontFeatures: const [FontFeature.tabularFigures()],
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
            style: BiliTheme.textStyle(fontSize: 15, height: 1.6),
          ),
        ],
        if (video != null) ...[
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => AppNavigator.openVideo(
              context,
              bvid: video.bvid,
              aid: video.aid,
              title: video.title,
              cover: video.cover,
            ),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      BiliImage(
                        url: video.cover,
                        width: 192,
                        height: 108,
                        thumbType: BiliThumbType.cover,
                        borderRadius: BorderRadius.circular(BiliTheme.rSm),
                      ),
                      if (video.durationText.isNotEmpty)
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
                              video.durationText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontFeatures: [FontFeature.tabularFigures()],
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
                          video.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (statSegments.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            statSegments.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: theme.colorScheme.onSurfaceVariant,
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
        ],
        if (item.images.isNotEmpty) ...[
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: item.images.length == 1 ? 370 : 530,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final count = item.images.length;
                final cols = count == 1
                    ? 1
                    : (count == 2 || count == 4 ? 2 : 3);
                final size = (constraints.maxWidth - (cols - 1) * 6) / cols;
                return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (i, url) in item.images.take(9).indexed)
                      BiliPressScale(
                        semanticLabel: '查看第${i + 1}张图片，共$count张',
                        onTap: () =>
                            BiliPhotoLightbox.show(context, item.images, i),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(BiliTheme.rMd),
                          child: Stack(
                            children: [
                              BiliImage(
                                url: url,
                                width: size,
                                height: count == 1 ? size * 0.75 : size,
                                thumbType: BiliThumbType.photo,
                              ),
                              if (i == 8 && count > 9)
                                Positioned.fill(
                                  child: ColoredBox(
                                    color: Colors.black45,
                                    child: Center(
                                      child: Text(
                                        '+${count - 9}',
                                        style: BiliTheme.textStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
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
        if (isNested && item.canComment)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: BiliCommentVectorIcon(
                color: theme.colorScheme.primary,
                size: 17,
              ),
              onPressed: () => _openComments(context),
              label: Text(item.commentType == 1 ? '查看视频评论' : '查看原动态评论'),
            ),
          ),
        if (!isNested) ...[
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 6),
          Row(
            children: [
              _DynamicAction(
                label: '分享',
                tooltip: '复制动态链接 · ${item.forwardCount} 次转发',
                count: item.forwardCount,
                icon: (color) => BiliShareVectorIcon(color: color, size: 19),
                onTap: () => _copyLink(context),
              ),
              _DynamicAction(
                label: item.commentDisabled ? '评论已关闭' : '评论',
                tooltip: item.canComment ? '查看评论' : '暂时无法评论',
                count: item.commentDisabled ? 0 : item.commentCount,
                icon: (color) => BiliCommentVectorIcon(color: color, size: 19),
                onTap: item.canComment ? () => _openComments(context) : null,
              ),
              _DynamicAction(
                label: item.liked ? '已点赞' : '点赞',
                tooltip: item.likeDisabled
                    ? '暂时无法点赞'
                    : (item.liked ? '取消点赞' : '点赞'),
                count: item.likeCount,
                active: item.liked,
                icon: (color) => BiliLikeVectorIcon(
                  active: item.liked,
                  color: color,
                  size: 19,
                ),
                onTap: item.likeDisabled || voting ? null : onLike,
              ),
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
}

class _DynamicAction extends StatelessWidget {
  final String label;
  final String tooltip;
  final int count;
  final Widget Function(Color) icon;
  final VoidCallback? onTap;
  final bool active;

  const _DynamicAction({
    required this.label,
    required this.tooltip,
    required this.count,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = active
        ? scheme.primary
        : onTap == null
        ? Theme.of(context).disabledColor
        : scheme.onSurfaceVariant;
    return Expanded(
      child: BiliTooltip(
        message: tooltip,
        child: BiliPressScale(
          enabled: onTap != null,
          pressedScale: 0.96,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(BiliTheme.rMd),
            hoverColor: scheme.primary.withValues(alpha: 0.08),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    scale: active && !BiliMotion.reduceMotion(context)
                        ? 1.1
                        : 1,
                    duration: BiliMotion.resolveDuration(
                      context,
                      BiliMotion.panel,
                    ),
                    curve: BiliMotion.popOut,
                    child: icon(foreground),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      count > 0
                          ? '$label ${FormatUtils.formatCount(count)}'
                          : label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BiliTheme.textStyle(
                        color: foreground,
                        fontSize: 14,
                        fontFeatures: const [FontFeature.tabularFigures()],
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
