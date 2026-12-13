import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart' show kPrimaryButton, kTouchSlop;
import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'bili_theme.dart';
import 'motion_samples.dart';

/// Motion tokens & physics primitives grounded in Emil Kowalski's design
/// engineering philosophy and Apple WWDC Fluid Interfaces:
/// - Explosive fast-out-slow-in ("先快后慢") deceleration curves (`easeOutExpo`,
///   `easeOutQuint`, `easeOut`) so every UI response starts instantaneously and
///   glides to a velvety rest.
/// - Properly flipped exit curves (`easeOutExit`, `easeDrawerExit`) because
///   Flutter's `CurvedAnimation` evaluates `reverseCurve` directly on `1 -> 0`.
/// - Critically-damped & gentle-momentum `SpringDescription` presets for
///   interruptible, velocity-preserving physical motion.
/// - UI animations stay crisp (<= 240ms; drawers/toasts <= 280ms); keyboard
///   shortcuts (`Ctrl+K`, `Escape`, player keys) stay zero-latency (`0ms`).
/// - Reduced-motion (`MediaQuery.disableAnimationsOf`) always collapses slides,
///   scales, and staggers into short, gentle opacity crossfades.
class BiliMotion {
  BiliMotion._();

  /// Strong Emil ease-out (snappy start, smooth glide).
  static const Curve easeOut = Cubic(0.23, 1.0, 0.32, 1.0);

  /// Flagship fast-out-slow-in ("先快后慢") exponential deceleration:
  /// reaches ~74% travel in the first 25% of duration, then glides effortlessly.
  static const Curve easeOutExpo = Cubic(0.19, 1.0, 0.22, 1.0);

  /// Refined fast-out-slow-in quintic deceleration for cards, menus, and toasts.
  static const Curve easeOutQuint = Cubic(0.22, 1.0, 0.36, 1.0);

  /// Properly flipped reverse curve for `CurvedAnimation.reverseCurve` /
  /// `AnimatedSwitcher.switchOutCurve` so exits ALSO run fast-out-slow-in!
  static final Curve easeOutExit = easeOutExpo.flipped;

  /// Strong ease-in-out for symmetric on-screen repositioning.
  static const Curve easeInOut = Cubic(0.77, 0.0, 0.175, 1.0);

  /// Apple / Ionic drawer deceleration curve + matching flipped exit curve.
  static const Curve easeDrawer = Cubic(0.32, 0.72, 0.0, 1.0);
  static final Curve easeDrawerExit = easeDrawer.flipped;

  /// Playful slight overshoot reserved strictly for celebratory pops/badges.
  static const Curve popOut = Cubic(0.20, 1.18, 0.32, 1.0);

  /// Critically-damped snappy spring (zero overshoot) for dock/tab indicators & presses.
  static final SpringDescription springSnappy =
      SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 420.0,
    ratio: 1.0,
  );

  /// Apple WWDC fluid reposition spring (response ~0.4s, damping ratio 1.0) for PiP & drawers.
  static final SpringDescription springFluid =
      SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 260.0,
    ratio: 1.0,
  );

  /// Gently under-damped momentum spring (ratio 0.84) for flicked drags & playful snaps.
  static final SpringDescription springMomentum =
      SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 320.0,
    ratio: 0.84,
  );

  static const Duration pressDown = Duration(milliseconds: 90);
  static const Duration press = Duration(milliseconds: 165);
  static const Duration popoverEnter = Duration(milliseconds: 175);
  static const Duration popoverExit = Duration(milliseconds: 120);
  static const Duration hover = Duration(milliseconds: 150);
  static const Duration route = Duration(milliseconds: 220);
  static const Duration routeExit = Duration(milliseconds: 160);
  static const Duration navIcon = Duration(milliseconds: 200);
  static const Duration panel = Duration(milliseconds: 200);
  static const Duration drawer = Duration(milliseconds: 250);
  static const Duration drawerExit = Duration(milliseconds: 190);
  static const Duration holdGrace = Duration(milliseconds: 180);
  static const Duration holdTriple = Duration(milliseconds: 1600);

  /// Apple WWDC exponential-decay momentum projection (px offset from release point).
  static double projectMomentum(
    double velocityPxPerSec, {
    double decelerationRate = 0.994,
  }) {
    return (velocityPxPerSec / 1000.0) *
        decelerationRate /
        (1.0 - decelerationRate);
  }

  /// Apple WWDC progressive boundary rubber-banding resistance.
  static double rubberband(
    double overshoot,
    double dimension, {
    double constant = 0.55,
  }) {
    if (dimension <= 0) return 0.0;
    return (overshoot * dimension * constant) /
        (dimension + constant * overshoot.abs());
  }

  static bool reduceMotion(BuildContext context) {
    return MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  static Duration resolveDuration(
    BuildContext context,
    Duration normal, {
    Duration reduced = Duration.zero,
  }) {
    return reduceMotion(context) ? reduced : normal;
  }
}

/// Reduced-motion-safe scroll helpers preventing `AssertionError: duration > Duration.zero`.
class BiliSafeScroll {
  BiliSafeScroll._();

  static Future<void> animateTo(
    BuildContext context,
    ScrollController controller,
    double offset, {
    Duration duration = const Duration(milliseconds: 240),
    Curve curve = BiliMotion.easeOutExpo,
  }) async {
    if (!controller.hasClients) return;
    final pos = controller.position;
    final clamped = offset.clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if (BiliMotion.reduceMotion(context) || duration <= Duration.zero) {
      controller.jumpTo(clamped);
      return;
    }
    await controller.animateTo(clamped, duration: duration, curve: curve);
  }

  static Future<void> animateToPage(
    BuildContext context,
    PageController controller,
    int page, {
    Duration duration = const Duration(milliseconds: 260),
    Curve curve = BiliMotion.easeOutExpo,
  }) async {
    if (!controller.hasClients) return;
    if (BiliMotion.reduceMotion(context) || duration <= Duration.zero) {
      controller.jumpToPage(page);
      return;
    }
    await controller.animateToPage(page, duration: duration, curve: curve);
  }
}

/// Cohesive Emil-grade modal dialog helper (`185ms` fast-out-slow-in enter /
/// `130ms` fast-out-slow-in exit via `RawDialogRoute`, centered `0.95 -> 1.0`
/// scale + opacity; pure fade on reduced-motion; zero `CurvedAnimation` leaks).
Future<T?> showBiliDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color barrierColor = const Color(0x88000000),
  String? barrierLabel,
}) {
  return Navigator.of(context, rootNavigator: true).push<T>(
    _BiliDialogRoute<T>(
      builder: builder,
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor,
      barrierLabel: barrierLabel ?? '关闭弹窗',
    ),
  );
}

// One curve per route. CurvedAnimation keeps its direction when Escape or a
// back click interrupts entry, avoiding a discontinuous jump in opacity/scale.
mixin _RouteEasing<T> on TransitionRoute<T> {
  late final CurvedAnimation progress;

  @override
  void install() {
    super.install();
    progress = CurvedAnimation(
      parent: animation!,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );
  }

  @override
  void dispose() {
    progress.dispose();
    super.dispose();
  }
}

class _BiliDialogRoute<T> extends RawDialogRoute<T> with _RouteEasing<T> {
  _BiliDialogRoute({
    required WidgetBuilder builder,
    required super.barrierDismissible,
    required super.barrierColor,
    required super.barrierLabel,
  }) : super(
          pageBuilder: (ctx, _, _) => builder(ctx),
          transitionDuration: const Duration(milliseconds: 185),
        );

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 130);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return FadeTransition(
      opacity: progress,
      child: ScaleTransition(
        scale: Tween<double>(
          begin: BiliMotion.reduceMotion(context) ? 1.0 : 0.955,
          end: 1.0,
        ).animate(progress),
        child: child,
      ),
    );
  }
}

class BiliPageRoute<T> extends PageRouteBuilder<T> with _RouteEasing<T> {
  final WidgetBuilder builder;

  BiliPageRoute({required this.builder, super.settings})
      : super(
          transitionDuration: BiliMotion.route,
          reverseTransitionDuration: BiliMotion.routeExit,
          pageBuilder: (context, animation, secondaryAnimation) => builder(context),
        );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final reduce = BiliMotion.reduceMotion(context);
    // Bound the travel on ultrawide displays. Keep the widget tree stable if
    // reduced motion changes while a player or text field is mounted.
    final width = math.max(1.0, MediaQuery.sizeOf(context).width);
    final travel = reduce ? 0.0 : math.min(0.022, 26 / width);
    return SlideTransition(
      position: Tween<Offset>(
        begin: Offset.zero,
        end: Offset(-travel * 0.6, 0),
      ).animate(secondaryAnimation.drive(CurveTween(curve: BiliMotion.easeOutQuint))),
      child: FadeTransition(
        opacity: progress,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: Offset(travel, 0),
            end: Offset.zero,
          ).animate(progress),
          child: child,
        ),
      ),
    );
  }
}

/// Tactile press scale (`0.965` buttons / `0.985` cards) with asymmetric timing:
/// ultra-snappy `90ms` press-down response and `165ms` velvety fast-out-slow-in release.
/// Automatically clears pressed state if `enabled` flips `false` mid-tap (never sticks).
class BiliPressScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPressStart;
  final VoidCallback? onLongPressEnd;
  final double pressedScale;
  final bool enabled;
  final String? semanticLabel;
  final FocusNode? focusNode;

  const BiliPressScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPressStart,
    this.onLongPressEnd,
    this.pressedScale = 0.965,
    this.enabled = true,
    this.semanticLabel,
    this.focusNode,
  });

  @override
  State<BiliPressScale> createState() => _BiliPressScaleState();
}

class _BiliPressScaleState extends State<BiliPressScale> {
  bool _pressed = false;
  bool _focused = false;
  PointerDownEvent? _down;
  Timer? _release;

  // A recognizer's onTapDown can arrive after the finger is already up when
  // competing with a scroll view. Paint from raw input, but keep activation
  // in the gesture arena so dragging never triggers the action.
  void _press(PointerDownEvent event) {
    if (event.buttons != kPrimaryButton || _down != null) return;
    _release?.cancel();
    _down = event;
    if (!_pressed) setState(() => _pressed = true);
  }

  void _reset() {
    _release?.cancel();
    _down = null;
    if (_pressed) setState(() => _pressed = false);
  }

  void _lift(PointerUpEvent event) {
    final down = _down;
    if (down == null || down.pointer != event.pointer) return;
    _down = null;
    // Let very quick clicks finish compressing without delaying onTap.
    final remaining = BiliMotion.pressDown - (event.timeStamp - down.timeStamp);
    if (remaining <= Duration.zero) {
      _reset();
    } else {
      _release = Timer(remaining, _reset);
    }
  }

  @override
  void dispose() {
    _release?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant BiliPressScale oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _pressed) {
      _release?.cancel();
      _down = null;
      _pressed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = BiliMotion.reduceMotion(context);
    final duration = BiliMotion.resolveDuration(
      context,
      _pressed ? BiliMotion.pressDown : BiliMotion.press,
    );
    final scaledChild = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.enabled && !reduce ? _press : null,
      onPointerUp: _lift,
      onPointerMove: (event) {
        final down = _down;
        if (down != null && event.pointer == down.pointer &&
            (event.position - down.position).distance > kTouchSlop) {
          _reset();
        }
      },
      onPointerCancel: (event) {
        if (event.pointer == _down?.pointer) _reset();
      },
      child: AnimatedScale(
        scale: _pressed && widget.enabled && !reduce ? widget.pressedScale : 1.0,
        duration: duration,
        curve: BiliMotion.easeOut,
        child: widget.child,
      ),
    );

    final passiveOnly = widget.onTap == null &&
        widget.onLongPressStart == null &&
        widget.onLongPressEnd == null;

    if (passiveOnly) return scaledChild;

    final primary = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      enabled: widget.enabled && widget.onTap != null,
      label: widget.semanticLabel,
      onTap: widget.enabled ? widget.onTap : null,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        enabled: widget.enabled,
        mouseCursor: widget.enabled && widget.onTap != null
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (v) {
          if (_focused != v) setState(() => _focused = v);
        },
        actions: {
          if (widget.enabled && widget.onTap != null)
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap?.call();
                return null;
              },
            ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapCancel: _reset,
          onLongPressStart: widget.enabled && widget.onLongPressStart != null
              ? (_) => widget.onLongPressStart?.call()
              : null,
          onLongPressEnd: widget.enabled && widget.onLongPressEnd != null
              ? (_) {
                  _reset();
                  widget.onLongPressEnd?.call();
                }
              : null,
          onTap: widget.enabled ? widget.onTap : null,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: _focused
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(BiliTheme.rMd),
                    border: Border.all(
                      color: primary.withValues(alpha: 0.85),
                      width: 1.6,
                    ),
                  )
                : const BoxDecoration(),
            child: scaledChild,
          ),
        ),
      ),
    );
  }
}

/// Origin-aware popover transition: scales from `0.95 -> 1.0` (never 0) with a
/// subtle `4px` directional glide from [origin] and opacity, using fast-out-slow-in
/// on BOTH enter and exit (`BiliMotion.easeOutExpo` / `BiliMotion.easeOutExit`).
/// Pass `instant: true` for keyboard-initiated toggles (`Ctrl+K`, `Escape`) to obey
/// zero-latency keyboard ergonomics. Unmounts its subtree completely when hidden.
class BiliOriginPopover extends StatefulWidget {
  final bool visible;
  final Alignment origin;
  final Widget? child;
  final WidgetBuilder? builder;
  final bool instant;

  const BiliOriginPopover({
    super.key,
    required this.visible,
    required this.origin,
    this.child,
    this.builder,
    this.instant = false,
  }) : assert(
          child != null || builder != null,
          'Either child or builder must be provided.',
        );

  @override
  State<BiliOriginPopover> createState() => _BiliOriginPopoverState();
}

class _BiliOriginPopoverState extends State<BiliOriginPopover>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final CurvedAnimation _curved;
  late final Animation<double> _scale;
  bool _mountedChild = false;

  @override
  void initState() {
    super.initState();
    _mountedChild = widget.visible;
    _ctrl = AnimationController(
      vsync: this,
      value: widget.visible ? 1.0 : 0.0,
      duration: BiliMotion.popoverEnter,
      reverseDuration: BiliMotion.popoverExit,
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed && _mountedChild && mounted) {
          setState(() => _mountedChild = false);
        }
      });
    _curved = CurvedAnimation(
      parent: _ctrl,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );
    _scale = Tween<double>(begin: 0.955, end: 1.0).animate(_curved);
  }

  @override
  void didUpdateWidget(covariant BiliOriginPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible == oldWidget.visible) return;
    final skipAnim = widget.instant || BiliMotion.reduceMotion(context);
    if (widget.visible) {
      if (!_mountedChild) {
        setState(() => _mountedChild = true);
      }
      if (skipAnim) {
        _ctrl.value = 1.0;
      } else {
        _ctrl.forward();
      }
    } else {
      if (skipAnim) {
        _ctrl.value = 0.0;
        if (_mountedChild) setState(() => _mountedChild = false);
      } else {
        _ctrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_mountedChild) return const SizedBox.shrink();
    final reduce = BiliMotion.reduceMotion(context);
    final content = widget.builder?.call(context) ?? widget.child!;
    final dyDir = widget.origin.y < 0 ? -5.0 : (widget.origin.y > 0 ? 5.0 : 0.0);
    return RepaintBoundary(
      child: ExcludeFocus(
        excluding: !widget.visible,
        child: ExcludeSemantics(
          excluding: !widget.visible,
          child: IgnorePointer(
            ignoring: !widget.visible,
            child: FadeTransition(
              opacity: _curved,
              child: reduce
                  ? content
                  : AnimatedBuilder(
                      animation: _curved,
                      builder: (context, child) {
                        final shift = (1.0 - _curved.value) * dyDir;
                        return Transform.translate(
                          offset: Offset(0, shift),
                          child: ScaleTransition(
                            alignment: widget.origin,
                            scale: _scale,
                            child: child,
                          ),
                        );
                      },
                      child: content,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared flowing-chevron fast-forward pill (`倍速播放中 >>>`) for both
/// [BiliVideoPlayer] and [ShortVideoPage]. Smoothly waves opacity across 3 chevrons.
class BiliFastForwardPill extends StatefulWidget {
  final double speed;
  final String? label;

  const BiliFastForwardPill({
    super.key,
    this.speed = 2.0,
    this.label,
  });

  @override
  State<BiliFastForwardPill> createState() => _BiliFastForwardPillState();
}

class _BiliFastForwardPillState extends State<BiliFastForwardPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BiliMotion.reduceMotion(context)) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = BiliMotion.reduceMotion(context);
    final speedStr = widget.speed == widget.speed.roundToDouble()
        ? '${widget.speed.toInt()}x'
        : '${widget.speed}x';
    final text = widget.label ?? '倍速播放中 $speedStr';

    return RepaintBoundary(
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xCC18191C),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _ctrl,
                builder: (context, _) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (i) {
                      final phase = reduce ? 0.5 : (_ctrl.value - i * 0.24) % 1.0;
                      final wave = 0.5 + 0.5 * math.sin(phase * 2 * math.pi);
                      final alpha = reduce ? 0.85 : (0.28 + 0.72 * wave);
                      return Padding(
                        padding: const EdgeInsets.only(right: 1),
                        child: CustomPaint(
                          size: const Size(7, 11),
                          painter: _ChevronPainter(
                            color: const Color(0xFFFF6699).withValues(alpha: alpha),
                          ),
                        ),
                      );
                    }),
                  );
                },
              ),
              const SizedBox(width: 6),
              Text(
                text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChevronPainter extends CustomPainter {
  final Color color;
  const _ChevronPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(size.width * 0.20, size.height * 0.14)
      ..lineTo(size.width * 0.82, size.height * 0.50)
      ..lineTo(size.width * 0.20, size.height * 0.86);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _ChevronPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Role inside a coordinated 1:1 Bilibili One-Click Triple bar.
enum BiliTripleRole { like, coin, favorite }

/// Coordinates authentic Bilibili 1:1 One-Click Triple across Like + Coin + Favorite:
/// - 180ms grace delay so normal clicks never flash a charging ring.
/// - 1600ms linear charging ring simultaneously across all 3 buttons.
/// - Asymmetric 180ms easeOut snap-back on early release.
/// - Staggered burst signal (`burstGeneration`) + floating "感谢三连！" feedback.
class BiliTripleActionController extends ChangeNotifier {
  final VoidCallback onTripleTriggered;
  final VoidCallback? onShortTapLike;
  final bool Function()? isAlreadyTripled;

  late final AnimationController _holdCtrl;
  Timer? _graceTimer;
  Timer? _resetTimer;

  bool _isHolding = false;
  bool _triggered = false;
  bool _busy = false;
  bool _disposed = false;
  int _burstGeneration = 0;

  BiliTripleActionController({
    required TickerProvider vsync,
    required this.onTripleTriggered,
    this.onShortTapLike,
    this.isAlreadyTripled,
  }) {
    _holdCtrl = AnimationController(
      vsync: vsync,
      duration: BiliMotion.holdTriple,
      reverseDuration: const Duration(milliseconds: 165),
    )
      ..addListener(notifyListeners)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_triggered && !_disposed) {
          _triggered = true;
          _burstGeneration++;
          notifyListeners();
          onTripleTriggered();
          _resetTimer?.cancel();
          _resetTimer = Timer(const Duration(milliseconds: 280), () {
            if (!_disposed && _holdCtrl.value > 0) {
              _holdCtrl.reset();
            }
          });
        }
      });
  }

  double get holdProgress => _holdCtrl.value;
  bool get isHolding => _isHolding;
  bool get triggered => _triggered;
  bool get isCharging => _holdCtrl.value > 0.001;
  int get burstGeneration => _burstGeneration;
  bool get busy => _busy;

  set busy(bool value) {
    if (_busy == value) return;
    _busy = value;
    notifyListeners();
  }

  /// Manually trigger synchronized celebration burst (e.g., after external triple API success).
  void triggerBurst() {
    _burstGeneration++;
    notifyListeners();
  }

  void startHold({bool fromKeyboard = false}) {
    if (_busy || _isHolding) return;
    _graceTimer?.cancel();
    _resetTimer?.cancel();
    _triggered = false;
    _isHolding = true;
    notifyListeners();

    if (isAlreadyTripled?.call() == true) {
      return;
    }

    _graceTimer = Timer(BiliMotion.holdGrace, () {
      if (_isHolding && !_triggered && !_busy) {
        _holdCtrl.forward(from: 0);
      }
    });
  }

  void endHold({required bool isTapUp, bool fromKeyboard = false}) {
    if (!_isHolding) return;
    _graceTimer?.cancel();
    final wasTriggered = _triggered;
    final progress = _holdCtrl.value;
    _isHolding = false;
    notifyListeners();

    if (!wasTriggered) {
      if (progress > 0) {
        _holdCtrl.animateBack(0, curve: BiliMotion.easeOutExpo);
      }
      if (isTapUp && !fromKeyboard && progress < 0.08) {
        onShortTapLike?.call();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _graceTimer?.cancel();
    _resetTimer?.cancel();
    _holdCtrl.dispose();
    super.dispose();
  }
}

/// Synchronized 1:1 Bilibili action button participating in [BiliTripleActionController].
/// - Horizontal layout matches official `bilibili.com` **borderless clean icon + number**
///   toolbar (38px circular halo for generous pink charging rings, zero boxy border pills!).
/// - Vertical layout matches Bilibili Story/Shorts floating dark circle rail.
/// - Includes staggered role-specific completion choreography (Like tilt+pop, Coin hop+3D flip,
///   Star twinkle spin, mixed pink/blue/gold starburst) and floating "感谢三连！" celebration pill.
class BiliTripleSyncButton extends StatefulWidget {
  final BiliTripleActionController? tripleController;
  final BiliTripleRole role;
  final bool active;
  final String countLabel;
  final Color activeColor;
  final VoidCallback onTap;
  final Widget Function(bool active, Color color, double coinFlipAngle)
      iconBuilder;
  final bool isPrimaryTrigger;
  final Axis layout;
  final String? tooltip;
  final bool darkSurface;

  const BiliTripleSyncButton({
    super.key,
    this.tripleController,
    required this.role,
    required this.active,
    required this.countLabel,
    required this.activeColor,
    required this.onTap,
    required this.iconBuilder,
    this.isPrimaryTrigger = false,
    this.layout = Axis.horizontal,
    this.tooltip,
    this.darkSurface = false,
  });

  @override
  State<BiliTripleSyncButton> createState() => _BiliTripleSyncButtonState();
}

class _BiliTripleSyncButtonState extends State<BiliTripleSyncButton>
    with TickerProviderStateMixin {
  late final AnimationController _popCtrl;
  late final AnimationController _burstCtrl;
  late final AnimationController _flipCtrl;
  late final AnimationController _thanksCtrl;
  late Listenable _mergedAnimation;
  Timer? _staggerTimer;
  int _lastBurstGen = 0;
  DateTime? _lastTapPopAt;
  bool _localPressed = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _popCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _burstCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    );
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _thanksCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    );
    _lastBurstGen = widget.tripleController?.burstGeneration ?? 0;
    widget.tripleController?.addListener(_onControllerChanged);
    _rebuildMergedAnimation();
  }

  void _rebuildMergedAnimation() {
    final ctrl = widget.tripleController;
    _mergedAnimation = Listenable.merge(<Listenable>[
      _popCtrl,
      _burstCtrl,
      _flipCtrl,
      _thanksCtrl,
      ?ctrl,
    ]);
  }

  @override
  void didUpdateWidget(covariant BiliTripleSyncButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tripleController != widget.tripleController) {
      oldWidget.tripleController?.removeListener(_onControllerChanged);
      _lastBurstGen = widget.tripleController?.burstGeneration ?? 0;
      widget.tripleController?.addListener(_onControllerChanged);
      _rebuildMergedAnimation();
    }
    // Avoid double-popping when active flips inside an ongoing triple-like burst
    // or right after a recent single-tap pop!
    final tripleBurstPending = (widget.tripleController != null &&
            widget.tripleController!.burstGeneration != _lastBurstGen) ||
        _burstCtrl.isAnimating ||
        (_staggerTimer?.isActive ?? false);
    final recentTapPop = _lastTapPopAt != null &&
        DateTime.now().difference(_lastTapPopAt!) <
            const Duration(milliseconds: 450);
    if (!oldWidget.active &&
        widget.active &&
        mounted &&
        !tripleBurstPending &&
        !recentTapPop) {
      _playSinglePop();
    }
  }

  void _onControllerChanged() {
    final ctrl = widget.tripleController;
    if (ctrl == null || !mounted) return;
    if (ctrl.burstGeneration != _lastBurstGen) {
      _lastBurstGen = ctrl.burstGeneration;
      _triggerStaggeredBurst();
    }
  }

  void _playSinglePop() {
    if (BiliMotion.reduceMotion(context)) return;
    _lastTapPopAt = DateTime.now();
    _popCtrl.forward(from: 0);
    if (widget.role == BiliTripleRole.coin) {
      _flipCtrl.forward(from: 0);
    }
  }

  void _triggerStaggeredBurst() {
    if (!mounted) return;
    if (widget.isPrimaryTrigger && widget.layout == Axis.horizontal) {
      _thanksCtrl.forward(from: 0);
    }
    if (BiliMotion.reduceMotion(context)) return;
    _staggerTimer?.cancel();
    final delayMs = switch (widget.role) {
      BiliTripleRole.like => 0,
      BiliTripleRole.coin => 42,
      BiliTripleRole.favorite => 84,
    };
    if (delayMs == 0) {
      _fireBurst();
    } else {
      _staggerTimer = Timer(Duration(milliseconds: delayMs), _fireBurst);
    }
  }

  void _fireBurst() {
    if (!mounted) return;
    _popCtrl.forward(from: 0);
    _burstCtrl.forward(from: 0);
    if (widget.role == BiliTripleRole.coin) {
      _flipCtrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _staggerTimer?.cancel();
    widget.tripleController?.removeListener(_onControllerChanged);
    _popCtrl.dispose();
    _burstCtrl.dispose();
    _flipCtrl.dispose();
    _thanksCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduce = BiliMotion.reduceMotion(context);
    final ctrl = widget.tripleController;
    Widget interactive = RepaintBoundary(
      child: AnimatedBuilder(
        animation: _mergedAnimation,
        builder: (context, _) {
          final hold = ctrl?.holdProgress ?? 0.0;
          final charging = hold > 0.001;
          final isHighlighted = widget.active || charging;

          double iconScale = 1.0;
          double shakeX = 0.0;
          double shakeY = 0.0;
          double tiltRad = 0.0;
          double hopY = 0.0;

          if (!reduce) {
            final holdingPreTrigger = widget.isPrimaryTrigger &&
                (ctrl?.isHolding ?? false) &&
                !(ctrl?.triggered ?? false) &&
                !charging;
            if ((_localPressed || holdingPreTrigger) && !_burstCtrl.isAnimating) {
              iconScale = 0.93;
            } else if (charging) {
              // Subtle escalating pulse as charge approaches 100%
              iconScale = 1.0 + hold * 0.07;
            } else if (_popCtrl.isAnimating) {
              final t = _popCtrl.value;
              final popCurve = BiliMotion.popOut.transform(t);
              iconScale = 1.0 + math.sin(t * math.pi) * 0.24 * popCurve.clamp(0.8, 1.3);
              if (widget.role == BiliTripleRole.like) {
                tiltRad = -math.sin(t * math.pi) * 0.22; // -12.6 deg playful tilt
              } else if (widget.role == BiliTripleRole.favorite) {
                tiltRad = math.sin(t * math.pi) * 0.45; // Star twinkle twist
              }
            }

            if (charging && hold > 0.16) {
              final intensity = (hold - 0.16) / 0.84;
              final amp = intensity * 1.65;
              final phase = hold * 42.0 +
                  (widget.role == BiliTripleRole.coin
                      ? 1.7
                      : widget.role == BiliTripleRole.favorite
                          ? 3.4
                          : 0.0);
              shakeX = math.sin(phase) * amp;
              shakeY = math.cos(phase * 1.3) * amp * 0.72;
              if (hold > 0.72) {
                tiltRad += math.sin(phase * 0.9) * 0.065 * intensity;
              }
            }

            if (widget.role == BiliTripleRole.coin && _flipCtrl.isAnimating) {
              hopY = -math.sin(_flipCtrl.value * math.pi) * 6.5;
            }
          }

          final coinFlipAngle = (!reduce && _flipCtrl.isAnimating)
              ? BiliMotion.easeOut.transform(_flipCtrl.value) * math.pi * 2
              : 0.0;

          final hoverBlue = theme.brightness == Brightness.dark
              ? const Color(0xFF3CC4FF)
              : const Color(0xFF00AEEC);
          final idleColor = widget.darkSurface
              ? Colors.white
              : (_hovered ? hoverBlue : theme.colorScheme.onSurfaceVariant);
          final iconColor = isHighlighted ? widget.activeColor : idleColor;

          final ringSize = widget.layout == Axis.vertical ? 44.0 : 38.0;
          final iconWidget = SizedBox(
            width: ringSize,
            height: ringSize,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                // Subtle hover / focus circular halo on horizontal toolbar
                if (widget.layout == Axis.horizontal &&
                    (_hovered || _focused || charging))
                  Container(
                    width: ringSize,
                    height: ringSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isHighlighted
                          ? widget.activeColor
                              .withValues(alpha: charging ? 0.08 + hold * 0.10 : 0.10)
                          : hoverBlue.withValues(alpha: 0.09),
                      border: _focused
                          ? Border.all(color: widget.activeColor, width: 1.6)
                          : null,
                    ),
                  ),
                if (_burstCtrl.isAnimating && !reduce)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _TripleStarburstPainter(
                            progress:
                                BiliMotion.easeOut.transform(_burstCtrl.value),
                            color: widget.activeColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (charging)
                  RepaintBoundary(
                    child: CustomPaint(
                      size: Size.square(ringSize),
                      painter: _HoldRingPainter(
                        progress: hold,
                        color: widget.activeColor,
                        strokeWidth: 2.6,
                      ),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(shakeX, shakeY + hopY),
                  child: Transform.rotate(
                    angle: tiltRad,
                    child: Transform.scale(
                      scale: iconScale,
                      child: widget.iconBuilder(
                        isHighlighted,
                        iconColor,
                        coinFlipAngle,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );

          if (widget.layout == Axis.vertical) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isHighlighted
                        ? widget.activeColor.withValues(alpha: 0.22)
                        : Colors.black.withValues(alpha: 0.36),
                    border: Border.all(
                      color: _focused || isHighlighted
                          ? widget.activeColor.withValues(alpha: 0.8)
                          : Colors.white.withValues(alpha: 0.16),
                      width: _focused ? 1.8 : 1.0,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: iconWidget,
                ),
                const SizedBox(height: 4),
                Text(
                  widget.countLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: isHighlighted ? widget.activeColor : Colors.white,
                    shadows: const [
                      Shadow(color: Colors.black54, blurRadius: 4),
                    ],
                  ),
                ),
              ],
            );
          }

          // Official Bilibili borderless toolbar item: generous icon + crisp count
          final labelColor = isHighlighted
              ? widget.activeColor
              : (_hovered ? hoverBlue : theme.colorScheme.onSurfaceVariant);

          Widget row = Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                iconWidget,
                const SizedBox(width: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 28),
                  child: AnimatedDefaultTextStyle(
                    duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
                    curve: BiliMotion.easeOut,
                    style: TextStyle(
                      fontFamily: BiliTheme.fontFamily,
                      fontFamilyFallback: BiliTheme.fontFallback,
                      fontSize: 13.5,
                      fontWeight:
                          isHighlighted ? FontWeight.w600 : FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      leadingDistribution: TextLeadingDistribution.even,
                      color: labelColor,
                    ),
                    child: Text(widget.countLabel),
                  ),
                ),
              ],
            ),
          );

          // Floating celebratory "感谢三连！" glow pill above the Like button
          if (widget.isPrimaryTrigger && _thanksCtrl.isAnimating) {
            final t = _thanksCtrl.value;
            final opacity = t < 0.16
                ? (t / 0.16)
                : (t > 0.72 ? ((1.0 - t) / 0.28) : 1.0);
            final dy = reduce ? 0.0 : -8.0 - BiliMotion.easeOut.transform(t.clamp(0.0, 0.35) / 0.35) * 14.0;
            row = Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.centerLeft,
              children: [
                row,
                Positioned(
                  top: -22,
                  left: 0,
                  child: IgnorePointer(
                    child: Transform.translate(
                      offset: Offset(0, dy),
                      child: Opacity(
                        opacity: opacity.clamp(0.0, 1.0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFF6699), Color(0xFFFF85AD)],
                            ),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFF6699)
                                    .withValues(alpha: 0.32),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Text(
                            '感谢三连！',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          return row;
        },
      ),
    );

    final roleLabel = switch (widget.role) {
      BiliTripleRole.like => '点赞',
      BiliTripleRole.coin => '投币',
      BiliTripleRole.favorite => '收藏',
    };

    interactive = Semantics(
      container: true,
      button: true,
      toggled: widget.active,
      label: roleLabel,
      value: widget.countLabel,
      onTap: () {
        _playSinglePop();
        widget.onTap();
      },
      customSemanticsActions: widget.isPrimaryTrigger && ctrl != null
          ? {
              const CustomSemanticsAction(label: '一键三连'): () {
                ctrl.onTripleTriggered();
              },
            }
          : null,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) {
          if (_hovered != v) setState(() => _hovered = v);
        },
        onShowFocusHighlight: (v) {
          if (_focused != v) setState(() => _focused = v);
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _playSinglePop();
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) {
            if (widget.isPrimaryTrigger && ctrl != null) {
              ctrl.startHold();
            } else {
              setState(() => _localPressed = true);
            }
          },
          onTapUp: (_) {
            if (widget.isPrimaryTrigger && ctrl != null) {
              ctrl.endHold(isTapUp: true);
            } else {
              setState(() => _localPressed = false);
              widget.onTap();
            }
          },
          onTapCancel: () {
            if (widget.isPrimaryTrigger && ctrl != null) {
              ctrl.endHold(isTapUp: false);
            } else if (_localPressed) {
              setState(() => _localPressed = false);
            }
          },
          child: interactive,
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return Tooltip(
        message: widget.tooltip!,
        excludeFromSemantics: true,
        waitDuration: const Duration(milliseconds: 550),
        child: interactive,
      );
    }
    return interactive;
  }
}

/// Backward-compatible standalone hold-to-triple button.
/// Uses a 180ms grace delay and authentic vector thumb glyph (zero Material icon).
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
  late final BiliTripleActionController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = BiliTripleActionController(
      vsync: this,
      onShortTapLike: () => widget.onTapLike(),
      onTripleTriggered: () => widget.onTripleTriggered(),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BiliTripleSyncButton(
      tripleController: _ctrl,
      role: BiliTripleRole.like,
      isPrimaryTrigger: true,
      active: widget.liked,
      countLabel: widget.countLabel,
      activeColor: widget.activeColor,
      tooltip: '单击点赞 · 长按一键三连 (Q)',
      onTap: widget.onTapLike,
      iconBuilder: (active, color, _) => CustomPaint(
        size: const Size.square(24),
        painter: _InlineThumbPainter(active: active, color: color),
      ),
    );
  }
}

class _InlineThumbPainter extends CustomPainter {
  final bool active;
  final Color color;
  const _InlineThumbPainter({required this.active, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = active ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = s * 0.088
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.13, s * 0.44, s * 0.17, s * 0.40),
        Radius.circular(s * 0.055),
      ),
      p,
    );
    final hand = Path()
      ..moveTo(s * 0.36, s * 0.44)
      ..lineTo(s * 0.48, s * 0.18)
      ..quadraticBezierTo(s * 0.52, s * 0.12, s * 0.58, s * 0.15)
      ..quadraticBezierTo(s * 0.63, s * 0.19, s * 0.60, s * 0.30)
      ..lineTo(s * 0.58, s * 0.40)
      ..lineTo(s * 0.76, s * 0.40)
      ..quadraticBezierTo(s * 0.87, s * 0.40, s * 0.85, s * 0.52)
      ..lineTo(s * 0.81, s * 0.74)
      ..quadraticBezierTo(s * 0.79, s * 0.84, s * 0.68, s * 0.84)
      ..lineTo(s * 0.41, s * 0.84)
      ..quadraticBezierTo(s * 0.36, s * 0.84, s * 0.36, s * 0.78)
      ..close();
    canvas.drawPath(hand, p);
  }

  @override
  bool shouldRepaint(covariant _InlineThumbPainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.color != color;
}

class _HoldRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double strokeWidth;

  _HoldRingPainter({
    required this.progress,
    required this.color,
    this.strokeWidth = 2.6,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(strokeWidth * 0.55);
    final trackPaint = Paint()
      ..color = color.withValues(alpha: 0.20)
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawOval(rect, trackPaint);

    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _HoldRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _TripleStarburstPainter extends CustomPainter {
  final double progress;
  final Color color;

  _TripleStarburstPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final opacity = (1.0 - progress).clamp(0.0, 1.0);
    final colors = [
      color,
      const Color(0xFF00AEEC),
      const Color(0xFFFFB027),
      const Color(0xFFFF85AD),
    ];

    // Expanding soft glow ring
    final haloRadius = (size.width * 0.40) + progress * 20;
    canvas.drawCircle(
      center,
      haloRadius,
      Paint()
        ..color = color.withValues(alpha: opacity * 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (2.4 * (1.0 - progress)).clamp(0.4, 2.4),
    );

    // 10 alternating spark rays & varied confetti dots
    const rays = 10;
    for (int i = 0; i < rays; i++) {
      final angle = (2 * math.pi / rays) * i - math.pi / 5;
      final rayColor = colors[i % colors.length].withValues(alpha: opacity);
      if (i.isEven) {
        final r1 = (size.width * 0.44) + progress * 16;
        final r2 = r1 + (6.5 * (1.0 - progress * 0.55)).clamp(1.5, 6.5);
        canvas.drawLine(
          Offset(center.dx + math.cos(angle) * r1, center.dy + math.sin(angle) * r1),
          Offset(center.dx + math.cos(angle) * r2, center.dy + math.sin(angle) * r2),
          Paint()
            ..color = rayColor
            ..strokeWidth = 2.0
            ..strokeCap = StrokeCap.round,
        );
      } else {
        final dist = (size.width * 0.46) + progress * 25;
        final dotPos = Offset(
          center.dx + math.cos(angle) * dist,
          center.dy + math.sin(angle) * dist,
        );
        final dotRadius = ((i % 3 == 0 ? 3.4 : 2.3) * (1.0 - progress * 0.5))
            .clamp(0.8, 3.6);
        canvas.drawCircle(dotPos, dotRadius, Paint()..color = rayColor);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TripleStarburstPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}


// ============================================================================
// Premium Fluid Motion Primitives (Emil Kowalski + Apple WWDC Fluid Interfaces)
// ============================================================================

/// GPU-composited spring-gliding vertical indicator pill (`Transform.translate`
/// + subtle velocity-proportional elastic stretch along Y). Zero Stack relayout.
class BiliSpringPillIndicator extends StatefulWidget {
  final int index;
  final double slotHeight;
  final double pillWidth;
  final double pillHeight;
  final Color color;
  final Color? highlight;
  final BorderRadius borderRadius;

  const BiliSpringPillIndicator({
    super.key,
    required this.index,
    required this.slotHeight,
    required this.color,
    this.highlight,
    this.pillWidth = 3.0,
    this.pillHeight = 18.0,
    this.borderRadius = const BorderRadius.horizontal(right: Radius.circular(2)),
  });

  @override
  State<BiliSpringPillIndicator> createState() =>
      _BiliSpringPillIndicatorState();
}

class _BiliSpringPillIndicatorState extends State<BiliSpringPillIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  double _targetTop(int idx) =>
      idx * widget.slotHeight + (widget.slotHeight - widget.pillHeight) / 2;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController.unbounded(
      vsync: this,
      value: _targetTop(widget.index),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BiliMotion.reduceMotion(context)) _ctrl.value = _targetTop(widget.index);
  }

  @override
  void didUpdateWidget(covariant BiliSpringPillIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextTarget = _targetTop(widget.index);
    if ((nextTarget - _targetTop(oldWidget.index)).abs() < 0.01 &&
        oldWidget.slotHeight == widget.slotHeight) {
      return;
    }
    if (BiliMotion.reduceMotion(context)) {
      _ctrl.stop();
      _ctrl.value = nextTarget;
      return;
    }
    final velocity = _ctrl.velocity;
    final sim = SpringSimulation(
      BiliMotion.springSnappy,
      _ctrl.value,
      nextTarget,
      velocity,
      snapToEnd: true,
      tolerance: const Tolerance(distance: 0.25, velocity: 5),
    );
    _ctrl.animateWith(sim);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, child) {
            final v = _ctrl.velocity.abs();
            final stretchY = BiliMotion.reduceMotion(context)
                ? 1.0
                : 1.0 + (v / 2600.0).clamp(0.0, 0.52);
            final pill = Transform.scale(
              scaleX: 1.0,
              scaleY: stretchY,
              child: child,
            );
            final highlight = widget.highlight;
            if (highlight == null) {
              return Transform.translate(offset: Offset(0, _ctrl.value), child: pill);
            }
            return Transform.translate(
              offset: Offset(0, _ctrl.value - (widget.slotHeight - widget.pillHeight) / 2),
              child: SizedBox(
                width: 76,
                height: widget.slotHeight,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Center(
                      child: Container(
                        width: 60,
                        height: 56,
                        decoration: BoxDecoration(
                          color: highlight,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    pill,
                  ],
                ),
              ),
            );
          },
          child: Container(
            width: widget.pillWidth,
            height: widget.pillHeight,
            decoration: BoxDecoration(
              color: widget.color,
              borderRadius: widget.borderRadius,
            ),
          ),
        ),
      ),
    );
  }
}

/// First viewport only. Delay is part of the vsync timeline, so background
/// tabs don't run separate timers. The card stays mounted when the wave ends.
class BiliStaggerItem extends StatefulWidget {
  final int index;
  final Widget child;
  final bool enabled;

  const BiliStaggerItem({
    super.key,
    required this.index,
    required this.child,
    this.enabled = true,
  });

  @override
  State<BiliStaggerItem> createState() => _BiliStaggerItemState();
}

class _BiliStaggerItemState extends State<BiliStaggerItem>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  Animation<double>? _progress;
  bool _checked = false;

  bool get _shouldAnimate =>
      widget.enabled &&
      widget.index >= 0 &&
      widget.index < cardStartMs.length;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = BiliMotion.reduceMotion(context);
    if (reduced && _ctrl != null) {
      _ctrl?.value = 1.0;
    }
    if (_checked) return;
    _checked = true;
    if (!_shouldAnimate || reduced) return;
    final position = Scrollable.maybeOf(context)?.position;
    if (position != null && (position.isScrollingNotifier.value ||
        (position.hasPixels && position.pixels > 0))) {
      return;
    }
    final delay = cardStartMs[widget.index];
    final total = delay + 210;
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _progress = _ctrl!.drive(CurveTween(
      curve: Interval(delay / total, 1, curve: BiliMotion.easeOut),
    ));
    _ctrl!.forward();
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = _progress;
    if (curved == null) return widget.child;
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(curved),
        transformHitTests: false,
        child: widget.child,
      ),
    );
  }
}

/// Sonner-grade stacked floating desktop toast overlay (`BiliToast.show`).
/// - Max 3 visible compact translucent pills at top-center, fast-out-slow-in
///   (`230ms easeOutExpo` enter / `150ms easeOutExit` exit).
/// - Pauses auto-dismiss while hovered; click or upward flick dismisses immediately.
class BiliToast {
  BiliToast._();

  static final List<_BiliToastEntry> _entries = [];
  static OverlayEntry? _hostOverlay;
  static final ValueNotifier<int> _revision = ValueNotifier<int>(0);
  static int _nextId = 1;

  static void show(
    BuildContext context,
    String message, {
    bool isError = false,
    IconData? icon,
    Duration duration = const Duration(milliseconds: 2400),
  }) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    final entry = _BiliToastEntry(
      id: _nextId++,
      message: trimmed,
      isError: isError,
      icon: icon,
      duration: duration,
    );
    _entries.insert(0, entry);
    if (_entries.length > 3) {
      _entries.removeRange(3, _entries.length);
    }

    if (_hostOverlay == null) {
      _hostOverlay = OverlayEntry(
        builder: (_) => const _BiliToastHost(),
      );
      overlay.insert(_hostOverlay!);
    }
    _revision.value++;
  }

  static void _remove(int id) {
    _entries.removeWhere((e) => e.id == id);
    _revision.value++;
    if (_entries.isEmpty) {
      final host = _hostOverlay;
      _hostOverlay = null;
      host?.remove();
    }
  }
}

class _BiliToastEntry {
  final int id;
  final String message;
  final bool isError;
  final IconData? icon;
  final Duration duration;

  const _BiliToastEntry({
    required this.id,
    required this.message,
    required this.isError,
    required this.icon,
    required this.duration,
  });
}

class _BiliToastHost extends StatelessWidget {
  const _BiliToastHost();

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 64,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: false,
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ValueListenableBuilder<int>(
              valueListenable: BiliToast._revision,
              builder: (context, _, _) {
                final snapshot = List<_BiliToastEntry>.of(BiliToast._entries);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final item in snapshot)
                      _BiliToastPill(
                        key: ValueKey(item.id),
                        entry: item,
                        onDismissed: () => BiliToast._remove(item.id),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _BiliToastPill extends StatefulWidget {
  final _BiliToastEntry entry;
  final VoidCallback onDismissed;

  const _BiliToastPill({
    super.key,
    required this.entry,
    required this.onDismissed,
  });

  @override
  State<_BiliToastPill> createState() => _BiliToastPillState();
}

class _BiliToastPillState extends State<_BiliToastPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final CurvedAnimation _curved;
  Timer? _autoDismissTimer;
  bool _hovered = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 230),
      reverseDuration: const Duration(milliseconds: 150),
    );
    _curved = CurvedAnimation(
      parent: _ctrl,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );
    _ctrl.forward();
    _startTimer();
  }

  void _startTimer() {
    _autoDismissTimer?.cancel();
    _autoDismissTimer = Timer(widget.entry.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (_closing || !mounted) return;
    _closing = true;
    _autoDismissTimer?.cancel();
    if (BiliMotion.reduceMotion(context)) {
      widget.onDismissed();
      return;
    }
    await _ctrl.reverse();
    if (mounted) widget.onDismissed();
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _curved.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduce = BiliMotion.reduceMotion(context);
    final accent = widget.entry.isError
        ? const Color(0xFFF85A54)
        : BiliTheme.biliPink;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AnimatedBuilder(
        animation: _curved,
        builder: (context, child) {
          final t = _curved.value;
          return Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, reduce ? 0.0 : (1.0 - t) * -14.0),
              child: Transform.scale(
                scale: reduce ? 1.0 : (0.95 + 0.05 * t),
                alignment: Alignment.topCenter,
                child: child,
              ),
            ),
          );
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) {
            _hovered = true;
            _autoDismissTimer?.cancel();
          },
          onExit: (_) {
            _hovered = false;
            if (!_closing) _startTimer();
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _dismiss,
            onVerticalDragEnd: (details) {
              if ((details.primaryVelocity ?? 0) < -100) {
                _dismiss();
              }
            },
            child: Material(
              color: Colors.transparent,
              child: AnimatedContainer(
                duration: BiliMotion.hover,
                curve: BiliMotion.easeOutExpo,
                constraints: const BoxConstraints(maxWidth: 420),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? (_hovered
                          ? const Color(0xFA2E3138)
                          : const Color(0xF025282E))
                      : (_hovered
                          ? const Color(0xFA1F2126)
                          : const Color(0xEE18191C)),
                  borderRadius: BorderRadius.circular(BiliTheme.rMd),
                  border: Border.all(
                    color: widget.entry.isError
                        ? accent.withValues(alpha: 0.45)
                        : Colors.white.withValues(alpha: 0.10),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.24),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.entry.icon ??
                          (widget.entry.isError
                              ? Icons.error_outline_rounded
                              : Icons.check_circle_rounded),
                      size: 16,
                      color: accent,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.entry.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: BiliTheme.textStyle(
                          fontSize: 12.5,
                          color: Colors.white,
                          height: 1.35,
                        ),
                      ),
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
}

/// Shared warm-up coordinator for [BiliTooltip] (Emil Kowalski Base UI pattern):
/// first tooltip waits 420ms + 125ms easeOutExpo; moving to any sibling tooltip
/// within 380ms opens at `0ms` delay & `0ms` animation for instant toolbar scanning.
class BiliTooltipCoordinator {
  BiliTooltipCoordinator._();
  static final BiliTooltipCoordinator instance = BiliTooltipCoordinator._();

  DateTime? _lastHideAt;
  VoidCallback? _activeHide;

  bool get isWarm =>
      _activeHide != null ||
      (_lastHideAt != null &&
          DateTime.now().difference(_lastHideAt!) <
              const Duration(milliseconds: 380));

  void registerActive(VoidCallback hideCurrent) {
    if (_activeHide != null && _activeHide != hideCurrent) {
      _activeHide!();
    }
    _activeHide = hideCurrent;
  }

  void notifyHidden(VoidCallback who) {
    if (_activeHide == who) {
      _activeHide = null;
    }
    _lastHideAt = DateTime.now();
  }
}

/// Origin-aware desktop tooltip with warm sibling handoff (`0ms` on consecutive hovers).
class BiliTooltip extends StatefulWidget {
  final String message;
  final Widget child;
  final bool preferBelow;

  const BiliTooltip({
    super.key,
    required this.message,
    required this.child,
    this.preferBelow = true,
  });

  @override
  State<BiliTooltip> createState() => _BiliTooltipState();
}

class _BiliTooltipState extends State<BiliTooltip>
    with SingleTickerProviderStateMixin {
  OverlayEntry? _entry;
  Timer? _waitTimer;
  late final AnimationController _ctrl;
  late final CurvedAnimation _curved;
  bool _hovered = false;
  bool _instantMode = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 125),
      reverseDuration: const Duration(milliseconds: 90),
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed) {
          _removeEntry();
        }
      });
    _curved = CurvedAnimation(
      parent: _ctrl,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );
  }

  void _onEnter() {
    if (widget.message.trim().isEmpty) return;
    _hovered = true;
    _waitTimer?.cancel();
    if (BiliTooltipCoordinator.instance.isWarm) {
      _show(instant: true);
    } else {
      _waitTimer = Timer(const Duration(milliseconds: 420), () {
        if (_hovered && mounted) _show(instant: false);
      });
    }
  }

  void _onExit() {
    _hovered = false;
    _waitTimer?.cancel();
    if (_entry == null) return;
    BiliTooltipCoordinator.instance.notifyHidden(_hideImmediate);
    if (BiliMotion.reduceMotion(context)) {
      _removeEntry();
    } else {
      _ctrl.reverse();
    }
  }

  void _hideImmediate() {
    _hovered = false;
    _waitTimer?.cancel();
    _ctrl.stop();
    _ctrl.value = 0.0;
    _removeEntry();
  }

  void _removeEntry() {
    final e = _entry;
    _entry = null;
    e?.remove();
  }

  void _show({required bool instant}) {
    if (!mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    final box = context.findRenderObject() as RenderBox?;
    if (overlay == null || box == null || !box.hasSize) return;

    BiliTooltipCoordinator.instance.registerActive(_hideImmediate);
    _removeEntry();
    _instantMode = instant || BiliMotion.reduceMotion(context);

    final targetOffset = box.localToGlobal(Offset.zero);
    final targetSize = box.size;
    final screen = MediaQuery.sizeOf(context);
    final showBelow = widget.preferBelow
        ? (targetOffset.dy + targetSize.height + 42 < screen.height)
        : (targetOffset.dy < 44);
    final centerX = targetOffset.dx + targetSize.width / 2;
    final topY = showBelow
        ? targetOffset.dy + targetSize.height + 7
        : targetOffset.dy - 34;

    _entry = OverlayEntry(
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final clampedLeft = (centerX - 110)
            .clamp(8.0, math.max(8.0, screen.width - 228))
            .toDouble();
        return Positioned(
          left: clampedLeft,
          top: topY
              .clamp(6.0, math.max(6.0, screen.height - 36))
              .toDouble(),
          width: 220,
          child: IgnorePointer(
            child: Align(
              alignment:
                  showBelow ? Alignment.topCenter : Alignment.bottomCenter,
              child: AnimatedBuilder(
                animation: _curved,
                builder: (_, child) {
                  final t = _curved.value;
                  return Opacity(
                    opacity: t.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: _instantMode ? 1.0 : (0.96 + 0.04 * t),
                      alignment: showBelow
                          ? Alignment.topCenter
                          : Alignment.bottomCenter,
                      child: child,
                    ),
                  );
                },
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xF22B2E35)
                          : const Color(0xED18191C),
                      borderRadius: BorderRadius.circular(BiliTheme.rSm),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Text(
                      widget.message,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: BiliTheme.textStyle(
                        fontSize: 11.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    overlay.insert(_entry!);
    if (_instantMode) {
      _ctrl.value = 1.0;
    } else {
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _waitTimer?.cancel();
    BiliTooltipCoordinator.instance.notifyHidden(_hideImmediate);
    _removeEntry();
    _curved.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _onEnter(),
      onExit: (_) => _onExit(),
      child: widget.child,
    );
  }
}

/// Option descriptor for [showBiliOriginMenu] & [BiliOriginMenuButton].
class BiliOriginMenuItem<T> {
  final T value;
  final String label;
  final IconData? icon;
  final bool selected;
  final bool destructive;
  final bool dividerBefore;

  const BiliOriginMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.selected = false,
    this.destructive = false,
    this.dividerBefore = false,
  });
}

/// Origin-anchored desktop menu replacing sluggish 300ms Material `showMenu` /
/// `PopupMenuButton` / `DropdownButton`. Animates `165ms easeOutExpo` enter /
/// `115ms easeOutExit` exit (`scale 0.95 -> 1.0` + subtle 4px glide + opacity)
/// anchored to the exact trigger/cursor corner, with viewport clamping & `Esc`.
Future<T?> showBiliOriginMenu<T>({
  required BuildContext context,
  required Offset anchor,
  required List<BiliOriginMenuItem<T>> items,
  double minWidth = 148,
  double maxWidth = 260,
  double maxHeight = 320,
}) {
  if (items.isEmpty) return Future<T?>.value(null);
  return Navigator.of(context, rootNavigator: true).push<T>(
    _BiliOriginMenuRoute<T>(
      anchor: anchor,
      items: items,
      minWidth: minWidth,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    ),
  );
}

class _BiliOriginMenuRoute<T> extends PopupRoute<T> with _RouteEasing<T> {
  final Offset anchor;
  final List<BiliOriginMenuItem<T>> items;
  final double minWidth;
  final double maxWidth;
  final double maxHeight;

  _BiliOriginMenuRoute({
    required this.anchor,
    required this.items,
    required this.minWidth,
    required this.maxWidth,
    required this.maxHeight,
  });

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => '关闭菜单';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 165);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 115);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final screen = MediaQuery.sizeOf(context);
    final estHeight = math.min(maxHeight, items.length * 36.0 + 14.0);
    final openUp = anchor.dy + estHeight + 12 > screen.height &&
        anchor.dy - estHeight > 12;
    final openLeft = anchor.dx + minWidth + 12 > screen.width;

    final left = (openLeft
            ? (anchor.dx - maxWidth)
                .clamp(8.0, math.max(8.0, screen.width - minWidth - 8))
            : anchor.dx.clamp(8.0, math.max(8.0, screen.width - minWidth - 8)))
        .toDouble();
    final top = (openUp
            ? (anchor.dy - estHeight)
                .clamp(8.0, math.max(8.0, screen.height - estHeight - 8))
            : anchor.dy.clamp(8.0, math.max(8.0, screen.height - estHeight - 8)))
        .toDouble();

    final origin = Alignment(
      openLeft ? 1.0 : -1.0,
      openUp ? 1.0 : -1.0,
    );
    final dyStart = openUp ? 5.0 : -5.0;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              child: _BiliOriginMenuSurface<T>(
                animation: progress,
                origin: origin,
                dyStart: dyStart,
                items: items,
                minWidth: minWidth,
                maxWidth: maxWidth,
                maxHeight: maxHeight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BiliOriginMenuSurface<T> extends StatelessWidget {
  final Animation<double> animation;
  final Alignment origin;
  final double dyStart;
  final List<BiliOriginMenuItem<T>> items;
  final double minWidth;
  final double maxWidth;
  final double maxHeight;

  const _BiliOriginMenuSurface({
    required this.animation,
    required this.origin,
    required this.dyStart,
    required this.items,
    required this.minWidth,
    required this.maxWidth,
    required this.maxHeight,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final reduce = BiliMotion.reduceMotion(context);
    final curved = animation;

    final panel = Material(
      color: Colors.transparent,
      child: Container(
        constraints: BoxConstraints(
          minWidth: minWidth,
          maxWidth: maxWidth,
          maxHeight: maxHeight,
        ),
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
        decoration: BoxDecoration(
          color: isDark ? BiliTheme.darkCard : BiliTheme.lightCanvas,
          borderRadius: BorderRadius.circular(BiliTheme.rMd),
          border: Border.all(color: theme.dividerColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.48 : 0.14),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final item in items) ...[
                if (item.dividerBefore)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Divider(height: 1, color: theme.dividerColor),
                  ),
                _BiliOriginMenuRow<T>(item: item),
              ],
            ],
          ),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: curved,
      builder: (context, child) {
        final t = curved.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: reduce
              ? child
              : Transform.translate(
                  offset: Offset(0, (1.0 - t) * dyStart),
                  child: Transform.scale(
                    scale: 0.95 + 0.05 * t,
                    alignment: origin,
                    child: child,
                  ),
                ),
        );
      },
      child: panel,
    );
  }
}

class _BiliOriginMenuRow<T> extends StatefulWidget {
  final BiliOriginMenuItem<T> item;
  const _BiliOriginMenuRow({required this.item});

  @override
  State<_BiliOriginMenuRow<T>> createState() => _BiliOriginMenuRowState<T>();
}

class _BiliOriginMenuRowState<T> extends State<_BiliOriginMenuRow<T>> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final item = widget.item;
    final fg = item.destructive
        ? const Color(0xFFE5484D)
        : (item.selected
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurface);
    final hoverBg = item.destructive
        ? const Color(0xFFE5484D).withValues(alpha: isDark ? 0.16 : 0.10)
        : (isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.black.withValues(alpha: 0.045));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).pop<T>(item.value),
        child: AnimatedContainer(
          duration: BiliMotion.resolveDuration(
            context,
            const Duration(milliseconds: 110),
          ),
          curve: BiliMotion.easeOutExpo,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: _hovered
                ? hoverBg
                : (item.selected
                    ? theme.colorScheme.primary
                        .withValues(alpha: isDark ? 0.14 : 0.08)
                    : Colors.transparent),
            borderRadius: BorderRadius.circular(BiliTheme.rSm),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item.icon != null) ...[
                Icon(item.icon, size: 15, color: fg),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BiliTheme.textStyle(
                    fontSize: 12.5,
                    fontWeight:
                        item.selected ? FontWeight.w700 : FontWeight.w400,
                    color: fg,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (item.selected) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.check_rounded,
                  size: 14,
                  color: theme.colorScheme.primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Drop-in replacement for Material `DropdownButton` / `PopupMenuButton` with
/// origin-anchored fast-out-slow-in popup menu, hover highlight, and press scale.
class BiliOriginMenuButton<T> extends StatefulWidget {
  final List<BiliOriginMenuItem<T>> items;
  final ValueChanged<T> onSelected;
  final Widget child;
  final double minWidth;
  final double maxWidth;
  final double maxHeight;
  final String? tooltip;

  const BiliOriginMenuButton({
    super.key,
    required this.items,
    required this.onSelected,
    required this.child,
    this.minWidth = 148,
    this.maxWidth = 260,
    this.maxHeight = 320,
    this.tooltip,
  });

  @override
  State<BiliOriginMenuButton<T>> createState() =>
      _BiliOriginMenuButtonState<T>();
}

class _BiliOriginMenuButtonState<T> extends State<BiliOriginMenuButton<T>> {
  Future<void> _open() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final pos = box.localToGlobal(Offset(0, box.size.height + 5));
    final picked = await showBiliOriginMenu<T>(
      context: context,
      anchor: pos,
      items: widget.items,
      minWidth: math.max(widget.minWidth, box.size.width),
      maxWidth: widget.maxWidth,
      maxHeight: widget.maxHeight,
    );
    if (picked != null && mounted) {
      widget.onSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final btn = BiliPressScale(
      onTap: _open,
      child: widget.child,
    );
    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return BiliTooltip(message: widget.tooltip!, child: btn);
    }
    return btn;
  }
}

/// Desktop hoverable link text (`#00AEEC` / `#3CC4FF` hover transition + click cursor)
/// for UP names, author links, and interactive inline metadata.
class BiliHoverLink extends StatefulWidget {
  final String text;
  final VoidCallback? onTap;
  final TextStyle? style;
  final Color? hoverColor;
  final int maxLines;
  final TextOverflow overflow;

  const BiliHoverLink({
    super.key,
    required this.text,
    this.onTap,
    this.style,
    this.hoverColor,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
  });

  @override
  State<BiliHoverLink> createState() => _BiliHoverLinkState();
}

class _BiliHoverLinkState extends State<BiliHoverLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle = widget.style ??
        BiliTheme.textStyle(
          fontSize: 12.5,
          color: theme.colorScheme.onSurfaceVariant,
        );
    final targetHover =
        widget.hoverColor ?? BiliTheme.linkColorFor(theme.brightness);
    final effectiveColor =
        (_hovered && widget.onTap != null) ? targetHover : baseStyle.color;

    Widget child = AnimatedDefaultTextStyle(
      duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
      curve: BiliMotion.easeOutExpo,
      style: baseStyle.copyWith(
        fontFamily: baseStyle.fontFamily ?? BiliTheme.fontFamily,
        fontFamilyFallback:
            baseStyle.fontFamilyFallback ?? BiliTheme.fontFallback,
        leadingDistribution: TextLeadingDistribution.even,
        color: effectiveColor,
      ),
      child: Text(
        widget.text,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
      ),
    );

    if (widget.onTap == null) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: child,
      ),
    );
  }
}
