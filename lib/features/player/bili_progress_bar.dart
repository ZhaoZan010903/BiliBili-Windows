import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/bili_image.dart';
import '../../core/utils/format_utils.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_icons.dart';

/// Authentic 1:1 Bilibili Desktop interactive progress bar:
/// - Displays buffered range, played accent/pink range, segmented chapter bars (`view_points`)
///   with active-hover segment thickening, mini small-TV scrubber knob, and official
///   High-Energy Progress Bar (`高能进度条 / PBP`) smooth Bezier density wave.
/// - Zero-rebuild 120-240Hz hover/scrub tracking via [ValueNotifier]s and cached [CurvedAnimation].
class BiliProgressBar extends StatefulWidget {
  final ValueNotifier<Duration> positionNotifier;
  final ValueNotifier<Duration> durationNotifier;
  final ValueNotifier<Duration> bufferedNotifier;
  final VideoShotData? videoShot;
  final List<VideoChapterPoint> chapters;
  final List<double> highEnergyCurve;
  final bool showHighEnergy;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<bool>? onScrubStateChanged;

  const BiliProgressBar({
    super.key,
    required this.positionNotifier,
    required this.durationNotifier,
    required this.bufferedNotifier,
    this.videoShot,
    this.chapters = const [],
    this.highEnergyCurve = const [],
    this.showHighEnergy = true,
    required this.onSeek,
    this.onScrubStateChanged,
  });

  @override
  State<BiliProgressBar> createState() => _BiliProgressBarState();
}

class _BiliProgressBarState extends State<BiliProgressBar>
    with SingleTickerProviderStateMixin {
  static const int _maxSpriteSheets = 3;
  static const double _barHitHeight = 26.0;
  static const double _waveMaxHeight = 20.0;

  // Instance-scoped LRU sprite cache (<= 3 decoded sheets) to prevent static VRAM leaks.
  final LinkedHashMap<String, ui.Image> _spriteCache = LinkedHashMap();
  final Set<String> _spriteLoading = {};

  late final AnimationController _expandCtrl;
  late final CurvedAnimation _expandCurve;

  // High-frequency scrub/hover notifiers eliminate 120-240Hz widget tree setState rebuilds.
  final ValueNotifier<double> _scrubFrac = ValueNotifier<double>(0.0);
  final ValueNotifier<bool> _previewVisible = ValueNotifier<bool>(false);
  final ValueNotifier<int> _spriteRevision = ValueNotifier<int>(0);

  bool _hovering = false;
  bool _dragging = false;
  bool _focused = false;
  double _trackWidth = 1.0;

  bool get _isExpanded => _hovering || _dragging || _focused;

  @override
  void initState() {
    super.initState();
    _expandCtrl = AnimationController(
      vsync: this,
      duration: BiliMotion.hover,
      reverseDuration: BiliMotion.popoverExit,
    );
    _expandCurve = CurvedAnimation(
      parent: _expandCtrl,
      curve: BiliMotion.easeOut,
      reverseCurve: BiliMotion.easeOut,
    );
    if (widget.videoShot != null && widget.videoShot!.images.isNotEmpty) {
      _ensureSpriteLoaded(widget.videoShot!.images.first);
    }
  }

  @override
  void didUpdateWidget(covariant BiliProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldFirst = oldWidget.videoShot?.images.firstOrNull;
    final newFirst = widget.videoShot?.images.firstOrNull;
    if (oldFirst != newFirst) {
      _clearSpriteCache();
      if (newFirst != null && newFirst.isNotEmpty) {
        _ensureSpriteLoaded(newFirst);
      }
    }
  }

  @override
  void dispose() {
    _expandCurve.dispose();
    _expandCtrl.dispose();
    _scrubFrac.dispose();
    _previewVisible.dispose();
    _spriteRevision.dispose();
    _clearSpriteCache();
    super.dispose();
  }

  void _disposeImageDeferred(ui.Image image) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        image.dispose();
      } catch (_) {}
    });
  }

  void _clearSpriteCache() {
    if (_spriteCache.isEmpty) return;
    final toDispose = _spriteCache.values.toList();
    _spriteCache.clear();
    _spriteLoading.clear();
    for (final img in toDispose) {
      _disposeImageDeferred(img);
    }
  }

  ui.Image? _getSpriteLru(String url) {
    final existing = _spriteCache.remove(url);
    if (existing != null) {
      _spriteCache[url] = existing;
    }
    return existing;
  }

  void _syncExpandAnimation() {
    if (!mounted) return;
    final expanded = _isExpanded;
    if (_previewVisible.value != expanded) {
      _previewVisible.value = expanded;
    }
    final reduce = BiliMotion.reduceMotion(context);
    if (expanded) {
      if (reduce) {
        _expandCtrl.value = 1.0;
      } else {
        _expandCtrl.forward();
      }
    } else {
      if (reduce) {
        _expandCtrl.value = 0.0;
      } else {
        _expandCtrl.reverse();
      }
    }
  }

  Future<void> _ensureSpriteLoaded(String url) async {
    if (url.isEmpty ||
        _spriteCache.containsKey(url) ||
        _spriteLoading.contains(url)) {
      return;
    }
    _spriteLoading.add(url);
    try {
      final bytes = await BiliImageLoader.instance.load(
        url,
        type: BiliThumbType.original,
      );
      if (!mounted || bytes == null || bytes.isEmpty) return;

      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();

      // Guard against widget unmount or video switch while decoding asynchronously.
      final stillRelevant =
          mounted && (widget.videoShot?.images.contains(url) ?? false);
      if (!stillRelevant) {
        frame.image.dispose();
        return;
      }

      final replaced = _spriteCache.remove(url);
      if (replaced != null) {
        _disposeImageDeferred(replaced);
      }
      _spriteCache[url] = frame.image;

      while (_spriteCache.length > _maxSpriteSheets) {
        final oldestKey = _spriteCache.keys.first;
        final evicted = _spriteCache.remove(oldestKey);
        if (evicted != null) {
          _disposeImageDeferred(evicted);
        }
      }

      if (mounted && (_isExpanded || _expandCtrl.value > 0.0)) {
        _spriteRevision.value++;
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
    final accentColor = Theme.of(context).colorScheme.primary;
    final hasHighEnergy =
        widget.showHighEnergy && widget.highEnergyCurve.length >= 4;
    final reduce = BiliMotion.reduceMotion(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        _trackWidth = constraints.maxWidth > 0 ? constraints.maxWidth : 1.0;
        return ValueListenableBuilder<Duration>(
          valueListenable: widget.durationNotifier,
          builder: (context, duration, _) {
            final totalMs = duration.inMilliseconds.toDouble();
            final totalSec = totalMs / 1000.0;

            return Stack(
              clipBehavior: Clip.none,
              children: [
                // 1. Official High-Energy Progress Bar (高能进度条 / PBP) Bezier Silhouette
                if (hasHighEnergy)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: _barHitHeight / 2 + 1.5,
                    height: _waveMaxHeight,
                    child: ExcludeSemantics(
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: AnimatedBuilder(
                            animation: Listenable.merge([
                              _expandCurve,
                              widget.positionNotifier,
                              _scrubFrac,
                              _previewVisible,
                            ]),
                            builder: (context, _) {
                              final expandT = _expandCurve.value;
                              final previewOn = _previewVisible.value;
                              final scrubFrac = _scrubFrac.value;
                              final posFrac = totalMs > 0
                                  ? (_dragging
                                      ? scrubFrac
                                      : (widget.positionNotifier.value
                                                  .inMilliseconds /
                                              totalMs)
                                          .clamp(0.0, 1.0))
                                  : 0.0;
                              return CustomPaint(
                                painter: _HighEnergyWavePainter(
                                  curve: widget.highEnergyCurve,
                                  playedFrac: posFrac,
                                  hoverFrac: previewOn ? scrubFrac : null,
                                  expandProgress: expandT,
                                  accentColor: accentColor,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),

                // 2. Smooth Floating Thumbnail + Chapter + Tabular Timecode Preview Card
                if (totalSec > 0)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: hasHighEnergy ? 36 : 28,
                    child: ExcludeSemantics(
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: AnimatedBuilder(
                            animation: Listenable.merge([
                              _expandCurve,
                              _scrubFrac,
                              _previewVisible,
                              _spriteRevision,
                            ]),
                            builder: (context, _) {
                              final t = _expandCurve.value;
                              if (t <= 0.001 && !_previewVisible.value) {
                                return const SizedBox.shrink();
                              }
                              final previewFrac = _scrubFrac.value;
                              final previewSec = previewFrac * totalSec;
                              final previewChapter = widget.chapters.isNotEmpty
                                  ? _chapterAt(previewSec)
                                  : null;

                              ({String imageUrl, int col, int row})? spriteFrame;
                              ui.Image? spriteImage;
                              if (widget.videoShot != null) {
                                spriteFrame = widget.videoShot!
                                    .resolveFrame(previewSec, totalSec);
                                if (spriteFrame != null) {
                                  spriteImage =
                                      _getSpriteLru(spriteFrame.imageUrl);
                                  if (spriteImage == null) {
                                    _ensureSpriteLoaded(spriteFrame.imageUrl);
                                  }
                                }
                              }

                              final hasThumb =
                                  spriteImage != null && spriteFrame != null;
                              final rawCardWidth = hasThumb ? 168.0 : 104.0;
                              final cardWidth =
                                  rawCardWidth.clamp(72.0, _trackWidth);
                              final maxLeft =
                                  (_trackWidth - cardWidth).clamp(0.0, _trackWidth);
                              final previewLeft =
                                  (previewFrac * _trackWidth - cardWidth / 2)
                                      .clamp(0.0, maxLeft);

                              final scale = reduce ? 1.0 : (0.95 + 0.05 * t);
                              return Align(
                                alignment: Alignment.bottomLeft,
                                child: Transform.translate(
                                  offset: Offset(previewLeft, 0),
                                  child: Opacity(
                                    opacity: t.clamp(0.0, 1.0),
                                    child: Transform.scale(
                                      scale: scale,
                                      alignment: Alignment.bottomCenter,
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
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),

                // 3. Interactive Hit Target (>= 26px), Keyboard Scrub & Slider Semantics
                ValueListenableBuilder<Duration>(
                  valueListenable: widget.positionNotifier,
                  builder: (context, curPos, child) {
                    const stepMs = 5000;
                    final totalMsInt = totalMs.round();
                    final curMs = curPos.inMilliseconds
                        .clamp(0, totalMsInt > 0 ? totalMsInt : 0);
                    final nextMs =
                        totalMsInt > 0 ? (curMs + stepMs).clamp(0, totalMsInt) : 0;
                    final prevMs =
                        totalMsInt > 0 ? (curMs - stepMs).clamp(0, totalMsInt) : 0;
                    return Semantics(
                      slider: true,
                      label: '播放进度',
                      value:
                          '${FormatUtils.formatDurationObj(curPos)} / ${FormatUtils.formatDurationObj(duration)}',
                      increasedValue: FormatUtils.formatDurationObj(
                        Duration(milliseconds: nextMs),
                      ),
                      decreasedValue: FormatUtils.formatDurationObj(
                        Duration(milliseconds: prevMs),
                      ),
                      onIncrease: totalMsInt > 0
                          ? () => widget.onSeek(Duration(milliseconds: nextMs))
                          : null,
                      onDecrease: totalMsInt > 0
                          ? () => widget.onSeek(Duration(milliseconds: prevMs))
                          : null,
                      child: Focus(
                        onFocusChange: (f) {
                          if (_focused != f) {
                            setState(() => _focused = f);
                            if (f && totalMs > 0) {
                              _scrubFrac.value =
                                  (curPos.inMilliseconds / totalMs).clamp(0.0, 1.0);
                            }
                            _syncExpandAnimation();
                          }
                        },
                        onKeyEvent: (node, event) {
                          if (event is! KeyDownEvent &&
                              event is! KeyRepeatEvent) {
                            return KeyEventResult.ignored;
                          }
                          if (totalMsInt <= 0) return KeyEventResult.ignored;
                          if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                            widget.onSeek(Duration(milliseconds: nextMs));
                            return KeyEventResult.handled;
                          }
                          if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                            widget.onSeek(Duration(milliseconds: prevMs));
                            return KeyEventResult.handled;
                          }
                          if (event.logicalKey == LogicalKeyboardKey.home) {
                            widget.onSeek(Duration.zero);
                            return KeyEventResult.handled;
                          }
                          if (event.logicalKey == LogicalKeyboardKey.end) {
                            widget.onSeek(Duration(milliseconds: totalMsInt));
                            return KeyEventResult.handled;
                          }
                          return KeyEventResult.ignored;
                        },
                        child: child!,
                      ),
                    );
                  },
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (e) {
                      _scrubFrac.value = _fracFromDx(e.localPosition.dx);
                      if (!_hovering) {
                        setState(() => _hovering = true);
                      }
                      _syncExpandAnimation();
                    },
                    onHover: (e) {
                      final next = _fracFromDx(e.localPosition.dx);
                      if (!_dragging && (next - _scrubFrac.value).abs() > 0.0005) {
                        _scrubFrac.value = next;
                      }
                      if (!_hovering) {
                        setState(() => _hovering = true);
                        _syncExpandAnimation();
                      }
                    },
                    onExit: (_) {
                      if (_hovering) {
                        setState(() => _hovering = false);
                      }
                      _syncExpandAnimation();
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) {
                        if (totalMs <= 0) return;
                        final frac = _fracFromDx(d.localPosition.dx);
                        _scrubFrac.value = frac;
                        widget.onSeek(
                          Duration(milliseconds: (frac * totalMs).round()),
                        );
                      },
                      onHorizontalDragStart: (d) {
                        if (totalMs <= 0) return;
                        _scrubFrac.value = _fracFromDx(d.localPosition.dx);
                        setState(() => _dragging = true);
                        _syncExpandAnimation();
                        widget.onScrubStateChanged?.call(true);
                      },
                      onHorizontalDragUpdate: (d) {
                        if (totalMs <= 0) return;
                        _scrubFrac.value = _fracFromDx(d.localPosition.dx);
                      },
                      onHorizontalDragEnd: (_) {
                        if (totalMs <= 0) return;
                        final targetMs = (_scrubFrac.value * totalMs).round();
                        setState(() => _dragging = false);
                        _syncExpandAnimation();
                        widget.onScrubStateChanged?.call(false);
                        widget.onSeek(Duration(milliseconds: targetMs));
                      },
                      onHorizontalDragCancel: () {
                        setState(() => _dragging = false);
                        _syncExpandAnimation();
                        widget.onScrubStateChanged?.call(false);
                      },
                      child: SizedBox(
                        height: _barHitHeight,
                        width: double.infinity,
                        child: RepaintBoundary(
                          child: AnimatedBuilder(
                            animation: Listenable.merge([
                              _expandCurve,
                              widget.positionNotifier,
                              widget.bufferedNotifier,
                              _scrubFrac,
                              _previewVisible,
                            ]),
                            builder: (context, _) {
                              final expandT = _expandCurve.value;
                              final previewOn = _previewVisible.value;
                              final scrubFrac = _scrubFrac.value;
                              final posFrac = totalMs > 0
                                  ? (_dragging
                                      ? scrubFrac
                                      : (widget.positionNotifier.value
                                                  .inMilliseconds /
                                              totalMs)
                                          .clamp(0.0, 1.0))
                                  : 0.0;
                              final bufFrac = totalMs > 0
                                  ? (widget.bufferedNotifier.value
                                              .inMilliseconds /
                                          totalMs)
                                      .clamp(0.0, 1.0)
                                  : 0.0;

                              return CustomPaint(
                                painter: _BiliProgressPainter(
                                  playedFrac: posFrac,
                                  bufferedFrac: bufFrac,
                                  hoverFrac: previewOn ? scrubFrac : null,
                                  expandProgress: expandT,
                                  totalSec: totalSec,
                                  chapters: widget.chapters,
                                  accentColor: accentColor,
                                ),
                              );
                            },
                          ),
                        ),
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
    final hasThumb =
        spriteImage != null && spriteFrame != null && videoShot != null;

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

/// 1:1 Bilibili High-Energy Progress Bar (高能进度条 / PBP) smooth Bezier density wave.
class _HighEnergyWavePainter extends CustomPainter {
  final List<double> curve;
  final double playedFrac;
  final double? hoverFrac;
  final double expandProgress; // 0.0 idle -> 1.0 hover/drag
  final Color accentColor;

  _HighEnergyWavePainter({
    required this.curve,
    required this.playedFrac,
    required this.hoverFrac,
    required this.expandProgress,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (curve.length < 4 || size.width <= 0 || size.height <= 0) return;

    // Softly visible at 45% opacity when controls are visible, rising smoothly to 100% on hover/drag.
    final visibilityAlpha = 0.45 + 0.55 * expandProgress;
    final heightScale = 0.65 + 0.35 * expandProgress;
    final baseY = size.height;
    final usableH = (size.height - 2.0) * heightScale;

    final n = curve.length;
    final stepX = size.width / (n - 1);

    final strokePath = Path();
    final points = List<Offset>.generate(n, (i) {
      final v = curve[i].clamp(0.0, 1.0);
      final x = i * stepX;
      final y = baseY - (0.08 + 0.92 * v) * usableH;
      return Offset(x, y);
    });

    strokePath.moveTo(points.first.dx, points.first.dy);
    for (int i = 0; i < n - 1; i++) {
      final curr = points[i];
      final next = points[i + 1];
      final midX = (curr.dx + next.dx) / 2.0;
      final midY = (curr.dy + next.dy) / 2.0;
      strokePath.quadraticBezierTo(curr.dx, curr.dy, midX, midY);
    }
    strokePath.lineTo(points.last.dx, points.last.dy);

    final fillPath = Path.from(strokePath)
      ..lineTo(size.width, baseY)
      ..lineTo(0, baseY)
      ..close();

    final playedX = (playedFrac * size.width).clamp(0.0, size.width);

    // 1. Unplayed portion (subtle white 24% alpha)
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(playedX, 0, size.width, size.height));
    canvas.drawPath(
      fillPath,
      Paint()
        ..style = PaintingStyle.fill
        ..color = Colors.white.withValues(alpha: 0.24 * visibilityAlpha),
    );
    canvas.drawPath(
      strokePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: 0.40 * visibilityAlpha),
    );
    canvas.restore();

    // 2. Played portion (BiliPink / primary 48% alpha with crisp 1.2px top stroke)
    if (playedX > 0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(0, 0, playedX, size.height));
      canvas.drawPath(
        fillPath,
        Paint()
          ..style = PaintingStyle.fill
          ..color = accentColor.withValues(alpha: 0.48 * visibilityAlpha),
      );
      canvas.drawPath(
        strokePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = accentColor.withValues(alpha: 0.90 * visibilityAlpha),
      );
      canvas.restore();
    }

    // 3. Subtle hover vertical hairline across wave
    if (hoverFrac != null) {
      final hx = (hoverFrac! * size.width).clamp(1.0, size.width - 1.0);
      canvas.drawLine(
        Offset(hx, baseY - usableH),
        Offset(hx, baseY),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.45 * expandProgress)
          ..strokeWidth = 1.0,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HighEnergyWavePainter old) =>
      !identical(old.curve, curve) ||
      old.playedFrac != playedFrac ||
      old.hoverFrac != hoverFrac ||
      old.expandProgress != expandProgress ||
      old.accentColor != accentColor;
}

class _BiliProgressPainter extends CustomPainter {
  final double playedFrac;
  final double bufferedFrac;
  final double? hoverFrac;
  final double expandProgress; // 0.0 -> 1.0
  final double totalSec;
  final List<VideoChapterPoint> chapters;
  final Color accentColor;

  _BiliProgressPainter({
    required this.playedFrac,
    required this.bufferedFrac,
    required this.hoverFrac,
    required this.expandProgress,
    required this.totalSec,
    required this.chapters,
    this.accentColor = BiliTheme.biliPink,
  });

  /// Builds contiguous normalized [startFrac, endFrac] segments covering 0.0..1.0.
  List<(double, double)> _resolveChapterSegments() {
    if (chapters.isEmpty || totalSec <= 0) return const [(0.0, 1.0)];
    final cutPoints = <double>{0.0, 1.0};
    for (final c in chapters) {
      if (c.fromSec > 0 && c.fromSec < totalSec) {
        cutPoints.add((c.fromSec / totalSec).clamp(0.0, 1.0));
      }
      if (c.toSec > 0 && c.toSec < totalSec) {
        cutPoints.add((c.toSec / totalSec).clamp(0.0, 1.0));
      }
    }
    final sorted = cutPoints.toList()..sort();
    final segments = <(double, double)>[];
    for (int i = 0; i < sorted.length - 1; i++) {
      final a = sorted[i];
      final b = sorted[i + 1];
      if (b - a > 0.002) {
        segments.add((a, b));
      }
    }
    return segments.isEmpty ? const [(0.0, 1.0)] : segments;
  }

  void _paintTrackSegment({
    required Canvas canvas,
    required double left,
    required double right,
    required double cy,
    required double height,
    required double playedX,
    required double bufferedX,
    required double? hoverX,
  }) {
    if (right - left <= 0.5) return;
    final top = cy - height / 2.0;
    final radius = Radius.circular(height / 2.0);
    final segRRect = RRect.fromLTRBR(left, top, right, top + height, radius);

    canvas.save();
    canvas.clipRRect(segRRect);

    // Background rail
    canvas.drawRect(
      Rect.fromLTRB(left, top, right, top + height),
      Paint()..color = Colors.white.withValues(alpha: 0.24),
    );

    // Buffered range
    if (bufferedX > left) {
      canvas.drawRect(
        Rect.fromLTRB(left, top, math.min(right, bufferedX), top + height),
        Paint()..color = Colors.white.withValues(alpha: 0.44),
      );
    }

    // Hover subtle preview fill
    if (hoverX != null && hoverX > playedX && hoverX > left) {
      canvas.drawRect(
        Rect.fromLTRB(
          math.max(left, playedX),
          top,
          math.min(right, hoverX),
          top + height,
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.30),
      );
    }

    // Played accent range
    if (playedX > left) {
      canvas.drawRect(
        Rect.fromLTRB(left, top, math.min(right, playedX), top + height),
        Paint()..color = accentColor,
      );
    }

    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final trackHeight = 3.5 + 2.5 * expandProgress; // 3.5px -> 6.0px smoothly
    final cy = size.height / 2.0;
    final playedX = (playedFrac * size.width).clamp(0.0, size.width);
    final bufferedX = (bufferedFrac * size.width).clamp(0.0, size.width);
    final hoverX = hoverFrac != null
        ? (hoverFrac! * size.width).clamp(0.0, size.width)
        : null;

    if (chapters.isNotEmpty && totalSec > 0) {
      final segments = _resolveChapterSegments();
      const gap = 2.0;
      for (int i = 0; i < segments.length; i++) {
        final (startF, endF) = segments[i];
        final rawL = startF * size.width;
        final rawR = endF * size.width;
        final segL = i == 0 ? rawL : rawL + gap / 2.0;
        final segR = i == segments.length - 1 ? rawR : rawR - gap / 2.0;
        final isHoveredSeg = hoverFrac != null &&
            hoverFrac! >= startF &&
            (hoverFrac! < endF || i == segments.length - 1);
        final segH = isHoveredSeg
            ? trackHeight + 1.5 * expandProgress
            : trackHeight;
        _paintTrackSegment(
          canvas: canvas,
          left: segL,
          right: segR,
          cy: cy,
          height: segH,
          playedX: playedX,
          bufferedX: bufferedX,
          hoverX: hoverX,
        );
      }
    } else {
      _paintTrackSegment(
        canvas: canvas,
        left: 0,
        right: size.width,
        cy: cy,
        height: trackHeight,
        playedX: playedX,
        bufferedX: bufferedX,
        hoverX: hoverX,
      );
    }

    // Hover cursor vertical indicator
    if (hoverFrac != null) {
      final hx = (hoverFrac! * size.width).clamp(1.0, size.width - 1.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(hx, cy),
            width: 2,
            height: trackHeight + 6,
          ),
          const Radius.circular(1),
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.9),
      );
    }

    // Authentic Bilibili Mini Small-TV Scrubber Knob when expanded (> 0.25)
    final px = playedX;
    if (expandProgress > 0.25) {
      final tvT = ((expandProgress - 0.25) / 0.75).clamp(0.0, 1.0);
      final thumbRadius = 4.2 + 2.4 * tvT;
      final minX = thumbRadius * 1.15;
      final maxX = math.max(minX, size.width - thumbRadius * 1.15);
      paintBiliScrubberTvThumb(
        canvas,
        Offset(px.clamp(minX, maxX), cy),
        thumbRadius,
        accentColor,
      );
    } else if (expandProgress > 0.02) {
      canvas.drawCircle(
        Offset(px, cy),
        3.2 + 3.0 * expandProgress,
        Paint()..color = accentColor.withValues(alpha: 0.30 * expandProgress),
      );
      canvas.drawCircle(Offset(px, cy), 3.4, Paint()..color = accentColor);
    } else {
      canvas.drawCircle(Offset(px, cy), 3.2, Paint()..color = accentColor);
    }
  }

  @override
  bool shouldRepaint(covariant _BiliProgressPainter old) =>
      old.playedFrac != playedFrac ||
      old.bufferedFrac != bufferedFrac ||
      old.hoverFrac != hoverFrac ||
      old.expandProgress != expandProgress ||
      old.totalSec != totalSec ||
      old.chapters.length != chapters.length ||
      old.accentColor != accentColor;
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
