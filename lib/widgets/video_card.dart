import 'package:material_ui/material_ui.dart';
import '../core/api/video_api.dart';
import '../core/theme/bili_motion.dart';
import '../core/theme/bili_theme.dart';
import '../core/utils/bili_image.dart';
import '../core/utils/format_utils.dart';
import '../models/video_models.dart';
import 'bili_badges.dart';

/// Official Bilibili PC Desktop 16:9 borderless video card:
/// - Light 28px bottom gradient scrim (keeps thumbnail art vibrant & clean).
/// - Crisp 14px/20px title (hover -> #00AEEC), 12px UP row (hover -> #00AEEC).
/// - Lightning-fast 20KB CDN thumbnails via BiliImageLoader.
class VideoCard extends StatefulWidget {
  final VideoItem video;
  final VoidCallback onTap;
  final VoidCallback? onUpTap;
  final int? rankIndex;
  final bool showProgress;

  const VideoCard({
    super.key,
    required this.video,
    required this.onTap,
    this.onUpTap,
    this.rankIndex,
    this.showProgress = false,
  });

  @override
  State<VideoCard> createState() => _VideoCardState();
}

class _VideoCardState extends State<VideoCard> {
  bool _hovered = false;
  bool _upHovered = false;

  Future<void> _addWatchLater() async {
    try {
      await VideoApi.addWatchLater(bvid: widget.video.bvid);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已加入稍后再看'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('添加失败：$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark ? BiliTheme.darkTextMuted : BiliTheme.lightTextMuted;
    final video = widget.video;
    final reduce = BiliMotion.reduceMotion(context);

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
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
                    AnimatedScale(
                      scale: (_hovered && !reduce) ? 1.03 : 1.0,
                      duration: BiliMotion.hover,
                      curve: BiliMotion.easeOut,
                      child: BiliImage(
                        url: video.cover,
                        fit: BoxFit.cover,
                        thumbType: BiliThumbType.cover,
                      ),
                    ),
                    // Crisp, subtle 28px bottom scrim (keeps cover bright)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        height: 30,
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 5),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0x99000000)],
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (video.viewCount > 0) ...[
                              const Icon(
                                Icons.play_arrow_outlined,
                                size: 15,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                FormatUtils.formatCount(video.viewCount),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  height: 1.15,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            if (video.danmakuCount > 0) ...[
                              const Icon(
                                Icons.subtitles_outlined,
                                size: 13,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                FormatUtils.formatCount(video.danmakuCount),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  height: 1.15,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                            const Spacer(),
                            if (video.duration > 0)
                              Text(
                                FormatUtils.formatDuration(video.duration),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  height: 1.15,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.rankIndex != null)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: _RankBadge(rank: widget.rankIndex!),
                      ),
                    if (video.bvid.isNotEmpty)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: IgnorePointer(
                          ignoring: !_hovered,
                          child: AnimatedOpacity(
                            opacity: _hovered ? 1.0 : 0.0,
                            duration: BiliMotion.hover,
                            curve: BiliMotion.easeOut,
                            child: AnimatedScale(
                              scale: (_hovered || reduce) ? 1.0 : 0.94,
                              duration: BiliMotion.hover,
                              curve: BiliMotion.easeOut,
                              child: Tooltip(
                                message: '稍后再看',
                                child: BiliPressScale(
                                  onTap: _addWatchLater,
                                  child: Container(
                                    padding: const EdgeInsets.all(4.5),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.7),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: const Icon(
                                      Icons.watch_later_outlined,
                                      color: Colors.white,
                                      size: 15,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (widget.showProgress && video.duration > 0)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: video.progress < 0
                              ? 1.0
                              : (video.progress / video.duration).clamp(0.0, 1.0),
                          minHeight: 3,
                          backgroundColor: Colors.white24,
                          valueColor: const AlwaysStoppedAnimation(BiliTheme.biliPink),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Crisp 14px/20px title, max 2 lines (never leaves awkward wide gap)
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 180),
              style: (theme.textTheme.titleSmall ?? const TextStyle(fontSize: 14))
                  .copyWith(
                color: _hovered
                    ? BiliTheme.biliBlue
                    : theme.colorScheme.onSurface,
              ),
              child: Text(
                video.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                if (video.rcmdReason.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF3A2418)
                          : BiliTheme.rcmdOrangeBg,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      video.rcmdReason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: BiliTheme.rcmdOrange,
                        fontSize: 11,
                        height: 1.25,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Expanded(
                  child: MouseRegion(
                    onEnter: (_) => setState(() => _upHovered = true),
                    onExit: (_) => setState(() => _upHovered = false),
                    child: GestureDetector(
                      onTap: widget.onUpTap,
                      child: Row(
                        children: [
                          if (video.rcmdReason.isEmpty) ...[
                            BiliUpTag(
                              color: _upHovered ? BiliTheme.biliBlue : muted,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Flexible(
                            child: Text(
                              video.ownerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 16 / 12,
                                color: _upHovered ? BiliTheme.biliBlue : muted,
                              ),
                            ),
                          ),
                          if (video.pubdate > 0)
                            Text(
                              ' · ${FormatUtils.formatTimestamp(video.pubdate)}',
                              style: TextStyle(
                                fontSize: 12,
                                height: 16 / 12,
                                color: muted,
                              ),
                            ),
                        ],
                      ),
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

class _RankBadge extends StatelessWidget {
  final int rank;

  const _RankBadge({required this.rank});

  @override
  Widget build(BuildContext context) {
    final bg = switch (rank) {
      1 => BiliTheme.biliGold,
      2 => const Color(0xFF9EA7B4),
      3 => const Color(0xFFD68247),
      _ => Colors.black.withValues(alpha: 0.65),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '$rank',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

int calcVideoGridCrossAxisCount(double width) {
  if (width >= 1620) return 5;
  if (width >= 1140) return 4;
  if (width >= 820) return 3;
  if (width >= 520) return 2;
  return 1;
}

double calcVideoCardAspectRatio(double width, int cols) {
  const padding = 48.0;
  const spacing = 16.0;
  final cardW = (width - padding - spacing * (cols - 1)) / cols;
  final coverH = cardW * 9 / 16;
  const infoH = 74.0;
  return (cardW / (coverH + infoH)).clamp(0.84, 1.32);
}
