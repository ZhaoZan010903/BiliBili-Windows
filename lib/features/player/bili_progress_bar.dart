import 'dart:collection';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/video_models.dart';

/// Authentic Bilibili Web/Mobile interactive progress bar:
/// - Displays buffered range, played `#FF6699` pink range, and chapter segment notches (`view_points`).
/// - Hovering or scrubbing renders a crisp `videoshot` sprite thumbnail preview card + chapter title + timestamp.
class BiliProgressBar extends StatefulWidget {
  final ValueNotifier<Duration> positionNotifier;
  final ValueNotifier<Duration> durationNotifier;
  final ValueNotifier<Duration> bufferedNotifier;
  final VideoShotData? videoShot;
  final List<VideoChapterPoint> chapters;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<bool>? onScrubStateChanged;

  const BiliProgressBar({
    super.key,
    required this.positionNotifier,
    required this.durationNotifier,
    required this.bufferedNotifier,
    this.videoShot,
    this.chapters = const [],
    required this.onSeek,
    this.onScrubStateChanged,
  });

  @override
  State<BiliProgressBar> createState() => _BiliProgressBarState();
}

class _BiliProgressBarState extends State<BiliProgressBar> {
  static final LinkedHashMap<String, ui.Image> _spriteCache = LinkedHashMap();
  static final Set<String> _spriteLoading = {};

  bool _hovering = false;
  bool _dragging = false;
  double _hoverFrac = 0.0;
  double _dragFrac = 0.0;
  double _trackWidth = 1.0;

  @override
  void initState() {
    super.initState();
    if (widget.videoShot != null && widget.videoShot!.images.isNotEmpty) {
      _ensureSpriteLoaded(widget.videoShot!.images.first);
    }
  }

  @override
  void didUpdateWidget(covariant BiliProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.videoShot != oldWidget.videoShot &&
        widget.videoShot != null &&
        widget.videoShot!.images.isNotEmpty) {
      // Pre-warm first sprite sheet for instant preview on first hover
      _ensureSpriteLoaded(widget.videoShot!.images.first);
    }
  }

  Future<void> _ensureSpriteLoaded(String url) async {
    if (url.isEmpty || _spriteCache.containsKey(url) || _spriteLoading.contains(url)) {
      return;
    }
    _spriteLoading.add(url);
    try {
      final bytes = await BiliImageLoader.instance.load(
        url,
        type: BiliThumbType.original,
      );
      if (bytes == null || bytes.isEmpty) return;
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      _spriteCache.remove(url);
      _spriteCache[url] = frame.image;
      while (_spriteCache.length > 10) {
        final oldestKey = _spriteCache.keys.first;
        _spriteCache.remove(oldestKey)?.dispose();
      }
      if (mounted && (_hovering || _dragging)) {
        setState(() {});
      }
    } catch (_) {
    } finally {
      _spriteLoading.remove(url);
    }
  }

  double _fracFromDx(double dx) {
    if (_trackWidth <= 0) return 0;
    return (dx / _trackWidth).clamp(0.0, 1.0);
  }

  VideoChapterPoint? _chapterAt(double sec) {
    for (final c in widget.chapters) {
      if (sec >= c.fromSec && (c.toSec <= 0 || sec < c.toSec)) {
        return c;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final activePreview = _hovering || _dragging;
    final previewFrac = _dragging ? _dragFrac : _hoverFrac;

    return LayoutBuilder(
      builder: (context, constraints) {
        _trackWidth = constraints.maxWidth > 0 ? constraints.maxWidth : 1.0;
        return ValueListenableBuilder<Duration>(
          valueListenable: widget.durationNotifier,
          builder: (context, duration, _) {
            final totalMs = duration.inMilliseconds.toDouble();
            final totalSec = totalMs / 1000.0;
            final previewSec = previewFrac * totalSec;
            final previewChapter =
                activePreview && widget.chapters.isNotEmpty ? _chapterAt(previewSec) : null;

            ({String imageUrl, int col, int row})? spriteFrame;
            ui.Image? spriteImage;
            if (activePreview && widget.videoShot != null && totalSec > 0) {
              spriteFrame = widget.videoShot!.resolveFrame(previewSec, totalSec);
              if (spriteFrame != null) {
                spriteImage = _spriteCache[spriteFrame.imageUrl];
                if (spriteImage == null) {
                  _ensureSpriteLoaded(spriteFrame.imageUrl);
                }
              }
            }

            final hasThumb = spriteImage != null && spriteFrame != null;
            final cardWidth = hasThumb ? 168.0 : 100.0;
            final previewCenterX = (previewFrac * _trackWidth)
                .clamp(cardWidth / 2, (_trackWidth - cardWidth / 2).clamp(cardWidth / 2, _trackWidth));

            return Stack(
              clipBehavior: Clip.none,
              children: [
                // Floating Thumbnail + Chapter + Time Preview Card
                if (activePreview && totalSec > 0)
                  Positioned(
                    left: previewCenterX - cardWidth / 2,
                    bottom: 24,
                    child: IgnorePointer(
                      child: _buildPreviewCard(
                        width: cardWidth,
                        previewSec: previewSec,
                        chapterTitle: previewChapter?.content,
                        spriteImage: spriteImage,
                        spriteFrame: spriteFrame,
                        videoShot: widget.videoShot,
                      ),
                    ),
                  ),

                // Interactive Hit Target & Custom-Painted Bar
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (e) => setState(() {
                    _hovering = true;
                    _hoverFrac = _fracFromDx(e.localPosition.dx);
                  }),
                  onHover: (e) {
                    final next = _fracFromDx(e.localPosition.dx);
                    if ((next - _hoverFrac).abs() > 0.001 || !_hovering) {
                      setState(() {
                        _hovering = true;
                        _hoverFrac = next;
                      });
                    }
                  },
                  onExit: (_) => setState(() => _hovering = false),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) {
                      if (totalMs <= 0) return;
                      final frac = _fracFromDx(d.localPosition.dx);
                      widget.onSeek(Duration(milliseconds: (frac * totalMs).round()));
                    },
                    onHorizontalDragStart: (d) {
                      if (totalMs <= 0) return;
                      final frac = _fracFromDx(d.localPosition.dx);
                      setState(() {
                        _dragging = true;
                        _dragFrac = frac;
                      });
                      widget.onScrubStateChanged?.call(true);
                    },
                    onHorizontalDragUpdate: (d) {
                      if (totalMs <= 0) return;
                      setState(() => _dragFrac = _fracFromDx(d.localPosition.dx));
                    },
                    onHorizontalDragEnd: (_) {
                      if (totalMs <= 0) return;
                      final targetMs = (_dragFrac * totalMs).round();
                      setState(() => _dragging = false);
                      widget.onScrubStateChanged?.call(false);
                      widget.onSeek(Duration(milliseconds: targetMs));
                    },
                    onHorizontalDragCancel: () {
                      setState(() => _dragging = false);
                      widget.onScrubStateChanged?.call(false);
                    },
                    child: SizedBox(
                      height: 22,
                      width: double.infinity,
                      child: AnimatedBuilder(
                        animation: Listenable.merge([
                          widget.positionNotifier,
                          widget.bufferedNotifier,
                        ]),
                        builder: (context, _) {
                          final posFrac = totalMs > 0
                              ? (_dragging
                                  ? _dragFrac
                                  : (widget.positionNotifier.value.inMilliseconds /
                                          totalMs)
                                      .clamp(0.0, 1.0))
                              : 0.0;
                          final bufFrac = totalMs > 0
                              ? (widget.bufferedNotifier.value.inMilliseconds /
                                      totalMs)
                                  .clamp(0.0, 1.0)
                              : 0.0;

                          return CustomPaint(
                            painter: _BiliProgressPainter(
                              playedFrac: posFrac,
                              bufferedFrac: bufFrac,
                              hoverFrac: activePreview ? previewFrac : null,
                              expanded: activePreview,
                              totalSec: totalSec,
                              chapters: widget.chapters,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildPreviewCard({
    required double width,
    required double previewSec,
    String? chapterTitle,
    ui.Image? spriteImage,
    ({String imageUrl, int col, int row})? spriteFrame,
    VideoShotData? videoShot,
  }) {
    final timeStr = FormatUtils.formatDurationObj(
      Duration(milliseconds: (previewSec * 1000).round()),
    );
    final hasThumb = spriteImage != null && spriteFrame != null && videoShot != null;

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: const Color(0xEE18191C),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white24, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x80000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasThumb)
            SizedBox(
              width: width,
              height: width * 9 / 16,
              child: CustomPaint(
                painter: _SpriteFramePainter(
                  image: spriteImage,
                  col: spriteFrame.col,
                  row: spriteFrame.row,
                  xLen: videoShot.imgXLen,
                  yLen: videoShot.imgYLen,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (chapterTitle != null && chapterTitle.isNotEmpty) ...[
                  Text(
                    chapterTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  timeStr,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BiliProgressPainter extends CustomPainter {
  final double playedFrac;
  final double bufferedFrac;
  final double? hoverFrac;
  final bool expanded;
  final double totalSec;
  final List<VideoChapterPoint> chapters;

  _BiliProgressPainter({
    required this.playedFrac,
    required this.bufferedFrac,
    required this.hoverFrac,
    required this.expanded,
    required this.totalSec,
    required this.chapters,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final trackHeight = expanded ? 5.0 : 3.2;
    final cy = size.height / 2;
    final top = cy - trackHeight / 2;
    final radius = Radius.circular(trackHeight / 2);

    // 1. Background rail
    final bgRect = RRect.fromLTRBR(0, top, size.width, top + trackHeight, radius);
    canvas.drawRRect(bgRect, Paint()..color = Colors.white.withValues(alpha: 0.24));

    // 2. Buffered range
    if (bufferedFrac > 0) {
      final bufW = (size.width * bufferedFrac).clamp(0.0, size.width);
      canvas.drawRRect(
        RRect.fromLTRBR(0, top, bufW, top + trackHeight, radius),
        Paint()..color = Colors.white.withValues(alpha: 0.44),
      );
    }

    // 3. Hover subtle preview fill
    if (hoverFrac != null && hoverFrac! > playedFrac) {
      final hoverW = (size.width * hoverFrac!).clamp(0.0, size.width);
      canvas.drawRRect(
        RRect.fromLTRBR(0, top, hoverW, top + trackHeight, radius),
        Paint()..color = Colors.white.withValues(alpha: 0.30),
      );
    }

    // 4. Played Bilibili Pink range
    if (playedFrac > 0) {
      final playedW = (size.width * playedFrac).clamp(0.0, size.width);
      canvas.drawRRect(
        RRect.fromLTRBR(0, top, playedW, top + trackHeight, radius),
        Paint()..color = BiliTheme.biliPink,
      );
    }

    // 5. Chapter segment markers (view_points)
    if (chapters.isNotEmpty && totalSec > 0) {
      final notchPaint = Paint()..color = Colors.black.withValues(alpha: 0.85);
      for (final c in chapters) {
        if (c.fromSec <= 0 || c.fromSec >= totalSec) continue;
        final x = (c.fromSec / totalSec) * size.width;
        canvas.drawRect(Rect.fromLTWH(x - 1, top - 0.5, 2.2, trackHeight + 1), notchPaint);
      }
    }

    // 6. Hover cursor vertical indicator
    if (hoverFrac != null) {
      final hx = (hoverFrac! * size.width).clamp(1.0, size.width - 1.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(hx, cy), width: 2, height: trackHeight + 6),
          const Radius.circular(1),
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.9),
      );
    }

    // 7. Scrubber Thumb (classic Bilibili pink ring with white core on hover/drag)
    final px = (playedFrac * size.width).clamp(0.0, size.width);
    if (expanded) {
      canvas.drawCircle(
        Offset(px, cy),
        7.0,
        Paint()..color = BiliTheme.biliPink.withValues(alpha: 0.32),
      );
      canvas.drawCircle(Offset(px, cy), 5.2, Paint()..color = Colors.white);
      canvas.drawCircle(Offset(px, cy), 3.0, Paint()..color = BiliTheme.biliPink);
    } else {
      canvas.drawCircle(Offset(px, cy), 3.2, Paint()..color = BiliTheme.biliPink);
    }
  }

  @override
  bool shouldRepaint(covariant _BiliProgressPainter old) =>
      old.playedFrac != playedFrac ||
      old.bufferedFrac != bufferedFrac ||
      old.hoverFrac != hoverFrac ||
      old.expanded != expanded ||
      old.chapters.length != chapters.length;
}

class _SpriteFramePainter extends CustomPainter {
  final ui.Image image;
  final int col;
  final int row;
  final int xLen;
  final int yLen;

  const _SpriteFramePainter({
    required this.image,
    required this.col,
    required this.row,
    required this.xLen,
    required this.yLen,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = image.width / xLen;
    final cellH = image.height / yLen;
    final src = Rect.fromLTWH(col * cellW, row * cellH, cellW, cellH);
    final dst = Offset.zero & size;
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _SpriteFramePainter old) =>
      old.image != image || old.col != col || old.row != row;
}
