import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// Motion tokens grounded in Emil Kowalski's design engineering philosophy.
/// - Strong custom curves instead of weak defaults.
/// - UI animations strictly <= 250ms (modals/drawers/sheets <= 320ms).
/// - Honors reduced-motion accessibility settings cleanly.
class BiliMotion {
  BiliMotion._();

  static const Curve easeOut = Cubic(0.23, 1.0, 0.32, 1.0);
  static const Curve easeInOut = Cubic(0.77, 0.0, 0.175, 1.0);
  static const Curve easeDrawer = Cubic(0.32, 0.72, 0.0, 1.0);

  static const Duration press = Duration(milliseconds: 140);
  static const Duration popoverEnter = Duration(milliseconds: 180);
  static const Duration popoverExit = Duration(milliseconds: 140);
  static const Duration hover = Duration(milliseconds: 160);
  static const Duration panel = Duration(milliseconds: 220);
  static const Duration drawer = Duration(milliseconds: 260);
  static const Duration holdTriple = Duration(milliseconds: 1600);

  static bool reduceMotion(BuildContext context) {
    return MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }
}

/// Tactile press scale (0.97) for interactive buttons & chips.
/// Purpose: Feedback (140ms easeOut). Retargets cleanly on rapid taps.
class BiliPressScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPressStart;
  final VoidCallback? onLongPressEnd;
  final double pressedScale;
  final bool enabled;

  const BiliPressScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPressStart,
    this.onLongPressEnd,
    this.pressedScale = 0.965,
    this.enabled = true,
  });

  @override
  State<BiliPressScale> createState() => _BiliPressScaleState();
}

class _BiliPressScaleState extends State<BiliPressScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = BiliMotion.reduceMotion(context);
    return MouseRegion(
      cursor: widget.enabled && widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          _setPressed(true);
          widget.onLongPressStart?.call();
        },
        onTapUp: (_) {
          _setPressed(false);
          widget.onLongPressEnd?.call();
        },
        onTapCancel: () {
          _setPressed(false);
          widget.onLongPressEnd?.call();
        },
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedScale(
          scale: (_pressed && !reduce) ? widget.pressedScale : 1.0,
          duration: BiliMotion.press,
          curve: BiliMotion.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Origin-aware popover transition: scales from 0.95 -> 1.0 (never 0) with opacity,
/// anchored at the trigger's alignment.
class BiliOriginPopover extends StatelessWidget {
  final bool visible;
  final Alignment origin;
  final Widget child;

  const BiliOriginPopover({
    super.key,
    required this.visible,
    required this.origin,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final reduce = BiliMotion.reduceMotion(context);
    final duration = visible ? BiliMotion.popoverEnter : BiliMotion.popoverExit;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: duration,
        curve: BiliMotion.easeOut,
        child: AnimatedScale(
          scale: (visible || reduce) ? 1.0 : 0.95,
          alignment: origin,
          duration: duration,
          curve: BiliMotion.easeOut,
          child: child,
        ),
      ),
    );
  }
}

/// Authentic Bilibili signature interaction:
/// Tap to like; Hold (1.6s linear fill ring, asymmetric 180ms easeOut snap-back on early release)
/// to trigger One-Click Triple (点赞 + 投币 + 收藏) with spring pop feedback!
class BiliHoldTripleLikeButton extends StatefulWidget {
  final bool liked;
  final String countLabel;
  final Color activeColor;
  final VoidCallback onTapLike;
  final VoidCallback onTripleTriggered;

  const BiliHoldTripleLikeButton({
    super.key,
    required this.liked,
    required this.countLabel,
    required this.activeColor,
    required this.onTapLike,
    required this.onTripleTriggered,
  });

  @override
  State<BiliHoldTripleLikeButton> createState() =>
      _BiliHoldTripleLikeButtonState();
}

class _BiliHoldTripleLikeButtonState extends State<BiliHoldTripleLikeButton>
    with TickerProviderStateMixin {
  late final AnimationController _holdCtrl;
  late final AnimationController _popCtrl;
  late final AnimationController _burstCtrl;
  bool _holding = false;
  bool _triggered = false;

  @override
  void initState() {
    super.initState();
    _holdCtrl = AnimationController(
      vsync: this,
      duration: BiliMotion.holdTriple,
      reverseDuration: const Duration(milliseconds: 180),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_triggered) {
          _triggered = true;
          _popCtrl.forward(from: 0);
          _burstCtrl.forward(from: 0);
          widget.onTripleTriggered();
          Future.delayed(const Duration(milliseconds: 220), () {
            if (mounted) _holdCtrl.reset();
          });
        }
      });

    _popCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _burstCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void dispose() {
    _holdCtrl.dispose();
    _popCtrl.dispose();
    _burstCtrl.dispose();
    super.dispose();
  }

  void _startHold() {
    _triggered = false;
    setState(() => _holding = true);
    _holdCtrl.forward(from: 0);
  }

  void _endHold({required bool isTapUp}) {
    final wasTriggered = _triggered;
    final progress = _holdCtrl.value;
    setState(() => _holding = false);
    if (!wasTriggered) {
      _holdCtrl.animateBack(0, curve: BiliMotion.easeOut);
      if (isTapUp && progress < 0.2) {
        _popCtrl.forward(from: 0);
        widget.onTapLike();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final reduce = BiliMotion.reduceMotion(context);
    final borderColor = widget.liked
        ? widget.activeColor
        : (isDark ? const Color(0xFF33363B) : const Color(0xFFE3E5E7));

    return Tooltip(
      message: '单击点赞 · 长按一键三连',
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTapDown: (_) => _startHold(),
          onTapUp: (_) => _endHold(isTapUp: true),
          onTapCancel: () => _endHold(isTapUp: false),
          child: AnimatedBuilder(
            animation: Listenable.merge([_holdCtrl, _popCtrl, _burstCtrl]),
            builder: (context, child) {
              double scale = 1.0;
              if (!reduce) {
                if (_holding) {
                  scale = 0.96;
                } else if (_popCtrl.isAnimating) {
                  final t = _popCtrl.value;
                  scale = 1.0 + math.sin(t * math.pi) * 0.12;
                }
              }
              return Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  if (_burstCtrl.isAnimating && !reduce)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _TripleStarburstPainter(
                            progress: BiliMotion.easeOut.transform(_burstCtrl.value),
                            color: widget.activeColor,
                          ),
                        ),
                      ),
                    ),
                  Transform.scale(
                    scale: scale,
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: widget.liked
                            ? widget.activeColor.withValues(alpha: 0.1)
                            : (isDark
                                ? const Color(0xFF24262A)
                                : const Color(0xFFF6F7F8)),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 22,
                            height: 22,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                if (_holdCtrl.value > 0.02)
                                  CustomPaint(
                                    size: const Size(22, 22),
                                    painter: _HoldRingPainter(
                                      progress: _holdCtrl.value,
                                      color: widget.activeColor,
                                    ),
                                  ),
                                Icon(
                                  widget.liked
                                      ? Icons.thumb_up_rounded
                                      : Icons.thumb_up_outlined,
                                  size: 16,
                                  color: widget.liked || _holdCtrl.value > 0.05
                                      ? widget.activeColor
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _holdCtrl.value > 0.25 ? '三连中...' : widget.countLabel,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: widget.liked || _holdCtrl.value > 0.25
                                  ? widget.activeColor
                                  : theme.colorScheme.onSurface,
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
      ),
    );
  }
}

class _HoldRingPainter extends CustomPainter {
  final double progress;
  final Color color;

  _HoldRingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect.deflate(1),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _HoldRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _TripleStarburstPainter extends CustomPainter {
  final double progress;
  final Color color;

  _TripleStarburstPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final opacity = (1.0 - progress).clamp(0.0, 1.0);
    final colors = [color, const Color(0xFF00AEEC), const Color(0xFFFFB027)];
    const rays = 8;

    for (int i = 0; i < rays; i++) {
      final angle = (2 * math.pi / rays) * i - math.pi / 4;
      final dist = 16 + progress * 24;
      final dotPos = Offset(
        center.dx + math.cos(angle) * dist,
        center.dy + math.sin(angle) * dist,
      );
      final dotRadius = (3.2 * (1.0 - progress * 0.5)).clamp(1.0, 4.0);
      canvas.drawCircle(
        dotPos,
        dotRadius,
        Paint()..color = colors[i % colors.length].withValues(alpha: opacity),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TripleStarburstPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
