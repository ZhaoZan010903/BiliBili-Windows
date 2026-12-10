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
  final String normalizedKey;
  double y;
  double width;
  double height;
  double fontSize;
  double lineHeight;
  double startTimeSec;
  double durationSec;
  int duplicateCount;
  int strokeStyle;
  TextPainter? strokePainter;
  TextPainter fillPainter;

  // Single-item hover/click inspection pause state
  bool isPaused = false;
  double pausedAtSec = 0.0;

  _ActiveDanmaku({
    required this.item,
    required this.normalizedKey,
    required this.y,
    required this.width,
    required this.height,
    required this.fontSize,
    required this.lineHeight,
    required this.startTimeSec,
    required this.durationSec,
    required this.duplicateCount,
    required this.strokeStyle,
    required this.strokePainter,
    required this.fillPainter,
  });

  bool get isTop => item.mode == 5;
  bool get isBottom => item.mode == 4;
  bool get isScroll => !isTop && !isBottom;

  double effectiveTimeSec(double clockSec) => isPaused ? pausedAtSec : clockSec;

  double currentX(double canvasWidth, double clockSec) {
    if (isTop || isBottom) {
      return (canvasWidth - fillPainter.width) / 2.0;
    }
    final elapsed = effectiveTimeSec(clockSec) - startTimeSec;
    final progress = durationSec > 0 ? (elapsed / durationSec).clamp(0.0, 1.0) : 0.0;
    return canvasWidth - progress * (canvasWidth + width);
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
    required double newFontSize,
    required double newLineHeight,
    required int newStrokeStyle,
  }) {
    strokePainter?.dispose();
    fillPainter.dispose();
    strokePainter = newStroke;
    fillPainter = newFill;
    width = newWidth;
    height = newHeight;
    fontSize = newFontSize;
    lineHeight = newLineHeight;
    strokeStyle = newStrokeStyle;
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
  final Set<String> _likedKeys = {};

  bool get isInspecting => _inspected != null;

  bool get _shouldTick =>
      mounted &&
      widget.playingNotifier.value &&
      widget.settings.enabled &&
      widget.visible;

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
    widget.positionNotifier.addListener(_onPositionChangedWhilePaused);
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
      oldWidget.positionNotifier.removeListener(_onPositionChangedWhilePaused);
      widget.positionNotifier.addListener(_onPositionChangedWhilePaused);
    }

    final mediaKeyChanged = widget.mediaKey != oldWidget.mediaKey;
    final clearedWithoutKey = widget.mediaKey == null &&
        oldWidget.mediaKey == null &&
        widget.danmakus.isEmpty &&
        oldWidget.danmakus.isNotEmpty;

    if (mediaKeyChanged || clearedWithoutKey) {
      if (mediaKeyChanged) {
        _likedKeys.clear();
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
      _updateCursorPreservingActive(nowSec);
      _repaintTick.value++;
    }

    final oldS = oldWidget.settings;
    final newS = widget.settings;

    if (oldS != newS) {
      _rebuildFilterCaches(newS);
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
        if (!_isItemAllowed(_active[i].item, newS, itemIndexHint: i)) {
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
          oldS.boldFont != newS.boldFont;

      if (styleChanged && _active.isNotEmpty) {
        _rebuildActivePainters(newS);
        changed = true;
      }

      // 4. Clamp active Y positions inside updated area/subtitle bounds.
      final boundsChanged = oldS.displayArea != newS.displayArea ||
          oldS.preventSubtitleOverlap != newS.preventSubtitleOverlap ||
          oldWidget.hasActiveSubtitles != widget.hasActiveSubtitles ||
          oldS.fontSizeScale != newS.fontSizeScale ||
          oldS.followScreenScale != newS.followScreenScale;
      if (boundsChanged && _active.isNotEmpty) {
        _clampActiveToArea(newS);
        changed = true;
      }

      if (changed) {
        _repaintTick.value++;
      }
    }

    if (oldWidget.visible != widget.visible ||
        oldWidget.settings.enabled != widget.settings.enabled) {
      _syncTickerState();
    }
  }

  @override
  void dispose() {
    _hoverIntentTimer?.cancel();
    _dismissTimer?.cancel();
    _copiedFlashTimer?.cancel();
    widget.controller?.removeListener(_onInstantDanmaku);
    widget.playingNotifier.removeListener(_onPlayingChanged);
    widget.positionNotifier.removeListener(_onPositionChangedWhilePaused);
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
      final built = _buildPainters(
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
        newFontSize: fontSize,
        newLineHeight: lineHeight,
        newStrokeStyle: cfg.strokeStyle,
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
      if ((_canvasHeight - _lastBoundsHeight).abs() > 16.0) {
        _lastBoundsHeight = _canvasHeight;
        _clampActiveToArea(cfg);
        changed = true;
      }
      if (changed) {
        _repaintTick.value++;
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

  void _onPositionChangedWhilePaused() {
    if (widget.isLive || _ticker.isActive || !widget.settings.enabled) return;
    final rawSec = widget.positionNotifier.value.inMilliseconds / 1000.0;
    if ((rawSec - _lastRawPosSec).abs() > 1.5 ||
        rawSec < _lastRawPosSec - 0.15) {
      _lastRawPosSec = rawSec;
      _clock.positionSec = rawSec;
      _seekCursor(rawSec);
      _repaintTick.value++;
    }
  }

  void _clearInspectionRefs() {
    _hoverIntentTimer?.cancel();
    _dismissTimer?.cancel();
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
    for (final item in added) {
      if (_spawn(item, nowSec, itemIndexHint: 0) && item.isSelf) {
        _recordInstantSelf(item);
      }
    }
    _repaintTick.value++;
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
      if (dt < 0.0 || dt > 0.1) {
        dt = 0.016;
      }
    }
    _lastTickElapsed = elapsed;

    if (widget.isLive) {
      _clock.positionSec += dt;
    } else {
      final rawPosSec = widget.positionNotifier.value.inMilliseconds / 1000.0;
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

    // Expire and cleanly dispose finished TextPainters (never expire paused/inspected item).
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
      }
    }

    // Repaint ONLY CustomPainter — zero widget-tree setState rebuilds.
    if (_active.isNotEmpty || spawnedThisFrame > 0) {
      _repaintTick.value++;
    }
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

  String _likeKeyFor(DanmakuItem item) =>
      item.dmid > 0 ? 'id:${item.dmid}' : 't:${item.timeSec}:${item.text}';

  Future<void> _handleLikeInspected(DanmakuItem item) async {
    final key = _likeKeyFor(item);
    final alreadyLiked = _likedKeys.contains(key);
    setState(() => _likedKeys.add(key));
    try {
      await widget.onLikeDanmaku?.call(item);
    } catch (_) {
      if (!alreadyLiked && mounted) {
        setState(() => _likedKeys.remove(key));
      }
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
    if (!cfg.enabled) return false;

    final isTop = item.mode == 5;
    final isBottom = item.mode == 4;
    final isAdvanced =
        item.mode == 6 || item.mode == 7 || item.mode == 8 || item.mode == 9;
    final isScroll = !isTop && !isBottom && !isAdvanced;

    if (isTop && !cfg.showTop) return false;
    if (isBottom && !cfg.showBottom) return false;
    if (isScroll && !cfg.showScroll) return false;

    if (item.isSelf) return true;

    // Shield advanced/code/BAS modes and raw JSON positioning strings.
    if (item.mode >= 7 && _looksLikeRawAdvancedPayload(item.text)) {
      return false;
    }
    if (isAdvanced && cfg.blockAdvanced) {
      return false;
    }
    if (_looksLikeRawAdvancedPayload(item.text)) {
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

  double _resolveFontSize(DanmakuItem item, DanmakuSettings cfg) {
    final screenScale = cfg.followScreenScale
        ? (_canvasWidth / 960.0).clamp(0.75, 1.35)
        : 1.0;
    final base = item.fontSize.clamp(14.0, 36.0) * 0.76 * screenScale;
    return (base * cfg.fontSizeScale).clamp(11.0, 48.0);
  }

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

  void _clampActiveToArea(DanmakuSettings cfg) {
    for (final a in _active) {
      final bounds = _computeAreaBounds(cfg, a.lineHeight);
      final maxTop = math.max(bounds.minY, bounds.maxY - a.lineHeight);
      a.y = a.y.clamp(bounds.minY, maxTop);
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

  ({TextPainter? strokePainter, TextPainter fillPainter}) _buildPainters({
    required DanmakuItem item,
    required DanmakuSettings cfg,
    required double fontSize,
    required int duplicateCount,
  }) {
    final opacity = cfg.opacity.clamp(0.15, 1.0);
    final weight = cfg.boldFont ? FontWeight.w700 : FontWeight.w500;
    final baseColor = Color(item.color).withValues(alpha: opacity);
    final badgeText = duplicateCount > 1 ? ' ×$duplicateCount' : null;
    final badgeSize = fontSize * 0.80;

    TextPainter? strokePainter;
    if (cfg.strokeStyle == 0 || cfg.strokeStyle == 2) {
      final strokeWidth = cfg.strokeStyle == 2
          ? (fontSize * 0.145).clamp(2.4, 3.8)
          : (fontSize * 0.125).clamp(2.0, 3.4);
      final strokeColor = Colors.black.withValues(
        alpha: opacity * (cfg.strokeStyle == 2 ? 0.90 : 0.84),
      );
      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = strokeColor;

      strokePainter = TextPainter(
        text: TextSpan(
          text: item.text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: weight,
            height: 1.15,
            fontFamily: BiliTheme.fontFamily,
            fontFamilyFallback: BiliTheme.fontFallback,
            leadingDistribution: TextLeadingDistribution.even,
            foreground: strokePaint,
          ),
          children: badgeText != null
              ? [
                  TextSpan(
                    text: badgeText,
                    style: TextStyle(
                      fontSize: badgeSize,
                      fontWeight: FontWeight.w700,
                      fontFamily: BiliTheme.fontFamily,
                      fontFamilyFallback: BiliTheme.fontFallback,
                      leadingDistribution: TextLeadingDistribution.even,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      foreground: strokePaint,
                    ),
                  ),
                ]
              : null,
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    }

    final List<Shadow>? shadows = switch (cfg.strokeStyle) {
      1 => [
          Shadow(
            color: Colors.black.withValues(alpha: opacity * 0.88),
            offset: const Offset(1.2, 1.4),
            blurRadius: 2.6,
          ),
          Shadow(
            color: Colors.black.withValues(alpha: opacity * 0.55),
            offset: const Offset(0.0, 0.6),
            blurRadius: 1.0,
          ),
        ],
      2 => [
          Shadow(
            color: Colors.black.withValues(alpha: opacity * 0.80),
            offset: const Offset(1.6, 1.6),
            blurRadius: 1.2,
          ),
        ],
      _ => null,
    };

    final fillPainter = TextPainter(
      text: TextSpan(
        text: item.text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: weight,
          height: 1.15,
          fontFamily: BiliTheme.fontFamily,
          fontFamilyFallback: BiliTheme.fontFallback,
          leadingDistribution: TextLeadingDistribution.even,
          color: baseColor,
          shadows: shadows,
        ),
        children: badgeText != null
            ? [
                TextSpan(
                  text: badgeText,
                  style: TextStyle(
                    fontSize: badgeSize,
                    fontWeight: FontWeight.w700,
                    fontFamily: BiliTheme.fontFamily,
                    fontFamilyFallback: BiliTheme.fontFallback,
                    leadingDistribution: TextLeadingDistribution.even,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: baseColor,
                    shadows: shadows,
                  ),
                ),
              ]
            : null,
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    return (strokePainter: strokePainter, fillPainter: fillPainter);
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

    final normKey = item.text.trim().toLowerCase();
    final isTop = item.mode == 5;
    final isBottom = item.mode == 4;
    final isScroll = !isTop && !isBottom;

    // Coalesce burst duplicate texts within a 2.5s window into a ×N badge.
    if (cfg.mergeDuplicate && !item.isSelf && normKey.isNotEmpty) {
      for (int i = _active.length - 1; i >= 0; i--) {
        final existing = _active[i];
        if (!existing.isPaused &&
            existing.normalizedKey == normKey &&
            (nowSec - existing.startTimeSec).abs() <= _duplicateWindowSec) {
          existing.duplicateCount++;
          final fontSize = _resolveFontSize(existing.item, cfg);
          final built = _buildPainters(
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
            newFontSize: fontSize,
            newLineHeight: fontSize * 1.28,
            newStrokeStyle: cfg.strokeStyle,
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
      isScroll: isScroll,
      isTop: isTop,
      isBottom: isBottom,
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
    final built = _buildPainters(
      item: item,
      cfg: cfg,
      fontSize: fontSize,
      duplicateCount: 1,
    );

    _active.add(
      _ActiveDanmaku(
        item: item,
        normalizedKey: normKey,
        y: resolvedY,
        width: built.fillPainter.width + 8.0,
        height: built.fillPainter.height,
        fontSize: fontSize,
        lineHeight: lineHeight,
        startTimeSec: nowSec,
        durationSec: duration,
        duplicateCount: 1,
        strokeStyle: cfg.strokeStyle,
        strokePainter: built.strokePainter,
        fillPainter: built.fillPainter,
      ),
    );
    return true;
  }

  /// Pixel-accurate vertical & horizontal collision-free Y solver.
  /// Both top/scroll and bottom danmaku are strictly clamped within [displayArea].
  double? _findTrackY({
    required bool isScroll,
    required bool isTop,
    required bool isBottom,
    required double lineHeight,
    required double nowSec,
    required double estWidth,
    required double duration,
    required DanmakuSettings cfg,
  }) {
    final bounds = _computeAreaBounds(cfg, lineHeight);
    const double verticalGap = 2.0;

    if (isBottom) {
      double y = bounds.maxY - lineHeight;
      while (y >= bounds.minY - 0.5) {
        double? blockerTop;
        for (final a in _active) {
          if (!a.isBottom) continue;
          if (y < a.y + a.lineHeight && y + lineHeight > a.y) {
            final next = a.y - lineHeight - verticalGap;
            if (blockerTop == null || next < blockerTop) {
              blockerTop = next;
            }
          }
        }
        if (blockerTop == null) {
          return y.clamp(
            bounds.minY,
            math.max(bounds.minY, bounds.maxY - lineHeight),
          );
        }
        y = math.min(y - 4.0, blockerTop);
      }
      return null;
    }

    // Top or Scroll scan downward from minY to maxY.
    double y = bounds.minY;
    final vNew = (_canvasWidth + estWidth) / duration;

    while (y + lineHeight <= bounds.maxY + 0.5) {
      double? blockerBottom;
      for (final a in _active) {
        if (isTop && !a.isTop) continue;
        if (isScroll && !a.isScroll) continue;

        // Exact pixel-band vertical overlap check.
        if (y >= a.y + a.lineHeight || y + lineHeight <= a.y) continue;

        bool collides = false;
        if (isTop || a.isPaused) {
          collides = true;
        } else {
          final aElapsed = nowSec - a.startTimeSec;
          final aProgress = (aElapsed / a.durationSec).clamp(0.0, 1.0);
          final aLeft = _canvasWidth - aProgress * (_canvasWidth + a.width);
          final aRight = aLeft + a.width;

          // Tail clearance check: previous danmaku must clear right edge + 20px.
          if (aRight > _canvasWidth - 20.0) {
            collides = true;
          } else {
            // Tail-catchup physics: ensure faster new danmaku won't catch
            // slower previous danmaku before previous exits the left edge.
            final vPrev = (_canvasWidth + a.width) / a.durationSec;
            if (vNew > vPrev) {
              final remainPrev = math.max(0.0, a.durationSec - aElapsed);
              final gap = (_canvasWidth - aRight) - 18.0;
              if (gap <= 0 || (gap / (vNew - vPrev)) < remainPrev) {
                collides = true;
              }
            }
          }
        }

        if (collides) {
          final next = a.y + a.lineHeight + verticalGap;
          if (blockerBottom == null || next > blockerBottom) {
            blockerBottom = next;
          }
        }
      }

      if (blockerBottom == null) {
        return y;
      }
      y = math.max(y + 4.0, blockerBottom);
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

    final liked = _likedKeys.contains(_likeKeyFor(item));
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
      child: IgnorePointer(
        ignoring: !isVisible,
        child: AnimatedBuilder(
          animation: _pillCurve,
          builder: (context, child) {
            final t = _pillCurve.value;
            if (t <= 0.001 && !isVisible) {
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
                    _pillActionButton(
                      icon: Icon(
                        _copiedFlash ? Icons.check_rounded : Icons.copy_rounded,
                        size: 13,
                        color: _copiedFlash ? BiliTheme.biliBlue : Colors.white,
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
                fontSize: 11.5,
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
      opacity: widget.settings.enabled ? 1.0 : 0.0,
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
          final sizeChanged = (nextW - _canvasWidth).abs() > 16.0 ||
              (nextH - _canvasHeight).abs() > 16.0;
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

      final stroke = d.strokePainter;
      if (stroke != null) {
        if (d.strokeStyle == 2) {
          stroke.paint(canvas, offset.translate(1.2, 1.2));
        }
        stroke.paint(canvas, offset);
      }
      d.fillPainter.paint(canvas, offset);
    }
  }

  @override
  bool shouldRepaint(covariant _DanmakuPainter oldDelegate) =>
      oldDelegate.items != items || oldDelegate.clock != clock;
}
