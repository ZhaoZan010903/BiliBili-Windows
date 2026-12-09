import 'dart:math' as math;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/state/app_state.dart';
import '../../models/video_models.dart';

class DanmakuController extends ChangeNotifier {
  final List<DanmakuItem> _liveAdded = [];

  List<DanmakuItem> drainLiveAdded() {
    if (_liveAdded.isEmpty) return const [];
    final copy = List<DanmakuItem>.from(_liveAdded);
    _liveAdded.clear();
    return copy;
  }

  void addInstantDanmaku(DanmakuItem item) {
    _liveAdded.add(item);
    notifyListeners();
  }
}

/// Pre-laid-out active danmaku entry.
/// Eliminates ~6,000 TextPainter.layout() calls/sec during 60fps playback.
class _ActiveDanmaku {
  final DanmakuItem item;
  final int track;
  final double width;
  final double height;
  final double fontSize;
  final double startTimeSec;
  final double durationSec;
  final TextPainter strokePainter;
  final TextPainter fillPainter;

  _ActiveDanmaku({
    required this.item,
    required this.track,
    required this.width,
    required this.height,
    required this.fontSize,
    required this.startTimeSec,
    required this.durationSec,
    required this.strokePainter,
    required this.fillPainter,
  });

  void dispose() {
    strokePainter.dispose();
    fillPainter.dispose();
  }
}

class DanmakuOverlay extends StatefulWidget {
  final List<DanmakuItem> danmakus;
  final ValueNotifier<Duration> positionNotifier;
  final ValueNotifier<bool> playingNotifier;
  final DanmakuSettings settings;
  final DanmakuController? controller;
  final bool hasActiveSubtitles;

  const DanmakuOverlay({
    super.key,
    required this.danmakus,
    required this.positionNotifier,
    required this.playingNotifier,
    required this.settings,
    this.controller,
    this.hasActiveSubtitles = false,
  });

  @override
  State<DanmakuOverlay> createState() => _DanmakuOverlayState();
}

class _DanmakuOverlayState extends State<DanmakuOverlay>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<int> _repaintTick = ValueNotifier<int>(0);
  final List<_ActiveDanmaku> _active = [];
  int _cursor = 0;
  double _lastVideoSec = 0;
  double _canvasWidth = 800;
  double _canvasHeight = 450;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
    widget.controller?.addListener(_onInstantDanmaku);
  }

  @override
  void didUpdateWidget(covariant DanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onInstantDanmaku);
      widget.controller?.addListener(_onInstantDanmaku);
    }
    if (!identical(oldWidget.danmakus, widget.danmakus) ||
        oldWidget.settings.opacity != widget.settings.opacity ||
        oldWidget.settings.fontSizeScale != widget.settings.fontSizeScale ||
        oldWidget.settings.blockColorful != widget.settings.blockColorful ||
        oldWidget.settings.blockedKeywords.length !=
            widget.settings.blockedKeywords.length) {
      _clearActive();
      _seekCursor(widget.positionNotifier.value.inMilliseconds / 1000.0);
      _repaintTick.value++;
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onInstantDanmaku);
    _ticker.dispose();
    _clearActive();
    _repaintTick.dispose();
    super.dispose();
  }

  void _clearActive() {
    for (final a in _active) {
      a.dispose();
    }
    _active.clear();
  }

  void _onInstantDanmaku() {
    final added = widget.controller?.drainLiveAdded() ?? const [];
    final nowSec = widget.positionNotifier.value.inMilliseconds / 1000.0;
    for (final item in added) {
      _spawn(item, nowSec);
    }
    if (added.isNotEmpty) {
      _repaintTick.value++;
    }
  }

  void _seekCursor(double sec) {
    _clearActive();
    int low = 0;
    int high = widget.danmakus.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (widget.danmakus[mid].timeSec < sec) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    _cursor = low;
    _lastVideoSec = sec;
  }

  void _onTick(Duration elapsed) {
    if (!mounted) return;
    if (!widget.settings.enabled) {
      if (_active.isNotEmpty) {
        _clearActive();
        _repaintTick.value++;
      }
      return;
    }

    final currentSec = widget.positionNotifier.value.inMilliseconds / 1000.0;
    final playing = widget.playingNotifier.value;

    if ((currentSec - _lastVideoSec).abs() > 1.5 ||
        currentSec < _lastVideoSec - 0.1) {
      _seekCursor(currentSec);
      _repaintTick.value++;
    }
    _lastVideoSec = currentSec;

    if (!playing) return;

    int spawnedThisFrame = 0;
    while (_cursor < widget.danmakus.length &&
        widget.danmakus[_cursor].timeSec <= currentSec) {
      final item = widget.danmakus[_cursor++];
      if (currentSec - item.timeSec <= 1.0 && spawnedThisFrame < 5) {
        _spawn(item, currentSec);
        spawnedThisFrame++;
      }
    }

    // Expire and cleanly dispose completed TextPainters
    for (int i = _active.length - 1; i >= 0; i--) {
      if (currentSec - _active[i].startTimeSec > _active[i].durationSec) {
        _active[i].dispose();
        _active.removeAt(i);
      }
    }

    // Notify ONLY CustomPainter — ZERO widget tree setState rebuilds!
    if (_active.isNotEmpty || spawnedThisFrame > 0) {
      _repaintTick.value++;
    }
  }

  void _spawn(DanmakuItem item, double nowSec) {
    final cfg = widget.settings;
    if (!cfg.enabled) return;

    final isTop = item.mode == 5;
    final isBottom = item.mode == 4;
    final isScroll = !isTop && !isBottom;

    if (isTop && !cfg.showTop) return;
    if (isBottom && !cfg.showBottom) return;
    if (isScroll && !cfg.showScroll) return;

    if (!item.isSelf) {
      if (cfg.blockColorful && (item.color & 0xFFFFFF) != 0xFFFFFF) {
        return;
      }
      if (cfg.blockedKeywords.isNotEmpty) {
        final lowerText = item.text.toLowerCase();
        for (final kw in cfg.blockedKeywords) {
          if (kw.isNotEmpty && lowerText.contains(kw.toLowerCase())) {
            return;
          }
        }
      }
    }

    final fontSize = (item.fontSize * 0.72 * cfg.fontSizeScale).clamp(13.0, 32.0);
    final lineHeight = fontSize * 1.38;
    final subReserve =
        (cfg.preventSubtitleOverlap && widget.hasActiveSubtitles) ? 78.0 : 0.0;
    final usableHeight = math.max(lineHeight, _canvasHeight - subReserve);
    final maxAreaHeight =
        (usableHeight * cfg.displayArea).clamp(lineHeight, usableHeight);
    final maxTracks = math.max(1, (maxAreaHeight / lineHeight).floor());

    // Pre-layout TextPainters once on spawn
    final baseColor = Color(item.color).withValues(alpha: cfg.opacity);
    final strokePainter = TextPainter(
      text: TextSpan(
        text: item.text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          fontFamily: 'Microsoft YaHei UI',
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..color = Colors.black.withValues(alpha: cfg.opacity * 0.78),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final fillPainter = TextPainter(
      text: TextSpan(
        text: item.text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          fontFamily: 'Microsoft YaHei UI',
          color: baseColor,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final exactWidth = fillPainter.width + 8;
    final duration = isScroll ? cfg.speed : 4.0;

    final track = _findTrack(
      isScroll: isScroll,
      isTop: isTop,
      isBottom: isBottom,
      maxTracks: maxTracks,
      nowSec: nowSec,
      width: exactWidth,
      duration: duration,
    );
    if (track < 0 && !item.isSelf) {
      strokePainter.dispose();
      fillPainter.dispose();
      return;
    }

    _active.add(
      _ActiveDanmaku(
        item: item,
        track: track < 0 ? 0 : track,
        width: exactWidth,
        height: fillPainter.height,
        fontSize: fontSize,
        startTimeSec: nowSec,
        durationSec: duration,
        strokePainter: strokePainter,
        fillPainter: fillPainter,
      ),
    );
  }

  int _findTrack({
    required bool isScroll,
    required bool isTop,
    required bool isBottom,
    required int maxTracks,
    required double nowSec,
    required double width,
    required double duration,
  }) {
    for (int t = 0; t < maxTracks; t++) {
      bool occupied = false;
      for (final a in _active) {
        final aIsTop = a.item.mode == 5;
        final aIsBottom = a.item.mode == 4;
        final aIsScroll = !aIsTop && !aIsBottom;
        if (a.track != t) continue;

        if (isScroll && aIsScroll) {
          final elapsed = nowSec - a.startTimeSec;
          final progress = (elapsed / a.durationSec).clamp(0.0, 1.0);
          final aRight =
              _canvasWidth - progress * (_canvasWidth + a.width) + a.width;
          if (aRight > _canvasWidth - 24) {
            occupied = true;
            break;
          }
          final speedNew = (_canvasWidth + width) / duration;
          final speedOld = (_canvasWidth + a.width) / a.durationSec;
          if (speedNew > speedOld) {
            final remainOld = a.durationSec - elapsed;
            final catchTime = (_canvasWidth - aRight) / (speedNew - speedOld);
            if (catchTime < remainOld) {
              occupied = true;
              break;
            }
          }
        } else if (isTop && aIsTop) {
          occupied = true;
          break;
        } else if (isBottom && aIsBottom) {
          occupied = true;
          break;
        }
      }
      if (!occupied) return t;
    }
    return -1;
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          _canvasWidth = constraints.maxWidth > 0 ? constraints.maxWidth : 800;
          _canvasHeight = constraints.maxHeight > 0 ? constraints.maxHeight : 450;
          return RepaintBoundary(
            child: CustomPaint(
              size: Size(_canvasWidth, _canvasHeight),
              painter: _DanmakuPainter(
                items: _active,
                positionNotifier: widget.positionNotifier,
                repaintTick: _repaintTick,
                bottomPadding:
                    (widget.settings.preventSubtitleOverlap &&
                            widget.hasActiveSubtitles)
                        ? 94.0
                        : 44.0,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DanmakuPainter extends CustomPainter {
  final List<_ActiveDanmaku> items;
  final ValueNotifier<Duration> positionNotifier;
  final double bottomPadding;

  _DanmakuPainter({
    required this.items,
    required this.positionNotifier,
    required Listenable repaintTick,
    this.bottomPadding = 44.0,
  }) : super(repaint: repaintTick);

  static final Paint _selfBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = const Color(0xFF00AEEC);

  @override
  void paint(Canvas canvas, Size size) {
    if (items.isEmpty) return;
    final currentSec = positionNotifier.value.inMilliseconds / 1000.0;

    for (final d in items) {
      final elapsed = currentSec - d.startTimeSec;
      if (elapsed < 0 || elapsed > d.durationSec) continue;

      final lineHeight = d.fontSize * 1.38;
      final isTop = d.item.mode == 5;
      final isBottom = d.item.mode == 4;

      double x;
      double y;
      if (isTop) {
        x = (size.width - d.width) / 2;
        y = 10 + d.track * lineHeight;
      } else if (isBottom) {
        x = (size.width - d.width) / 2;
        y = size.height - bottomPadding - (d.track + 1) * lineHeight;
      } else {
        final progress = elapsed / d.durationSec;
        x = size.width - progress * (size.width + d.width);
        y = 10 + d.track * lineHeight;
      }

      if (y < 0 || y + lineHeight > size.height) continue;

      final offset = Offset(x, y);
      d.strokePainter.paint(canvas, offset);
      d.fillPainter.paint(canvas, offset);

      if (d.item.isSelf) {
        final rect = Rect.fromLTWH(
          x - 4,
          y - 2,
          d.fillPainter.width + 8,
          d.height + 4,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          _selfBorderPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DanmakuPainter oldDelegate) =>
      oldDelegate.items != items ||
      oldDelegate.bottomPadding != bottomPadding;
}
