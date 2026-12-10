import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../core/api/video_api.dart';
import '../core/theme/bili_motion.dart';
import '../core/theme/bili_theme.dart';
import '../core/utils/bili_image.dart';
import '../core/utils/format_utils.dart';
import '../models/video_models.dart';
import 'bili_badges.dart';
import 'bili_icons.dart';

/// Official Bilibili PC Desktop 16:9 borderless video card:
/// - Crisp 6px cover radius, 1.04 hover zoom (180ms easeOutExpo), 320ms sprite-scrub preview.
/// - Authentic Bilibili vector play/danmaku/watch-later icons with popOut checkmark morph.
/// - Crisp 14px/20px title & 12px UP row with smooth desktop link hover & press compression.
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
  static const int _maxShotCacheEntries = 12;
  static final LinkedHashMap<String, VideoShotData> _shotCache =
      LinkedHashMap();

  bool _hovered = false;
  bool _coverHovered = false;
  bool _upHovered = false;
  bool _watchLaterFocused = false;
  bool _addedWatchLater = false;
  bool _addingWatchLater = false;

  final FocusNode _watchLaterFocus = FocusNode();

  // Delayed sprite-scrub preview state (zero full-widget setState during mouse scrubbing)
  Timer? _previewTimer;
  Timer? _sheetCleanupTimer;
  int _previewSession = 0;
  bool _scrubActive = false;
  VideoShotData? _shotData;
  final LinkedHashMap<String, ui.Image> _decodedSheets = LinkedHashMap();
  final Set<String> _loadingSheetUrls = {};
  final ValueNotifier<double> _scrubFraction = ValueNotifier<double>(0.0);
  final ValueNotifier<int> _sheetVersion = ValueNotifier<int>(0);
  late final Listenable _previewListenable;

  @override
  void initState() {
    super.initState();
    _previewListenable = Listenable.merge([_scrubFraction, _sheetVersion]);
    _watchLaterFocus.addListener(_onWatchLaterFocusChanged);
  }

  void _onWatchLaterFocusChanged() {
    final focused = _watchLaterFocus.hasFocus;
    if (_watchLaterFocused != focused && mounted) {
      setState(() => _watchLaterFocused = focused);
    }
  }

  @override
  void didUpdateWidget(covariant VideoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.video.bvid != widget.video.bvid ||
        oldWidget.video.cid != widget.video.cid) {
      _stopSpritePreview(notify: false);
      _addedWatchLater = false;
      _addingWatchLater = false;
    }
  }

  @override
  void dispose() {
    _watchLaterFocus.removeListener(_onWatchLaterFocusChanged);
    _watchLaterFocus.dispose();
    _stopSpritePreview(notify: false);
    _scrubFraction.dispose();
    _sheetVersion.dispose();
    super.dispose();
  }

  static void _deferDisposeImage(ui.Image img) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      img.dispose();
    });
  }

  void _clearDecodedSheetsDeferred() {
    if (_decodedSheets.isNotEmpty) {
      final toDispose = _decodedSheets.values.toList(growable: false);
      _decodedSheets.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final img in toDispose) {
          img.dispose();
        }
      });
    }
    _shotData = null;
  }

  String get _shotCacheKey => '${widget.video.bvid}_${widget.video.cid}';

  double _effectiveTotalSeconds(VideoShotData shot) {
    if (widget.video.duration > 0) return widget.video.duration.toDouble();
    if (shot.index.isNotEmpty && shot.index.last > 0) {
      return shot.index.last.toDouble();
    }
    return 100.0;
  }

  void _onCoverEnter(bool reduceMotion, double localDx, double width) {
    _coverHovered = true;
    _sheetCleanupTimer?.cancel();
    _sheetCleanupTimer = null;
    if (width > 0) {
      _scrubFraction.value = (localDx / width).clamp(0.0, 1.0);
    }
    final video = widget.video;
    if (reduceMotion || video.bvid.isEmpty || video.cid <= 0) return;

    _previewTimer?.cancel();
    final session = ++_previewSession;
    _previewTimer = Timer(const Duration(milliseconds: 320), () {
      _activateSpritePreview(session);
    });
  }

  void _onCoverHover(double localDx, double width) {
    if (width <= 0) return;
    final frac = (localDx / width).clamp(0.0, 1.0);
    _scrubFraction.value = frac;

    final shot = _shotData;
    if (shot != null && _scrubActive) {
      final total = _effectiveTotalSeconds(shot);
      final frame = shot.resolveFrame(frac * total, total);
      if (frame != null &&
          !_decodedSheets.containsKey(frame.imageUrl) &&
          !_loadingSheetUrls.contains(frame.imageUrl)) {
        _loadSheetImage(frame.imageUrl, _previewSession);
      }
    }
  }

  Future<void> _activateSpritePreview(int session) async {
    if (!mounted || !_coverHovered || session != _previewSession) return;
    if (BiliMotion.reduceMotion(context)) return;

    final key = _shotCacheKey;
    VideoShotData? shot;
    if (_shotCache.containsKey(key)) {
      shot = _shotCache.remove(key);
      if (shot != null) {
        _shotCache[key] = shot;
      }
    } else {
      shot = await VideoApi.fetchVideoShot(
        bvid: widget.video.bvid,
        cid: widget.video.cid,
      );
      if (shot != null && shot.isValid) {
        _shotCache.remove(key);
        _shotCache[key] = shot;
        while (_shotCache.length > _maxShotCacheEntries) {
          _shotCache.remove(_shotCache.keys.first);
        }
      }
    }

    if (!mounted || !_coverHovered || session != _previewSession) return;
    if (shot == null || !shot.isValid) return;

    _shotData = shot;
    final total = _effectiveTotalSeconds(shot);
    final frame = shot.resolveFrame(_scrubFraction.value * total, total);
    if (frame == null) return;

    if (_decodedSheets.containsKey(frame.imageUrl)) {
      if (!_scrubActive) setState(() => _scrubActive = true);
    } else {
      await _loadSheetImage(frame.imageUrl, session);
    }
  }

  Future<void> _loadSheetImage(String url, int session) async {
    if (url.isEmpty || !_loadingSheetUrls.add(url)) return;
    try {
      final bytes = await BiliImageLoader.instance.load(
        url,
        type: BiliThumbType.original,
      );
      if (bytes == null ||
          bytes.isEmpty ||
          !mounted ||
          !_coverHovered ||
          session != _previewSession) {
        return;
      }

      ui.Codec? codec;
      ui.Image? image;
      try {
        codec = await ui.instantiateImageCodec(bytes);
        final frameInfo = await codec.getNextFrame();
        image = frameInfo.image;
      } catch (_) {
        image?.dispose();
        image = null;
      } finally {
        codec?.dispose();
      }

      if (image == null) return;
      if (!mounted || !_coverHovered || session != _previewSession) {
        image.dispose();
        return;
      }

      final old = _decodedSheets.remove(url);
      if (old != null) _deferDisposeImage(old);
      _decodedSheets[url] = image;
      while (_decodedSheets.length > 3) {
        final oldestUrl = _decodedSheets.keys.first;
        final evicted = _decodedSheets.remove(oldestUrl);
        if (evicted != null) _deferDisposeImage(evicted);
      }
      _sheetVersion.value++;
      if (!_scrubActive && mounted) {
        setState(() => _scrubActive = true);
      }
    } finally {
      _loadingSheetUrls.remove(url);
    }
  }

  void _stopSpritePreview({required bool notify}) {
    _previewTimer?.cancel();
    _previewTimer = null;
    _previewSession++;
    _coverHovered = false;
    _loadingSheetUrls.clear();
    if (!notify) {
      _sheetCleanupTimer?.cancel();
      _sheetCleanupTimer = null;
      _scrubActive = false;
      _clearDecodedSheetsDeferred();
      return;
    }
    if (_scrubActive && mounted) {
      _sheetCleanupTimer?.cancel();
      setState(() => _scrubActive = false);
      // Keep decoded frames alive while the 140ms fade-out completes, then defer-dispose.
      _sheetCleanupTimer = Timer(const Duration(milliseconds: 175), () {
        _sheetCleanupTimer = null;
        if (!_coverHovered && !_scrubActive) {
          _clearDecodedSheetsDeferred();
        }
      });
    } else if (_sheetCleanupTimer == null) {
      _scrubActive = false;
      _clearDecodedSheetsDeferred();
    }
  }

  Future<void> _addWatchLater() async {
    if (_addingWatchLater) return;
    final targetBvid = widget.video.bvid;
    if (_addedWatchLater) {
      BiliToast.show(context, '已加入稍后再看');
      return;
    }
    _addingWatchLater = true;
    try {
      await VideoApi.addWatchLater(bvid: targetBvid);
      if (!mounted || widget.video.bvid != targetBvid) return;
      setState(() => _addedWatchLater = true);
      BiliToast.show(context, '已加入稍后再看');
    } catch (e) {
      if (!mounted || widget.video.bvid != targetBvid) return;
      BiliToast.show(
        context,
        '添加失败：${FormatUtils.friendlyError(e)}',
        isError: true,
      );
    } finally {
      if (widget.video.bvid == targetBvid) {
        _addingWatchLater = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark ? BiliTheme.darkTextMuted : BiliTheme.lightTextMuted;
    final linkHoverColor = BiliTheme.linkColorFor(theme.brightness);
    final video = widget.video;
    final reduce = BiliMotion.reduceMotion(context);
    final hoverDuration = BiliMotion.resolveDuration(context, BiliMotion.hover);
    final coverZoomDuration = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 180),
    );
    final spriteFadeDuration = BiliMotion.resolveDuration(
      context,
      const Duration(milliseconds: 140),
    );
    final ownerName = FormatUtils.safeText(video.ownerName, '');
    final pubText =
        video.pubdate > 0 ? FormatUtils.formatTimestamp(video.pubdate) : '';
    final showWatchLater = _hovered || _watchLaterFocused;

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) {
          _stopSpritePreview(notify: true);
          if (_hovered) setState(() => _hovered = false);
        },
        child: BiliPressScale(
          pressedScale: 0.985,
          semanticLabel: FormatUtils.safeText(video.title, ''),
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(BiliTheme.rSm),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: LayoutBuilder(
                    builder: (context, coverConstraints) {
                      return MouseRegion(
                        onEnter: (e) => _onCoverEnter(
                          reduce,
                          e.localPosition.dx,
                          coverConstraints.maxWidth,
                        ),
                        onHover: (e) => _onCoverHover(
                          e.localPosition.dx,
                          coverConstraints.maxWidth,
                        ),
                        onExit: (_) => _stopSpritePreview(notify: true),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AnimatedScale(
                              scale: (_hovered && !reduce) ? 1.04 : 1.0,
                              duration: coverZoomDuration,
                              curve: BiliMotion.easeOutExpo,
                              child: BiliImage(
                                url: video.cover,
                                fit: BoxFit.cover,
                                thumbType: BiliThumbType.cover,
                              ),
                            ),
                            // Delayed hover sprite-scrubbing layer (smooth 140ms crossfade)
                            Positioned.fill(
                              child: AnimatedSwitcher(
                                duration: spriteFadeDuration,
                                switchInCurve: BiliMotion.easeOutExpo,
                                switchOutCurve: BiliMotion.easeOutExit,
                                child: (_scrubActive && _shotData != null)
                                    ? RepaintBoundary(
                                        key: ValueKey('sprite_${video.bvid}'),
                                        child: AnimatedBuilder(
                                          animation: _previewListenable,
                                          builder: (context, _) {
                                            final shot = _shotData;
                                            if (shot == null) {
                                              return const SizedBox.shrink();
                                            }
                                            final frac = _scrubFraction.value;
                                            final total =
                                                _effectiveTotalSeconds(shot);
                                            final currentSec = frac * total;
                                            final frame = shot.resolveFrame(
                                              currentSec,
                                              total,
                                            );
                                            final img = frame != null
                                                ? (_decodedSheets[
                                                        frame.imageUrl] ??
                                                    (_decodedSheets.isNotEmpty
                                                        ? _decodedSheets
                                                            .values.last
                                                        : null))
                                                : null;

                                            return Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                if (img != null &&
                                                    frame != null)
                                                  CustomPaint(
                                                    painter:
                                                        _VideoSpriteTilePainter(
                                                      image: img,
                                                      shot: shot,
                                                      col: frame.col,
                                                      row: frame.row,
                                                    ),
                                                  ),
                                                // Subtle top scrub bar (2.5px pink progress)
                                                Positioned(
                                                  left: 0,
                                                  right: 0,
                                                  top: 0,
                                                  child: Container(
                                                    height: 2.5,
                                                    color: Colors.black
                                                        .withValues(
                                                      alpha: 0.45,
                                                    ),
                                                    alignment:
                                                        Alignment.centerLeft,
                                                    child:
                                                        FractionallySizedBox(
                                                      widthFactor:
                                                          frac.clamp(0.0, 1.0),
                                                      child: Container(
                                                        color:
                                                            BiliTheme.biliPink,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                // Hover timecode pill
                                                Positioned(
                                                  right: 6,
                                                  bottom: 6,
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 5,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(
                                                        alpha: 0.72,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        BiliTheme.rXs,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      video.duration > 0
                                                          ? '${FormatUtils.formatDuration(currentSec.round())} / ${FormatUtils.formatDuration(video.duration)}'
                                                          : FormatUtils
                                                              .formatDuration(
                                                              currentSec
                                                                  .round(),
                                                            ),
                                                      style:
                                                          BiliTheme.textStyle(
                                                        color: Colors.white,
                                                        fontSize: 11,
                                                        height: 1.15,
                                                        fontFeatures: const [
                                                          FontFeature
                                                              .tabularFigures(),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            );
                                          },
                                        ),
                                      )
                                    : const SizedBox.shrink(
                                        key: ValueKey('sprite_idle'),
                                      ),
                              ),
                            ),
                            // Crisp padding-based bottom scrim (never clips at large fontScale)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: IgnorePointer(
                                child: AnimatedOpacity(
                                  opacity: _scrubActive ? 0.0 : 1.0,
                                  duration: spriteFadeDuration,
                                  curve: BiliMotion.easeOutExpo,
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(
                                        8,
                                        14,
                                        8,
                                        6,
                                      ),
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Colors.transparent,
                                            Color(0x99000000),
                                          ],
                                        ),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.center,
                                              children: [
                                                if (video.viewCount > 0) ...[
                                                  const BiliPlayCountIcon(
                                                    color: Colors.white,
                                                    size: 14,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Flexible(
                                                    child: Text(
                                                      FormatUtils.formatCount(
                                                        video.viewCount,
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style:
                                                          BiliTheme.textStyle(
                                                        color: Colors.white,
                                                        fontSize: 12,
                                                        height: 1.15,
                                                        fontFeatures: const [
                                                          FontFeature
                                                              .tabularFigures(),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                ],
                                                if (video.danmakuCount > 0) ...[
                                                  const BiliDanmakuCountIcon(
                                                    color: Colors.white,
                                                    size: 14,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Flexible(
                                                    child: Text(
                                                      FormatUtils.formatCount(
                                                        video.danmakuCount,
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style:
                                                          BiliTheme.textStyle(
                                                        color: Colors.white,
                                                        fontSize: 12,
                                                        height: 1.15,
                                                        fontFeatures: const [
                                                          FontFeature
                                                              .tabularFigures(),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          if (video.duration > 0) ...[
                                            const SizedBox(width: 6),
                                            Text(
                                              FormatUtils.formatDuration(
                                                video.duration,
                                              ),
                                              style: BiliTheme.textStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                height: 1.15,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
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
                                  ignoring: !showWatchLater,
                                  child: AnimatedOpacity(
                                    opacity: showWatchLater ? 1.0 : 0.0,
                                    duration: hoverDuration,
                                    curve: BiliMotion.easeOutExpo,
                                    child: AnimatedScale(
                                      alignment: Alignment.topRight,
                                      scale: (showWatchLater || reduce)
                                          ? 1.0
                                          : 0.92,
                                      duration: hoverDuration,
                                      curve: BiliMotion.easeOutExpo,
                                      child: BiliTooltip(
                                        message: _addedWatchLater
                                            ? '已加入稍后再看'
                                            : '稍后再看',
                                        child: BiliPressScale(
                                          focusNode: _watchLaterFocus,
                                          semanticLabel: _addedWatchLater
                                              ? '已加入稍后再看'
                                              : '稍后再看',
                                          onTap: _addWatchLater,
                                          child: AnimatedContainer(
                                            duration: hoverDuration,
                                            curve: BiliMotion.easeOutExpo,
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: _addedWatchLater
                                                  ? BiliTheme.biliPink
                                                      .withValues(alpha: 0.92)
                                                  : Colors.black
                                                      .withValues(alpha: 0.72),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                BiliTheme.rSm,
                                              ),
                                            ),
                                            child: AnimatedSwitcher(
                                              duration: hoverDuration,
                                              switchInCurve: BiliMotion.popOut,
                                              switchOutCurve:
                                                  BiliMotion.easeOutExit,
                                              transitionBuilder: (child, anim) {
                                                if (reduce) {
                                                  return FadeTransition(
                                                    opacity: anim,
                                                    child: child,
                                                  );
                                                }
                                                return FadeTransition(
                                                  opacity: anim,
                                                  child: ScaleTransition(
                                                    scale: Tween<double>(
                                                      begin: 0.84,
                                                      end: 1.0,
                                                    ).animate(anim),
                                                    child: child,
                                                  ),
                                                );
                                              },
                                              child: BiliWatchLaterIcon(
                                                key: ValueKey(
                                                  _addedWatchLater,
                                                ),
                                                color: Colors.white,
                                                size: 16,
                                                added: _addedWatchLater,
                                              ),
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
                                      : (video.progress / video.duration)
                                          .clamp(0.0, 1.0),
                                  minHeight: 3,
                                  backgroundColor: Colors.white24,
                                  valueColor: const AlwaysStoppedAnimation(
                                    BiliTheme.biliPink,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Crisp 14px/20px title, max 2 lines (never leaves awkward wide gap)
              AnimatedDefaultTextStyle(
                duration: hoverDuration,
                curve: BiliMotion.easeOutExpo,
                style: (theme.textTheme.titleSmall ??
                        BiliTheme.textStyle(fontSize: 14, height: 20 / 14))
                    .copyWith(
                  fontFamily: BiliTheme.fontFamily,
                  fontFamilyFallback: BiliTheme.fontFallback,
                  leadingDistribution: TextLeadingDistribution.even,
                  color:
                      _hovered ? linkHoverColor : theme.colorScheme.onSurface,
                ),
                child: Text(
                  FormatUtils.safeText(video.title, ''),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  if (video.rcmdReason.trim().isNotEmpty) ...[
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 112),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF3A2418)
                                : BiliTheme.rcmdOrangeBg,
                            borderRadius: BorderRadius.circular(BiliTheme.rXs),
                          ),
                          child: Text(
                            video.rcmdReason.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BiliTheme.textStyle(
                              color: BiliTheme.rcmdOrange,
                              fontSize: 11,
                              height: 1.25,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                  ],
                  Expanded(
                    flex: 2,
                    child: MouseRegion(
                      cursor: widget.onUpTap != null
                          ? SystemMouseCursors.click
                          : MouseCursor.defer,
                      onEnter: (_) {
                        if (widget.onUpTap != null) {
                          setState(() => _upHovered = true);
                        }
                      },
                      onExit: (_) {
                        if (_upHovered) setState(() => _upHovered = false);
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onUpTap,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1),
                          child: TweenAnimationBuilder<Color?>(
                            tween: ColorTween(
                              end: _upHovered ? linkHoverColor : muted,
                            ),
                            duration: hoverDuration,
                            curve: BiliMotion.easeOutExpo,
                            builder: (context, animatedUpColor, _) {
                              final upColor = animatedUpColor ?? muted;
                              return Row(
                                children: [
                                  if (video.rcmdReason.trim().isEmpty &&
                                      ownerName.isNotEmpty) ...[
                                    BiliUpTag(color: upColor),
                                    const SizedBox(width: 4),
                                  ],
                                  if (ownerName.isNotEmpty)
                                    Flexible(
                                      child: Text.rich(
                                        TextSpan(
                                          children: [
                                            TextSpan(
                                              text: ownerName,
                                              style: BiliTheme.textStyle(
                                                fontSize: 12,
                                                height: 16 / 12,
                                                color: upColor,
                                              ),
                                            ),
                                            if (pubText.isNotEmpty)
                                              TextSpan(
                                                text: ' · $pubText',
                                                style: BiliTheme.textStyle(
                                                  fontSize: 12,
                                                  height: 16 / 12,
                                                  fontFeatures: const [
                                                    FontFeature
                                                        .tabularFigures(),
                                                  ],
                                                  color: muted,
                                                ),
                                              ),
                                          ],
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    )
                                  else if (pubText.isNotEmpty)
                                    Flexible(
                                      child: Text(
                                        pubText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: BiliTheme.textStyle(
                                          fontSize: 12,
                                          height: 16 / 12,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                          color: muted,
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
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

class _VideoSpriteTilePainter extends CustomPainter {
  final ui.Image image;
  final VideoShotData shot;
  final int col;
  final int row;

  const _VideoSpriteTilePainter({
    required this.image,
    required this.shot,
    required this.col,
    required this.row,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final imgW = image.width.toDouble();
    final imgH = image.height.toDouble();
    if (imgW <= 0 || imgH <= 0 || size.isEmpty) return;

    final tileW =
        (shot.imgXSize > 0 && shot.imgXSize * shot.imgXLen <= image.width + 2)
            ? shot.imgXSize.toDouble()
            : imgW / shot.imgXLen;
    final tileH =
        (shot.imgYSize > 0 && shot.imgYSize * shot.imgYLen <= image.height + 2)
            ? shot.imgYSize.toDouble()
            : imgH / shot.imgYLen;

    final maxSrcX = (imgW - tileW).clamp(0.0, imgW);
    final maxSrcY = (imgH - tileH).clamp(0.0, imgH);
    final srcX = (col * tileW).clamp(0.0, maxSrcX);
    final srcY = (row * tileH).clamp(0.0, maxSrcY);
    final src = Rect.fromLTWH(
      srcX,
      srcY,
      tileW.clamp(1.0, imgW - srcX),
      tileH.clamp(1.0, imgH - srcY),
    );

    final fitted = applyBoxFit(BoxFit.cover, src.size, size);
    final subSrc = Alignment.center.inscribe(fitted.source, src);
    final subDst =
        Alignment.center.inscribe(fitted.destination, Offset.zero & size);
    canvas.drawImageRect(
      image,
      subSrc,
      subDst,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _VideoSpriteTilePainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.col != col ||
      oldDelegate.row != row ||
      oldDelegate.shot != shot;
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
    final isTop3 = rank >= 1 && rank <= 3;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '$rank',
        style: BiliTheme.textStyle(
          color: isTop3 ? const Color(0xFF18191C) : Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 1.15,
          fontFeatures: const [FontFeature.tabularFigures()],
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

double calcVideoCardAspectRatio(
  double width,
  int cols, {
  double horizontalPadding = 48.0,
  double textScale = 1.0,
  double extraInfoHeight = 0.0,
}) {
  const spacing = 16.0;
  final cardW = ((width - horizontalPadding - spacing * (cols - 1)) / cols)
      .clamp(120.0, 640.0);
  final coverH = cardW * 9 / 16;
  // 8px cover->title gap + 5px title->UP gap (fixed 13px) + 61px scaled text rows = 74px at 1.0x
  final infoH = 13.0 + (61.0 + extraInfoHeight) * textScale.clamp(0.9, 2.0);
  return (cardW / (coverH + infoH)).clamp(0.66, 1.32);
}
