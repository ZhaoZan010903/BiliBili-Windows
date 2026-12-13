import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_icons.dart';

/// The server sends a nominal size (18 = small, 25 = standard).
/// Keep those proportions independent of the app's UI text scaler.
abstract final class DanmakuTypography {
  static const family = 'Noto Sans SC';
  static const fallback = [
    'Microsoft YaHei',
    'SimHei',
    'Segoe UI Emoji',
    'Segoe UI Symbol',
  ];

  static double fontSize(double nominal, double width, DanmakuSettings cfg) {
    final screenScale =
        cfg.followScreenScale ? (width / 960.0).clamp(0.70, 1.40) : 1.0;
    final px = nominal.clamp(14.0, 36.0) * cfg.fontSizeScale * screenScale;
    // Share glyph sizes across nearby window widths during a resize.
    return (px.clamp(12.0, 48.0) * 2).round() / 2;
  }

  static double outlineWidth(double size) => (size * 0.09).clamp(1.35, 3.2);

  // A black stroke disappears around dark text on dark scenes.
  static Color outlineColor(int argb) {
    final r = (argb >> 16) & 255;
    final g = (argb >> 8) & 255;
    final b = argb & 255;
    return 299 * r + 587 * g + 114 * b < 65000 ? Colors.white : Colors.black;
  }

  static ({TextPainter? strokePainter, TextPainter fillPainter}) layout({
    required DanmakuItem item,
    required DanmakuSettings cfg,
    required double fontSize,
    required int duplicateCount,
  }) {
    final opacity = cfg.opacity.clamp(0.15, 1.0);
    final outline = outlineColor(item.color);
    final width = outlineWidth(fontSize);
    final stroke = cfg.strokeStyle == 1
        ? null
        : (Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = outline.withValues(alpha: opacity * 0.90));
    final shadow = cfg.strokeStyle == 0
        ? null
        : [
            Shadow(
              color: outline.withValues(alpha: opacity * 0.88),
              offset: Offset(width * 0.6, width * 0.6),
              blurRadius: cfg.strokeStyle == 1 ? width : 0,
            ),
          ];
    // Use the same shaping parameters in both passes, including the count.
    // Explicit weight prevents synthetic bold on variable-font engines.
    TextPainter makePainter(Paint? edge) => TextPainter(
          text: TextSpan(
            text: item.text,
            style: TextStyle(
              fontFamily: cfg.font.family,
              fontFamilyFallback: cfg.font == DanmakuFont.recommended
                  ? fallback
                  : const [family, 'Segoe UI Emoji', 'Segoe UI Symbol'],
              fontSize: fontSize,
              fontWeight: cfg.font == DanmakuFont.recommended
                  ? null : cfg.boldFont ? FontWeight.w700 : FontWeight.w400,
              fontVariations: cfg.font != DanmakuFont.recommended
                  ? null : cfg.boldFont
                  ? const [FontVariation.weight(600)]
                  : const [FontVariation.weight(400)],
              height: 1.16,
              leadingDistribution: TextLeadingDistribution.even,
              foreground: edge,
              color: edge == null
                  ? Color(item.color).withValues(alpha: opacity)
                  : null,
              shadows: edge == null ? shadow : null,
            ),
            children: duplicateCount <= 1
                ? null
                : [
                    TextSpan(
                      text: ' ×$duplicateCount',
                      style: TextStyle(
                        fontSize: fontSize * 0.80,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
          ),
          textDirection: TextDirection.ltr,
          locale: const Locale('zh', 'CN'),
          maxLines: 1,
        )..layout();
    return (
      strokePainter: stroke == null ? null : makePainter(stroke),
      fillPainter: makePainter(null),
    );
  }
}

/// The preview shares the exact on-video typeface, opacity and outline.
class DanmakuStylePreview extends StatelessWidget {
  final DanmakuSettings settings;
  final double playerWidth;

  const DanmakuStylePreview({
    super.key,
    required this.settings,
    required this.playerWidth,
  });

  @override
  Widget build(BuildContext context) {
    final size = DanmakuTypography.fontSize(25, playerWidth, settings);
    return Semantics(
      label: '弹幕预览，字号 ${size.toStringAsFixed(1)}',
      child: Container(
        height: 66,
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(BiliTheme.rMd),
          gradient: const LinearGradient(
            begin: Alignment.bottomLeft,
            end: Alignment.topRight,
            colors: [Color(0xFF19435F), Color(0xFF78C4E0), Color(0xFFFBD8E7)],
          ),
        ),
        child: CustomPaint(painter: _PreviewPainter(settings, size)),
      ),
    );
  }
}

class _PreviewPainter extends CustomPainter {
  final DanmakuSettings settings;
  final double fontSize;

  const _PreviewPainter(this.settings, this.fontSize);

  @override
  void paint(Canvas canvas, Size size) {
    final sample = DanmakuTypography.layout(
      item: const DanmakuItem(
        timeSec: 0,
        mode: 1,
        fontSize: 25,
        color: 0xFFFFFFFF,
        text: '干杯！2333',
      ),
      cfg: settings,
      fontSize: fontSize,
      duplicateCount: 1,
    );
    final fill = sample.fillPainter;
    final offset =
        Offset((size.width - fill.width) / 2, (size.height - fill.height) / 2);
    sample.strokePainter?.paint(canvas, offset);
    fill.paint(canvas, offset);
    sample.strokePainter?.dispose();
    fill.dispose();
  }

  @override
  bool shouldRepaint(_PreviewPainter old) =>
      old.fontSize != fontSize ||
      old.settings.boldFont != settings.boldFont ||
      old.settings.font != settings.font ||
      old.settings.opacity != settings.opacity ||
      old.settings.strokeStyle != settings.strokeStyle;
}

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

/// Shared interpolated clock read by [_DanmakuPainter] at 60-144Hz without
/// triggering widget-tree rebuilds.
class _DanmakuClock {
  double positionSec = 0.0;
}

/// Pre-laid-out active danmaku entry.
/// Mutable style/timing fields allow in-place live updates when opacity,
/// fontSizeScale, strokeStyle, boldFont, speed, or duplicate counts change
/// without wiping active danmaku off screen.
class _ActiveDanmaku {
  final DanmakuItem item;
  final int sourceIndex;
  final String normalizedKey;
  double y;
  double width;
  double height;
  double lineHeight;
  double startTimeSec;
  double durationSec;
  int duplicateCount;
  TextPainter? strokePainter;
  TextPainter fillPainter;

  // Single-item hover/click inspection pause state
  bool isPaused = false;
  double pausedAtSec = 0.0;

  _ActiveDanmaku({
    required this.item,
    required this.sourceIndex,
    required this.normalizedKey,
    required this.y,
    required this.width,
    required this.height,
    required this.lineHeight,
    required this.startTimeSec,
    required this.durationSec,
    required this.duplicateCount,
    required this.strokePainter,
    required this.fillPainter,
  });

  bool get isTop => item.mode == 5;
  bool get isBottom => item.mode == 4;
  bool get isScroll => !isTop && !isBottom;
  bool get isReverse => item.mode == 6;

  double effectiveTimeSec(double clockSec) => isPaused ? pausedAtSec : clockSec;

  double currentX(double canvasWidth, double clockSec) {
    if (isTop || isBottom) {
      return (canvasWidth - fillPainter.width) / 2.0;
    }
    final elapsed = effectiveTimeSec(clockSec) - startTimeSec;
    final progress =
        durationSec > 0 ? (elapsed / durationSec).clamp(0.0, 1.0) : 0.0;
    final distance = progress * (canvasWidth + width);
    return isReverse ? distance - width : canvasWidth - distance;
  }

  Rect hitRect(double canvasWidth, double clockSec) {
    final x = currentX(canvasWidth, clockSec);
    return Rect.fromLTWH(
      x - 6.0,
      y - 4.0,
      fillPainter.width + 12.0,
      height + 8.0,
    );
  }

  void replacePainters({
    required TextPainter? newStroke,
    required TextPainter newFill,
    required double newWidth,
    required double newHeight,
    required double newLineHeight,
  }) {
    strokePainter?.dispose();
    fillPainter.dispose();
    strokePainter = newStroke;
    fillPainter = newFill;
    width = newWidth;
    height = newHeight;
    lineHeight = newLineHeight;
  }

  void dispose() {
    strokePainter?.dispose();
    fillPainter.dispose();
  }
}

class DanmakuOverlay extends StatefulWidget {
  final String? mediaKey;
  final List<DanmakuItem> danmakus;
  final ValueNotifier<Duration> positionNotifier;
  final ValueNotifier<bool> playingNotifier;
  final DanmakuSettings settings;
  final DanmakuController? controller;
  final bool hasActiveSubtitles;
  final double playbackSpeed;
  final bool visible;
  final bool isLive;
  final Future<void> Function(DanmakuItem item)? onLikeDanmaku;
  final Set<int> likedDanmakuIds;
  final ValueChanged<String>? onBlockSender;
  final bool interactive;

  const DanmakuOverlay({
    super.key,
    this.mediaKey,
    required this.danmakus,
    required this.positionNotifier,
    required this.playingNotifier,
    required this.settings,
    this.controller,
    this.hasActiveSubtitles = false,
    this.playbackSpeed = 1.0,
    this.visible = true,
    this.isLive = false,
    this.onLikeDanmaku,
    this.likedDanmakuIds = const {},
    this.onBlockSender,
    this.interactive = true,
  });

  @override
  State<DanmakuOverlay> createState() => DanmakuOverlayState();
}

class DanmakuOverlayState extends State<DanmakuOverlay>
    with TickerProviderStateMixin {
  static const double _topPadding = 10.0;
  static const double _duplicateWindowSec = 2.5;
  static const int _maxActiveDanmaku = 180;
  static const double _pillEstimatedWidth = 256.0;
  static const double _pillHeight = 32.0;

  late final Ticker _ticker;
  late final AnimationController _pillAnimCtrl;
  late final CurvedAnimation _pillCurve;
  final ValueNotifier<int> _repaintTick = ValueNotifier<int>(0);
  final _DanmakuClock _clock = _DanmakuClock();
  final List<_ActiveDanmaku> _active = [];
  final List<({String text, double timeSec, int mode, int color, int dmid})>
      _recentInstantSelf = [];

  int _cursor = 0;
  double _lastRawPosSec = 0.0;
  Duration? _lastTickElapsed;
  double _canvasWidth = 800.0;
  double _canvasHeight = 450.0;
  double _textScale = 1.0;
  double _lastStyledWidth = 800.0;
  double _lastBoundsHeight = 450.0;
  bool _hasWeightMetadata = true;
  bool _resizeRebuildScheduled = false;

  // Cached compiled filter rules for zero per-item regex allocations.
  Set<String> _blockedMidHashSet = const {};
  List<({String rawLower, RegExp? regex})> _compiledKeywordRules = const [];

  // Interactive hover/click inspection state (pauses only the inspected danmaku).
  _ActiveDanmaku? _inspected;
  _ActiveDanmaku? _pendingHoverTarget;
  DanmakuItem? _lastPillItem;
  Rect? _lastPillRect;
  bool _lastPillShowAbove = true;
  Offset _lastPointerPos = Offset.zero;
  Timer? _hoverIntentTimer;
  Timer? _dismissTimer;
  bool _hoveringPill = false;
  Rect? _pillRect;
  bool _copiedFlash = false;
  Timer? _copiedFlashTimer;
  final Set<int> _pendingLikes = {};

  bool get isInspecting => _inspected != null;

  // The player clock wakes the canvas near the next cue. A future comment
  // minutes away should not schedule 165 empty frames every second.
  bool get _cueNear =>
      !widget.isLive &&
      _cursor < widget.danmakus.length &&
      widget.danmakus[_cursor].timeSec <=
          widget.positionNotifier.value.inMicroseconds / 1e6 +
              0.35 * widget.playbackSpeed.clamp(1.0, 4.0);

  bool get _shouldTick =>
      mounted &&
      widget.playingNotifier.value &&
      widget.settings.enabled &&
      widget.visible &&
      (_active.isNotEmpty || _cueNear);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _pillAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 145),
      reverseDuration: const Duration(milliseconds: 115),
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed &&
            _inspected == null &&
            _lastPillItem != null &&
            mounted) {
          setState(() {
            _lastPillItem = null;
            _lastPillRect = null;
          });
        }
      });
    _pillCurve = CurvedAnimation(
      parent: _pillAnimCtrl,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );

    _rebuildFilterCaches(widget.settings);
    _detectWeightMetadata();
    final initSec = widget.isLive
        ? 0.0
        : widget.positionNotifier.value.inMilliseconds / 1000.0;
    _clock.positionSec = initSec;
    _lastRawPosSec = initSec;
    _seekCursor(initSec);

    widget.playingNotifier.addListener(_onPlayingChanged);
    widget.positionNotifier.addListener(_onIdlePosition);
    widget.controller?.addListener(_onInstantDanmaku);
    _syncTickerState();
  }

  @override
  void didUpdateWidget(covariant DanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onInstantDanmaku);
      widget.controller?.addListener(_onInstantDanmaku);
    }
    if (oldWidget.playingNotifier != widget.playingNotifier) {
      oldWidget.playingNotifier.removeListener(_onPlayingChanged);
      widget.playingNotifier.addListener(_onPlayingChanged);
    }
    if (oldWidget.positionNotifier != widget.positionNotifier) {
      oldWidget.positionNotifier.removeListener(_onIdlePosition);
      widget.positionNotifier.addListener(_onIdlePosition);
    }

    final mediaKeyChanged = widget.mediaKey != oldWidget.mediaKey;
    final clearedWithoutKey = widget.mediaKey == null &&
        oldWidget.mediaKey == null &&
        widget.danmakus.isEmpty &&
        oldWidget.danmakus.isNotEmpty;

    if (mediaKeyChanged || clearedWithoutKey) {
      if (mediaKeyChanged) {
        _pendingLikes.clear();
      }
      _recentInstantSelf.clear();
      _detectWeightMetadata();
      final nowSec = widget.isLive
          ? 0.0
          : widget.positionNotifier.value.inMilliseconds / 1000.0;
      _clock.positionSec = nowSec;
      _lastRawPosSec = nowSec;
      _seekCursor(nowSec);
      _repaintTick.value++;
    } else if (!identical(oldWidget.danmakus, widget.danmakus)) {
      // Same media (e.g. sending or liking a danmaku): preserve all active
      // on-screen danmaku and only binary-search update the spawn cursor.
      _detectWeightMetadata();
      final nowSec = widget.isLive
          ? _clock.positionSec
          : (_ticker.isActive
              ? _clock.positionSec
              : widget.positionNotifier.value.inMilliseconds / 1000.0);
      if (oldWidget.danmakus.isEmpty && _active.isEmpty) {
        _seekCursor(nowSec);
      } else {
        _updateCursorPreservingActive(nowSec);
      }
      _repaintTick.value++;
    }

    final oldS = oldWidget.settings;
    final newS = widget.settings;

    if (oldS.enableRegexBlock != newS.enableRegexBlock ||
        oldS.blockedKeywords != newS.blockedKeywords ||
        oldS.blockedMidHashes != newS.blockedMidHashes) {
      _rebuildFilterCaches(newS);
    }

    if (!widget.interactive && oldWidget.interactive) {
      dismissInspection();
    }

    if (!newS.enabled) {
      dismissInspection();
      _syncTickerState();
      // When reduced-motion is enabled, AnimatedOpacity finishes in 0ms; clear immediately.
      if (BiliMotion.reduceMotion(context) && _active.isNotEmpty) {
        _clearActive();
        _repaintTick.value++;
      }
      return;
    }

    final enabledJustTurnedOn = !oldS.enabled && newS.enabled;
    if (enabledJustTurnedOn) {
      final nowSec = widget.isLive
          ? _clock.positionSec
          : widget.positionNotifier.value.inMilliseconds / 1000.0;
      _clock.positionSec = nowSec;
      _lastRawPosSec = nowSec;
      if (!widget.isLive) {
        _seekCursor(nowSec);
      }
      _repaintTick.value++;
      _syncTickerState();
      return;
    }

    final settingsChanged = oldS != newS ||
        oldWidget.hasActiveSubtitles != widget.hasActiveSubtitles;

    if (settingsChanged) {
      // 1. Prune ONLY active items disallowed by updated filter settings.
      bool changed = false;
      for (int i = _active.length - 1; i >= 0; i--) {
        final entry = _active[i];
        if (!_isItemAllowed(entry.item, newS,
            itemIndexHint: entry.sourceIndex)) {
          if (identical(_active[i], _inspected)) {
            _clearInspectionRefs();
          }
          _active[i].dispose();
          _active.removeAt(i);
          changed = true;
        }
      }

      // 2. Smoothly adapt active scroll durations without teleporting X.
      if (oldS.speed != newS.speed && _active.isNotEmpty) {
        final nowSec = _clock.positionSec;
        final nextDur = newS.speed.clamp(4.0, 13.0);
        for (final a in _active) {
          if (!a.isScroll) continue;
          final refSec = a.effectiveTimeSec(nowSec);
          final elapsed = (refSec - a.startTimeSec).clamp(0.0, a.durationSec);
          final progress = a.durationSec > 0
              ? (elapsed / a.durationSec).clamp(0.0, 1.0)
              : 0.0;
          a.startTimeSec = refSec - progress * nextDur;
          a.durationSec = nextDur;
        }
        changed = true;
      }

      // 3. Rebuild active TextPainters IN-PLACE on visual style edits.
      final styleChanged = oldS.opacity != newS.opacity ||
          oldS.fontSizeScale != newS.fontSizeScale ||
          oldS.followScreenScale != newS.followScreenScale ||
          oldS.strokeStyle != newS.strokeStyle ||
          oldS.font != newS.font ||
          oldS.boldFont != newS.boldFont;

      if (styleChanged && _active.isNotEmpty) {
        _rebuildActivePainters(newS);
        changed = true;
      }

      // 4. Clamp active Y positions inside updated area/subtitle bounds.
      final boundsChanged = oldS.displayArea != newS.displayArea ||
          oldS.font != newS.font ||
          oldS.boldFont != newS.boldFont ||
          oldS.preventSubtitleOverlap != newS.preventSubtitleOverlap ||
          oldWidget.hasActiveSubtitles != widget.hasActiveSubtitles ||
          oldS.fontSizeScale != newS.fontSizeScale ||
          oldS.followScreenScale != newS.followScreenScale;
      if (boundsChanged && _active.isNotEmpty) {
        _reflowTracks(newS);
        changed = true;
      }

      if (changed) {
        _repaintTick.value++;
      }
    }

    _syncTickerState();
  }

  @override
  void dispose() {
    _hoverIntentTimer?.cancel();
    _dismissTimer?.cancel();
    _copiedFlashTimer?.cancel();
    widget.controller?.removeListener(_onInstantDanmaku);
    widget.playingNotifier.removeListener(_onPlayingChanged);
    widget.positionNotifier.removeListener(_onIdlePosition);
    _clearActive();
    _ticker.dispose();
    _pillCurve.dispose();
    _pillAnimCtrl.dispose();
    _repaintTick.dispose();
    super.dispose();
  }

  void _rebuildFilterCaches(DanmakuSettings cfg) {
    _blockedMidHashSet = cfg.blockedMidHashes
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    final rules = <({String rawLower, RegExp? regex})>[];
    for (final raw in cfg.blockedKeywords) {
      final kw = raw.trim();
      if (kw.isEmpty) continue;
      RegExp? compiled;
      if (cfg.enableRegexBlock) {
        try {
          compiled = RegExp(kw, caseSensitive: false);
        } catch (_) {
          compiled = null;
        }
      }
      rules.add((rawLower: kw.toLowerCase(), regex: compiled));
    }
    _compiledKeywordRules = rules;
  }

  void _rebuildActivePainters(DanmakuSettings cfg) {
    _lastStyledWidth = _canvasWidth;
    for (final a in _active) {
      final fontSize = _resolveFontSize(a.item, cfg);
      final lineHeight = fontSize * 1.28;
      final built = DanmakuTypography.layout(
        item: a.item,
        cfg: cfg,
        fontSize: fontSize,
        duplicateCount: a.duplicateCount,
      );
      a.replacePainters(
        newStroke: built.strokePainter,
        newFill: built.fillPainter,
        newWidth: built.fillPainter.width + 8.0,
        newHeight: built.fillPainter.height,
        newLineHeight: lineHeight,
      );
    }
  }

  void _scheduleResizeUpdate() {
    if (_resizeRebuildScheduled) return;
    _resizeRebuildScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resizeRebuildScheduled = false;
      if (!mounted || !widget.settings.enabled || _active.isEmpty) return;
      final cfg = widget.settings;
      bool changed = false;
      if (cfg.followScreenScale &&
          (_canvasWidth - _lastStyledWidth).abs() > 24.0) {
        _rebuildActivePainters(cfg);
        changed = true;
      }
      if (changed || (_canvasHeight - _lastBoundsHeight).abs() > 1) {
        _lastBoundsHeight = _canvasHeight;
        _reflowTracks(cfg);
        changed = true;
      }
      if (changed) {
        _repaintTick.value++;
        if (_inspected != null) setState(() {});
      }
    });
  }

  void _detectWeightMetadata() {
    final list = widget.danmakus;
    if (list.length < 20) {
      _hasWeightMetadata = true;
      return;
    }
    final sampleCount = math.min(list.length, 60);
    for (int i = 0; i < sampleCount; i++) {
      if (list[i].weight != 5) {
        _hasWeightMetadata = true;
        return;
      }
    }
    _hasWeightMetadata = false;
  }

  void _syncTickerState() {
    if (_shouldTick) {
      if (!_ticker.isActive) {
        if (!widget.isLive) {
          final rawSec = widget.positionNotifier.value.inMilliseconds / 1000.0;
          if ((rawSec - _clock.positionSec).abs() > 0.25) {
            _clock.positionSec = rawSec;
          }
          _lastRawPosSec = rawSec;
        }
        _lastTickElapsed = null;
        _ticker.start();
      }
    } else {
      if (_ticker.isActive) {
        _ticker.stop();
      }
      _lastTickElapsed = null;
    }
  }

  void _onPlayingChanged() {
    _syncTickerState();
  }

  void _onIdlePosition() {
    if (widget.isLive || _ticker.isActive || !widget.settings.enabled) return;
    final rawSec = widget.positionNotifier.value.inMicroseconds / 1e6;
    final seek = (rawSec - _lastRawPosSec).abs() > 1.5 ||
        rawSec < _lastRawPosSec - 0.15;
    _lastRawPosSec = rawSec;
    if (seek) {
      _clock.positionSec = rawSec;
      _seekCursor(rawSec);
      _repaintTick.value++;
    } else if (_active.isEmpty) {
      _clock.positionSec = rawSec;
    }
    _syncTickerState();
  }

  void _clearInspectionRefs() {
    _hoverIntentTimer?.cancel();
    _dismissTimer?.cancel();
    _copiedFlashTimer?.cancel();
    _inspected = null;
    _pendingHoverTarget = null;
    _hoveringPill = false;
    _pillRect = null;
    _lastPillItem = null;
    _lastPillRect = null;
    _pillAnimCtrl.value = 0.0;
  }

  void _clearActive() {
    _clearInspectionRefs();
    _recentInstantSelf.clear();
    for (final a in _active) {
      a.dispose();
    }
    _active.clear();
  }

  void _recordInstantSelf(DanmakuItem item) {
    if (!item.isSelf) return;
    _recentInstantSelf.add((
      text: item.text.trim(),
      timeSec: item.timeSec,
      mode: item.mode,
      color: item.color,
      dmid: item.dmid,
    ));
    if (_recentInstantSelf.length > 32) {
      _recentInstantSelf.removeAt(0);
    }
  }

  bool _wasRecentlyInjectedSelf(DanmakuItem item) {
    if (!item.isSelf) return false;
    final trimmed = item.text.trim();
    for (int i = _recentInstantSelf.length - 1; i >= 0; i--) {
      final rec = _recentInstantSelf[i];
      if (item.dmid > 0 && rec.dmid > 0 && item.dmid == rec.dmid) {
        return true;
      }
      if (rec.text == trimmed &&
          rec.mode == item.mode &&
          rec.color == item.color &&
          (rec.timeSec - item.timeSec).abs() <= 3.0) {
        return true;
      }
    }
    for (int i = _active.length - 1; i >= 0; i--) {
      final existing = _active[i].item;
      if (!existing.isSelf) continue;
      if (item.dmid > 0 && existing.dmid > 0 && item.dmid == existing.dmid) {
        return true;
      }
      if (existing.text.trim() == trimmed &&
          existing.mode == item.mode &&
          existing.color == item.color &&
          (existing.timeSec - item.timeSec).abs() <= 3.0) {
        return true;
      }
    }
    return false;
  }

  void _onInstantDanmaku() {
    final added = widget.controller?.drainLiveAdded() ?? const [];
    if (added.isEmpty) return;
    if (!widget.settings.enabled ||
        !widget.visible ||
        (widget.isLive && !widget.playingNotifier.value)) {
      return;
    }
    final nowSec = widget.isLive
        ? _clock.positionSec
        : (_ticker.isActive
            ? _clock.positionSec
            : widget.positionNotifier.value.inMilliseconds / 1000.0);
    _clock.positionSec = nowSec;
    bool changed = false;
    for (final item in added) {
      if (_spawn(item, nowSec, itemIndexHint: 0)) {
        changed = true;
        if (item.isSelf) _recordInstantSelf(item);
      }
    }
    if (changed) {
      _repaintTick.value++;
      _syncTickerState();
    }
  }

  void _updateCursorPreservingActive(double sec) {
    int low = 0;
    int high = widget.danmakus.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (widget.danmakus[mid].timeSec <= sec) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    _cursor = low;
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
  }

  void _onTick(Duration elapsed) {
    if (!_shouldTick) {
      _syncTickerState();
      return;
    }

    double dt = 0.0;
    if (_lastTickElapsed != null) {
      dt = (elapsed - _lastTickElapsed!).inMicroseconds / 1000000.0;
      // A long stall is reconciled against media time below. Never invent
      // a 60 Hz tick after a pause, monitor switch or hidden window.
      if (dt < 0.0 || dt > 0.1) dt = 0;
    }
    _lastTickElapsed = elapsed;

    if (widget.isLive) {
      _clock.positionSec += dt;
    } else {
      final rawPosSec = widget.positionNotifier.value.inMicroseconds / 1e6;
      if ((rawPosSec - _lastRawPosSec).abs() > 1.5 ||
          rawPosSec < _lastRawPosSec - 0.15) {
        _lastRawPosSec = rawPosSec;
        _clock.positionSec = rawPosSec;
        _seekCursor(rawPosSec);
        _repaintTick.value++;
        return;
      }
      _lastRawPosSec = rawPosSec;

      // Smooth sub-frame interpolation synced with playbackSpeed.
      final speed = widget.playbackSpeed.clamp(0.25, 4.0);
      _clock.positionSec += dt * speed;
      final drift = rawPosSec - _clock.positionSec;
      if (drift.abs() > 0.35) {
        _clock.positionSec = rawPosSec;
      } else if (drift.abs() > 0.02) {
        _clock.positionSec += drift * (dt * 4.5).clamp(0.0, 0.25);
      }
    }

    final currentSec = _clock.positionSec;

    // Retire stale text before allocating tracks. Always invalidate the final
    // frame, including the transition from one fixed comment to an empty canvas.
    bool needsPaint = false;
    for (int i = _active.length - 1; i >= 0; i--) {
      final a = _active[i];
      if (a.isPaused) continue;
      if (currentSec - a.startTimeSec > a.durationSec) {
        if (identical(a, _pendingHoverTarget)) {
          _pendingHoverTarget = null;
          _hoverIntentTimer?.cancel();
        }
        a.dispose();
        _active.removeAt(i);
        needsPaint = true;
      } else if (a.isScroll) {
        needsPaint = true;
      }
    }

    int spawnedThisFrame = 0;
    if (!widget.isLive) {
      while (_cursor < widget.danmakus.length &&
          widget.danmakus[_cursor].timeSec <= currentSec) {
        final idx = _cursor;
        final item = widget.danmakus[_cursor++];
        if (_wasRecentlyInjectedSelf(item)) {
          continue;
        }
        if (currentSec - item.timeSec <= 1.2 && spawnedThisFrame < 6) {
          if (_spawn(item, currentSec, itemIndexHint: idx)) {
            spawnedThisFrame++;
          }
        }
      }
    }

    if (needsPaint || spawnedThisFrame > 0) {
      _repaintTick.value++;
    }
    if (!_shouldTick) _syncTickerState();
  }

  // ===========================================================================
  // INTERACTIVE ON-SCREEN DANMAKU HIT-TEST & SINGLE-ITEM FREEZE
  // ===========================================================================

  _ActiveDanmaku? _hitTest(Offset localPos) {
    if (!widget.interactive || !widget.settings.enabled || _active.isEmpty) {
      return null;
    }
    final nowSec = _clock.positionSec;
    for (int i = _active.length - 1; i >= 0; i--) {
      final d = _active[i];
      final elapsed = d.effectiveTimeSec(nowSec) - d.startTimeSec;
      if (elapsed < -0.05 || elapsed > d.durationSec) continue;
      if (d.hitRect(_canvasWidth, nowSec).contains(localPos)) {
        return d;
      }
    }
    return null;
  }

  /// Called by parent player on canvas mouse hover. Returns `true` when hovering
  /// an active danmaku or the floating action pill.
  bool handlePointerHover(Offset localPos) {
    if (!widget.interactive || !widget.settings.enabled) {
      if (_inspected != null) dismissInspection();
      return false;
    }
    _lastPointerPos = localPos;
    if (_hoveringPill) return true;

    final inspected = _inspected;
    if (inspected != null) {
      final itemRect = inspected.hitRect(_canvasWidth, _clock.positionSec);
      final pill = _pillRect;
      final safeRect = pill != null
          ? itemRect.expandToInclude(pill).inflate(10.0)
          : itemRect.inflate(10.0);
      if (safeRect.contains(localPos)) {
        _dismissTimer?.cancel();
        return true;
      }
      // Cursor left the inspected danmaku + action pill area.
      _scheduleDismiss(const Duration(milliseconds: 140));
    }

    final hit = _hitTest(localPos);
    if (hit == null) {
      _hoverIntentTimer?.cancel();
      _pendingHoverTarget = null;
      return false;
    }

    if (identical(hit, _inspected)) {
      _dismissTimer?.cancel();
      return true;
    }

    if (!identical(hit, _pendingHoverTarget)) {
      _pendingHoverTarget = hit;
      _hoverIntentTimer?.cancel();
      _hoverIntentTimer = Timer(const Duration(milliseconds: 110), () {
        if (!mounted ||
            !widget.interactive ||
            !widget.settings.enabled ||
            !identical(_pendingHoverTarget, hit) ||
            !_active.contains(hit)) {
          return;
        }
        // Verify cursor is still over the danmaku (with generous 8px tolerance).
        final rect = hit.hitRect(_canvasWidth, _clock.positionSec).inflate(8.0);
        if (rect.contains(_lastPointerPos)) {
          _inspectDanmaku(hit);
        }
      });
    }
    return true;
  }

  /// Called by parent player on canvas click BEFORE toggling play/pause.
  /// Returns `true` if a danmaku was clicked (consuming the tap so video stays playing).
  bool handleCanvasTap(Offset localPos) {
    if (!widget.interactive || !widget.settings.enabled) return false;
    final hit = _hitTest(localPos);
    if (hit != null) {
      _hoverIntentTimer?.cancel();
      _dismissTimer?.cancel();
      _inspectDanmaku(hit);
      return true;
    }
    if (_inspected != null) {
      dismissInspection();
    }
    return false;
  }

  void handlePointerExit() {
    _hoverIntentTimer?.cancel();
    _pendingHoverTarget = null;
    if (_inspected != null && !_hoveringPill) {
      _scheduleDismiss(const Duration(milliseconds: 140));
    }
  }

  void _inspectDanmaku(_ActiveDanmaku target) {
    if (identical(_inspected, target)) return;
    _dismissTimer?.cancel();
    _copiedFlashTimer?.cancel();
    if (_inspected != null) {
      _resumeDanmaku(_inspected!);
    }
    target.isPaused = true;
    target.pausedAtSec = _clock.positionSec;
    _inspected = target;
    _copiedFlash = false;
    final layout = _computePillLayout(target);
    _pillRect = layout.rect;
    _lastPillItem = target.item;
    _lastPillRect = layout.rect;
    _lastPillShowAbove = layout.showAbove;
    _repaintTick.value++;
    if (mounted) {
      if (BiliMotion.reduceMotion(context)) {
        _pillAnimCtrl.value = 1.0;
      } else {
        _pillAnimCtrl.forward(from: 0.0);
      }
      setState(() {});
    }
  }

  void _resumeDanmaku(_ActiveDanmaku d) {
    if (!d.isPaused) return;
    final delta = _clock.positionSec - d.pausedAtSec;
    if (delta > 0) {
      d.startTimeSec += delta;
    }
    d.isPaused = false;
  }

  void _scheduleDismiss(Duration delay) {
    _dismissTimer?.cancel();
    _dismissTimer = Timer(delay, () {
      if (!mounted || _hoveringPill) return;
      dismissInspection();
    });
  }

  void dismissInspection() {
    _hoverIntentTimer?.cancel();
    _dismissTimer?.cancel();
    _pendingHoverTarget = null;
    final prev = _inspected;
    if (prev == null) return;
    _resumeDanmaku(prev);
    _inspected = null;
    _hoveringPill = false;
    _pillRect = null;
    _repaintTick.value++;
    if (mounted) {
      if (BiliMotion.reduceMotion(context)) {
        _pillAnimCtrl.value = 0.0;
        _lastPillItem = null;
        _lastPillRect = null;
      } else {
        _pillAnimCtrl.reverse();
      }
      setState(() {});
    }
  }

  ({Rect rect, bool showAbove}) _computePillLayout(_ActiveDanmaku target) {
    final rect = target.hitRect(_canvasWidth, _clock.positionSec);
    final scaledW = _pillEstimatedWidth * _textScale.clamp(1.0, 1.4);
    final pillW = math.min(scaledW, math.max(140.0, _canvasWidth - 16.0));
    final maxLeft = math.max(8.0, _canvasWidth - pillW - 8.0);
    final left = (rect.center.dx - pillW / 2.0).clamp(8.0, maxLeft);
    final showAbove = rect.top >= _pillHeight + 12.0;
    final maxTop = math.max(6.0, _canvasHeight - _pillHeight - 6.0);
    final top = showAbove
        ? (rect.top - _pillHeight - 6.0).clamp(6.0, maxTop)
        : (rect.bottom + 6.0).clamp(6.0, maxTop);
    return (
      rect: Rect.fromLTWH(left, top, pillW, _pillHeight),
      showAbove: showAbove,
    );
  }

  Future<void> _handleLikeInspected(DanmakuItem item) async {
    final callback = widget.onLikeDanmaku;
    if (callback == null || item.dmid <= 0 || !_pendingLikes.add(item.dmid)) {
      return;
    }
    try {
      await callback(item);
    } finally {
      _pendingLikes.remove(item.dmid);
    }
  }

  void _handleCopyInspected(DanmakuItem item) {
    Clipboard.setData(ClipboardData(text: item.text));
    _copiedFlashTimer?.cancel();
    setState(() => _copiedFlash = true);
    _copiedFlashTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) {
        setState(() => _copiedFlash = false);
        dismissInspection();
      }
    });
  }

  void _handleBlockInspected(DanmakuItem item) {
    final hash = item.midHash.trim();
    if (hash.isNotEmpty) {
      if (widget.onBlockSender != null) {
        widget.onBlockSender!(hash);
      } else {
        final cur = AppState.instance.danmakuSettings;
        if (!cur.blockedMidHashes.contains(hash)) {
          AppState.instance.updateDanmakuSettings(
            cur.copyWith(blockedMidHashes: [...cur.blockedMidHashes, hash]),
          );
        }
      }
      // Immediately clear all active danmaku from this sender on screen.
      for (int i = _active.length - 1; i >= 0; i--) {
        if (_active[i].item.midHash.trim() == hash) {
          _active[i].dispose();
          _active.removeAt(i);
        }
      }
    } else {
      final text = item.text.trim();
      if (text.isNotEmpty) {
        final cur = AppState.instance.danmakuSettings;
        if (!cur.blockedKeywords.contains(text)) {
          AppState.instance.updateDanmakuSettings(
            cur.copyWith(blockedKeywords: [...cur.blockedKeywords, text]),
          );
        }
        for (int i = _active.length - 1; i >= 0; i--) {
          if (_active[i].item.text.trim() == text) {
            _active[i].dispose();
            _active.removeAt(i);
          }
        }
      }
    }
    _clearInspectionRefs();
    _repaintTick.value++;
    if (mounted) setState(() {});
  }

  // ===========================================================================
  // FILTERING, LAYOUT & COLLISION ENGINE
  // ===========================================================================

  static bool _looksLikeRawAdvancedPayload(String text) {
    final trimmed = text.trim();
    if (trimmed.length < 5) return false;
    if (trimmed.startsWith('[') &&
        trimmed.endsWith(']') &&
        trimmed.contains(',')) {
      return true;
    }
    if (trimmed.startsWith('{') &&
        trimmed.endsWith('}') &&
        trimmed.contains(':')) {
      return true;
    }
    return false;
  }

  bool _isItemAllowed(
    DanmakuItem item,
    DanmakuSettings cfg, {
    required int itemIndexHint,
  }) {
    if (!cfg.enabled || item.text.trim().isEmpty) return false;

    final isTop = item.mode == 5;
    final isBottom = item.mode == 4;
    final isAdvanced =
        item.mode == 6 || item.mode == 7 || item.mode == 8 || item.mode == 9;
    final isScroll = !isTop && !isBottom && !isAdvanced;

    if (isTop && !cfg.showTop) return false;
    if (isBottom && !cfg.showBottom) return false;
    if (isScroll && !cfg.showScroll) return false;

    if (item.isSelf) return true;

    // Never paint code, BAS programs or positioning data as scrolling text.
    if (item.mode >= 8) return false;
    if (isAdvanced && cfg.blockAdvanced) {
      return false;
    }
    if (item.mode == 7 && _looksLikeRawAdvancedPayload(item.text)) {
      return false;
    }

    // Block guest danmaku (pool == 0 with empty/guest midHash).
    if (cfg.blockGuest && item.pool == 0) {
      final hash = item.midHash.trim();
      if (hash.isEmpty || hash == '0' || hash.startsWith('D')) {
        return false;
      }
    }

    // Block specific sender midHashes.
    if (_blockedMidHashSet.isNotEmpty) {
      final hash = item.midHash.trim();
      if (hash.isNotEmpty && _blockedMidHashSet.contains(hash)) {
        return false;
      }
    }

    // Real 1..10 Smart Cloud Shield (云屏蔽).
    final density = cfg.densityLevel.clamp(0, 10);
    if (density > 0) {
      if (_hasWeightMetadata) {
        if (item.weight < density) {
          return false;
        }
      } else if (density >= 2) {
        // Fallback XML without weight metadata: smoothly thin density instead of
        // hiding 100% of danmaku.
        final keepPer10 = (11 - density).clamp(1, 9);
        final bucket = (item.text.hashCode ^ itemIndexHint).abs() % 10;
        if (bucket >= keepPer10) return false;
      }
    }

    if (cfg.blockColorful && (item.color & 0xFFFFFF) != 0xFFFFFF) {
      return false;
    }

    if (_compiledKeywordRules.isNotEmpty) {
      final lowerText = item.text.toLowerCase();
      for (final rule in _compiledKeywordRules) {
        if (cfg.enableRegexBlock && rule.regex != null) {
          if (rule.regex!.hasMatch(item.text)) return false;
        } else if (lowerText.contains(rule.rawLower)) {
          return false;
        }
      }
    }

    return true;
  }

  double _resolveFontSize(DanmakuItem item, DanmakuSettings cfg) =>
      DanmakuTypography.fontSize(item.fontSize, _canvasWidth, cfg);

  /// Whenever `preventSubtitleOverlap` is ON, always reserve bottom 18% of player
  /// height so danmaku never obscures hardcoded/burned-in anime & UGC subtitles.
  double _computeBottomReserve(DanmakuSettings cfg) {
    if (cfg.preventSubtitleOverlap) {
      final pctReserve = _canvasHeight * 0.18;
      return widget.hasActiveSubtitles
          ? math.max(92.0, pctReserve)
          : math.max(54.0, pctReserve);
    }
    return 44.0;
  }

  ({double minY, double maxY}) _computeAreaBounds(
    DanmakuSettings cfg,
    double lineHeight,
  ) {
    final bottomReserve = _computeBottomReserve(cfg);
    final usable =
        math.max(lineHeight, _canvasHeight - _topPadding - bottomReserve);
    final areaFrac = cfg.displayArea.clamp(0.25, 1.0);
    final areaHeight = (usable * areaFrac).clamp(lineHeight, usable);
    return (minY: _topPadding, maxY: _topPadding + areaHeight);
  }

  // Re-use the same lane solver on resize and font changes. Simply clamping
  // every y coordinate to maxY stacks several rows on the last available row.
  void _reflowTracks(DanmakuSettings cfg) {
    final previous = _active.toList(growable: false);
    _active.clear();
    final now = _clock.positionSec;
    for (final entry in previous) {
      final y = _findTrackY(
        mode: entry.item.mode,
        lineHeight: entry.lineHeight,
        nowSec: now,
        estWidth: entry.width,
        duration: entry.durationSec,
        cfg: cfg,
        elapsed: entry.effectiveTimeSec(now) - entry.startTimeSec,
      );
      if (y == null && !entry.isPaused && !entry.item.isSelf) {
        if (identical(entry, _pendingHoverTarget)) {
          _pendingHoverTarget = null;
          _hoverIntentTimer?.cancel();
        }
        entry.dispose();
        continue;
      }
      final bounds = _computeAreaBounds(cfg, entry.lineHeight);
      entry.y =
          y ?? (entry.isBottom ? bounds.maxY - entry.lineHeight : bounds.minY);
      _active.add(entry);
    }
  }

  /// Zero-allocation width estimator used strictly BEFORE allocating TextPainters.
  double _estimateTextWidth(String text, double fontSize) {
    double sum = 0.0;
    for (int i = 0; i < text.length; i++) {
      final unit = text.codeUnitAt(i);
      sum += unit < 128 ? fontSize * 0.58 : fontSize * 1.02;
    }
    return sum + 12.0;
  }

  bool _spawn(
    DanmakuItem item,
    double nowSec, {
    required int itemIndexHint,
  }) {
    final cfg = widget.settings;
    if (!_isItemAllowed(item, cfg, itemIndexHint: itemIndexHint)) {
      return false;
    }

    final normKey = cfg.mergeDuplicate ? item.text.trim().toLowerCase() : '';
    final isTop = item.mode == 5;
    final isBottom = item.mode == 4;
    final isScroll = !isTop && !isBottom;

    // Coalesce burst duplicate texts within a 2.5s window into a ×N badge.
    if (cfg.mergeDuplicate && !item.isSelf && normKey.isNotEmpty) {
      for (int i = _active.length - 1; i >= 0; i--) {
        final existing = _active[i];
        if (!existing.isPaused &&
            !existing.item.isSelf &&
            existing.item.mode == item.mode &&
            existing.item.color == item.color &&
            existing.normalizedKey == normKey &&
            (nowSec - existing.startTimeSec).abs() <= _duplicateWindowSec) {
          existing.duplicateCount++;
          final fontSize = _resolveFontSize(existing.item, cfg);
          final built = DanmakuTypography.layout(
            item: existing.item,
            cfg: cfg,
            fontSize: fontSize,
            duplicateCount: existing.duplicateCount,
          );
          existing.replacePainters(
            newStroke: built.strokePainter,
            newFill: built.fillPainter,
            newWidth: built.fillPainter.width + 8.0,
            newHeight: built.fillPainter.height,
            newLineHeight: fontSize * 1.28,
          );
          return true;
        }
      }
    }

    if (_active.length >= _maxActiveDanmaku && !item.isSelf) {
      return false;
    }

    final fontSize = _resolveFontSize(item, cfg);
    final lineHeight = fontSize * 1.28;
    final duration = isScroll ? cfg.speed.clamp(4.0, 13.0) : 4.0;
    final estWidth = _estimateTextWidth(item.text, fontSize);

    // Find collision-free Y BEFORE allocating any TextPainter!
    final y = _findTrackY(
      mode: item.mode,
      lineHeight: lineHeight,
      nowSec: nowSec,
      estWidth: estWidth,
      duration: duration,
      cfg: cfg,
    );

    if (y == null && !item.isSelf) {
      return false;
    }

    final bounds = _computeAreaBounds(cfg, lineHeight);
    final resolvedY = y ??
        (isBottom
            ? math.max(bounds.minY, bounds.maxY - lineHeight)
            : bounds.minY);

    // Allocate TextPainters ONLY AFTER track allocation succeeded.
    final built = DanmakuTypography.layout(
      item: item,
      cfg: cfg,
      fontSize: fontSize,
      duplicateCount: 1,
    );

    _active.add(
      _ActiveDanmaku(
        item: item,
        sourceIndex: itemIndexHint,
        normalizedKey: normKey,
        y: resolvedY,
        width: built.fillPainter.width + 8.0,
        height: built.fillPainter.height,
        lineHeight: lineHeight,
        startTimeSec: nowSec,
        durationSec: duration,
        duplicateCount: 1,
        strokePainter: built.strokePainter,
        fillPainter: built.fillPainter,
      ),
    );
    return true;
  }

  // Fixed text and opposite directions need separate lanes. For comments
  // moving in the same direction, compare the gap at entry and at exit.
  double? _findTrackY({
    required int mode,
    required double lineHeight,
    required double nowSec,
    required double estWidth,
    required double duration,
    required DanmakuSettings cfg,
    double elapsed = 0,
  }) {
    final bounds = _computeAreaBounds(cfg, lineHeight);
    final bottom = mode == 4;
    final scroll = mode != 4 && mode != 5;
    final reverse = mode == 6;
    final velocity = (_canvasWidth + estWidth) / duration;
    final leading = _canvasWidth - elapsed * velocity;
    const verticalGap = 2.0;
    double y = bottom ? bounds.maxY - lineHeight : bounds.minY;
    while (y >= bounds.minY - 0.5 && y + lineHeight <= bounds.maxY + 0.5) {
      double? nextY;
      for (final a in _active) {
        if (y >= a.y + a.lineHeight || y + lineHeight <= a.y) continue;
        if (scroll && a.isScroll && reverse == a.isReverse && !a.isPaused) {
          final previousSpeed = (_canvasWidth + a.width) / a.durationSec;
          final elapsed = nowSec - a.startTimeSec;
          final tail = _canvasWidth - previousSpeed * elapsed + a.width;
          final gap = leading - tail;
          final closingSpeed = math.max(0.0, velocity - previousSpeed);
          if (gap >= 18 + closingSpeed * (a.durationSec - elapsed)) continue;
        }
        if (bottom) {
          final above = a.y - lineHeight - verticalGap;
          nextY = nextY == null ? above : math.min(nextY, above);
        } else {
          final below = a.y + a.lineHeight + verticalGap;
          nextY = nextY == null ? below : math.max(nextY, below);
        }
      }
      if (nextY == null) return y;
      y = nextY;
    }
    return null;
  }

  Widget _buildInspectionPill(BuildContext context) {
    final active = _inspected;
    Rect? pillRect = _lastPillRect;
    bool showAbove = _lastPillShowAbove;
    DanmakuItem? item = _lastPillItem;

    if (active != null) {
      final layout = _computePillLayout(active);
      pillRect = layout.rect;
      showAbove = layout.showAbove;
      item = active.item;
      _pillRect = pillRect;
      _lastPillRect = pillRect;
      _lastPillShowAbove = showAbove;
      _lastPillItem = item;
    }

    if (item == null || pillRect == null) {
      return const SizedBox.shrink();
    }

    final canLike = widget.onLikeDanmaku != null && item.dmid > 0;
    final liked = widget.likedDanmakuIds.contains(item.dmid);
    final blockLabel = item.midHash.trim().isNotEmpty ? '屏蔽发送者' : '屏蔽文本';
    final reduce = BiliMotion.reduceMotion(context);
    final isVisible = active != null;
    final scaleOrigin =
        showAbove ? Alignment.bottomCenter : Alignment.topCenter;
    final dyStart = showAbove ? 4.0 : -4.0;
    final targetItem = item;

    return Positioned(
      left: pillRect.left,
      top: pillRect.top,
      width: pillRect.width,
      child: IgnorePointer(
        ignoring: !isVisible,
        child: AnimatedBuilder(
          animation: _pillCurve,
          builder: (context, child) {
            final t = _pillCurve.value;
            if (t <= 0.001) {
              return const SizedBox.shrink();
            }
            return Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: reduce
                  ? child
                  : Transform.translate(
                      offset: Offset(0, (1.0 - t) * dyStart),
                      child: Transform.scale(
                        scale: 0.94 + 0.06 * t,
                        alignment: scaleOrigin,
                        child: child,
                      ),
                    ),
            );
          },
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: MouseRegion(
              onEnter: (_) {
                _hoveringPill = true;
                _dismissTimer?.cancel();
              },
              onExit: (_) {
                _hoveringPill = false;
                _scheduleDismiss(const Duration(milliseconds: 140));
              },
              child: Material(
                color: Colors.transparent,
                child: Container(
                  height: _pillHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xEB18191C),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white24, width: 0.9),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x88000000),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (canLike) ...[
                        _pillActionButton(
                          icon: BiliLikeVectorIcon(
                            active: liked,
                            color: liked ? BiliTheme.biliPink : Colors.white,
                            size: 13,
                          ),
                          label: liked ? '已赞' : '赞',
                          color: liked ? BiliTheme.biliPink : Colors.white,
                          onTap: () => _handleLikeInspected(targetItem),
                        ),
                        Container(
                          width: 1,
                          height: 12,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          color: Colors.white24,
                        ),
                      ],
                      _pillActionButton(
                        icon: Icon(
                          _copiedFlash
                              ? Icons.check_rounded
                              : Icons.copy_rounded,
                          size: 13,
                          color:
                              _copiedFlash ? BiliTheme.biliBlue : Colors.white,
                        ),
                        label: _copiedFlash ? '已复制' : '复制',
                        color: _copiedFlash ? BiliTheme.biliBlue : Colors.white,
                        onTap: () => _handleCopyInspected(targetItem),
                      ),
                      Container(
                        width: 1,
                        height: 12,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        color: Colors.white24,
                      ),
                      _pillActionButton(
                        icon: const Icon(
                          Icons.block_rounded,
                          size: 13,
                          color: Colors.white70,
                        ),
                        label: blockLabel,
                        color: Colors.white,
                        onTap: () => _handleBlockInspected(targetItem),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pillActionButton({
    required Widget icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return BiliPressScale(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 4),
            Text(
              label,
              style: BiliTheme.textStyle(
                color: color,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _textScale = MediaQuery.textScalerOf(context).scale(1.0);
    return AnimatedOpacity(
      opacity: widget.settings.enabled && widget.visible ? 1.0 : 0.0,
      duration: BiliMotion.resolveDuration(
        context,
        const Duration(milliseconds: 140),
      ),
      curve: BiliMotion.easeOutExpo,
      onEnd: () {
        if (!widget.settings.enabled && mounted) {
          _clearActive();
          _repaintTick.value++;
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final nextW = constraints.maxWidth > 0 ? constraints.maxWidth : 800.0;
          final nextH =
              constraints.maxHeight > 0 ? constraints.maxHeight : 450.0;
          final sizeChanged = ((nextW - _lastStyledWidth).abs() > 24.0 &&
                  widget.settings.followScreenScale) ||
              (nextH - _lastBoundsHeight).abs() > 1.0;
          _canvasWidth = nextW;
          _canvasHeight = nextH;
          if (sizeChanged && _active.isNotEmpty) {
            _scheduleResizeUpdate();
          }

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: Size(_canvasWidth, _canvasHeight),
                      painter: _DanmakuPainter(
                        items: _active,
                        clock: _clock,
                        repaintTick: _repaintTick,
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.interactive &&
                  widget.settings.enabled &&
                  (_inspected != null || _lastPillItem != null))
                _buildInspectionPill(context),
            ],
          );
        },
      ),
    );
  }
}

class _DanmakuPainter extends CustomPainter {
  final List<_ActiveDanmaku> items;
  final _DanmakuClock clock;

  _DanmakuPainter({
    required this.items,
    required this.clock,
    required Listenable repaintTick,
  }) : super(repaint: repaintTick);

  static final Paint _selfFillPaint = Paint()
    ..style = PaintingStyle.fill
    ..color = const Color(0x2200AEEC);

  static final Paint _selfBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = const Color(0xFF00AEEC);

  static final Paint _inspectHaloPaint = Paint()
    ..style = PaintingStyle.fill
    ..color = const Color(0x3600AEEC);

  static final Paint _inspectUnderlinePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0
    ..strokeCap = StrokeCap.round
    ..color = const Color(0xFF00AEEC);

  @override
  void paint(Canvas canvas, Size size) {
    if (items.isEmpty) return;
    final currentSec = clock.positionSec;

    // CustomPaint can draw past its own box. Keep entering and exiting
    // glyphs out of adjacent panels even when the parent Stack has no clip.
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final d in items) {
      final refSec = d.effectiveTimeSec(currentSec);
      final elapsed = refSec - d.startTimeSec;
      if (elapsed < -0.05 || elapsed > d.durationSec) continue;

      final x = d.currentX(size.width, currentSec);
      final y = d.y;

      if (y < 0 || y + d.height > size.height) continue;

      final offset = Offset(x, y);

      if (d.isPaused) {
        final halo = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            x - 6,
            y - 3,
            d.fillPainter.width + 12,
            d.height + 6,
          ),
          const Radius.circular(6),
        );
        canvas.drawRRect(halo, _inspectHaloPaint);
        canvas.drawLine(
          Offset(x - 2, y + d.height + 2.5),
          Offset(x + d.fillPainter.width + 2, y + d.height + 2.5),
          _inspectUnderlinePaint,
        );
      } else if (d.item.isSelf) {
        final rrect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            x - 5,
            y - 2,
            d.fillPainter.width + 10,
            d.height + 4,
          ),
          const Radius.circular(6),
        );
        canvas.drawRRect(rrect, _selfFillPaint);
        canvas.drawRRect(rrect, _selfBorderPaint);
      }

      d.strokePainter?.paint(canvas, offset);
      d.fillPainter.paint(canvas, offset);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DanmakuPainter oldDelegate) =>
      oldDelegate.items != items || oldDelegate.clock != clock;
}
