import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/semantics.dart';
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
  static const Curve popOut = Cubic(0.20, 1.18, 0.32, 1.0);

  static const Duration press = Duration(milliseconds: 140);
  static const Duration popoverEnter = Duration(milliseconds: 180);
  static const Duration popoverExit = Duration(milliseconds: 140);
  static const Duration hover = Duration(milliseconds: 160);
  static const Duration route = Duration(milliseconds: 200);
  static const Duration navIcon = Duration(milliseconds: 220);
  static const Duration panel = Duration(milliseconds: 220);
  static const Duration drawer = Duration(milliseconds: 260);
  static const Duration holdGrace = Duration(milliseconds: 180);
  static const Duration holdTriple = Duration(milliseconds: 1600);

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

/// Cohesive Emil-grade modal dialog helper (`180ms` enter / `140ms` exit,
/// centered `0.95 -> 1.0` scale + fade `BiliMotion.easeOut`; pure fade on reduced-motion).
Future<T?> showBiliDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color barrierColor = const Color(0x88000000),
  String? barrierLabel,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel ?? '关闭弹窗',
    barrierColor: barrierColor,
    transitionDuration: BiliMotion.popoverEnter,
    pageBuilder: (ctx, _, _) => builder(ctx),
    transitionBuilder: (ctx, animation, _, child) {
      final reduce = BiliMotion.reduceMotion(ctx);
      final curved = CurvedAnimation(
        parent: animation,
        curve: BiliMotion.easeOut,
        reverseCurve: BiliMotion.easeOut,
      );
      if (reduce) {
        return FadeTransition(opacity: curved, child: child);
      }
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Crisp desktop route transition (200ms easeOut opacity + subtle 1.8% horizontal slide;
/// pure fade when reduced-motion is active).
class BiliPageRoute<T> extends PageRouteBuilder<T> {
  final WidgetBuilder builder;

  BiliPageRoute({
    required this.builder,
    super.settings,
  }) : super(
          transitionDuration: BiliMotion.route,
          reverseTransitionDuration: const Duration(milliseconds: 160),
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final reduce = BiliMotion.reduceMotion(context);
            final curved = CurvedAnimation(
              parent: animation,
              curve: BiliMotion.easeOut,
              reverseCurve: BiliMotion.easeOut,
            );
            if (reduce) {
              return FadeTransition(opacity: curved, child: child);
            }
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.018, 0),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        );
}

/// Tactile press scale (0.965) for interactive buttons & chips.
/// When [onTap], [onLongPressStart], and [onLongPressEnd] are all null, uses a
/// passive [Listener] so wrapping Material buttons never creates a double gesture-arena conflict.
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

  void _setPressed(bool value) {
    if (!widget.enabled || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = BiliMotion.reduceMotion(context);
    final scaledChild = AnimatedScale(
      scale: (_pressed && !reduce) ? widget.pressedScale : 1.0,
      duration: BiliMotion.resolveDuration(context, BiliMotion.press),
      curve: BiliMotion.easeOut,
      child: widget.child,
    );

    final passiveOnly = widget.onTap == null &&
        widget.onLongPressStart == null &&
        widget.onLongPressEnd == null;

    if (passiveOnly) {
      return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _setPressed(true),
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: scaledChild,
      );
    }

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
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: _focused
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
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

/// Origin-aware popover transition: scales from 0.95 -> 1.0 (never 0) with opacity,
/// anchored at the trigger's alignment. Unmounts its subtree completely when hidden
/// and caches its [CurvedAnimation] in State (zero listener leaks).
class BiliOriginPopover extends StatefulWidget {
  final bool visible;
  final Alignment origin;
  final Widget? child;
  final WidgetBuilder? builder;

  const BiliOriginPopover({
    super.key,
    required this.visible,
    required this.origin,
    this.child,
    this.builder,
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
      curve: BiliMotion.easeOut,
      reverseCurve: BiliMotion.easeOut,
    );
    _scale = Tween<double>(begin: 0.95, end: 1.0).animate(_curved);
  }

  @override
  void didUpdateWidget(covariant BiliOriginPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible == oldWidget.visible) return;
    final reduce = BiliMotion.reduceMotion(context);
    if (widget.visible) {
      if (!_mountedChild) {
        setState(() => _mountedChild = true);
      }
      if (reduce) {
        _ctrl.value = 1.0;
      } else {
        _ctrl.forward();
      }
    } else {
      if (reduce) {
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
                  : ScaleTransition(
                      alignment: widget.origin,
                      scale: _scale,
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
      reverseDuration: const Duration(milliseconds: 180),
    )
      ..addListener(notifyListeners)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_triggered) {
          _triggered = true;
          _burstGeneration++;
          notifyListeners();
          onTripleTriggered();
          _resetTimer?.cancel();
          _resetTimer = Timer(const Duration(milliseconds: 280), () {
            if (_holdCtrl.value > 0) {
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
        _holdCtrl.animateBack(0, curve: BiliMotion.easeOut);
      }
      if (isTapUp && !fromKeyboard && progress < 0.08) {
        onShortTapLike?.call();
      }
    }
  }

  @override
  void dispose() {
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
  Timer? _staggerTimer;
  int _lastBurstGen = 0;
  bool _localPressed = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _popCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _burstCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    );
    _thanksCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    );
    _lastBurstGen = widget.tripleController?.burstGeneration ?? 0;
    widget.tripleController?.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant BiliTripleSyncButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tripleController != widget.tripleController) {
      oldWidget.tripleController?.removeListener(_onControllerChanged);
      _lastBurstGen = widget.tripleController?.burstGeneration ?? 0;
      widget.tripleController?.addListener(_onControllerChanged);
    }
    // Avoid double-popping when active flips inside an ongoing triple-like burst!
    final tripleBurstPending = (widget.tripleController != null &&
            widget.tripleController!.burstGeneration != _lastBurstGen) ||
        _burstCtrl.isAnimating ||
        (_staggerTimer?.isActive ?? false);
    if (!oldWidget.active && widget.active && mounted && !tripleBurstPending) {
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
    final listenables = <Listenable>[
      _popCtrl,
      _burstCtrl,
      _flipCtrl,
      _thanksCtrl,
      ?ctrl,
    ];

    Widget interactive = RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge(listenables),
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
                      fontSize: 13.5,
                      fontWeight:
                          isHighlighted ? FontWeight.w600 : FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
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
              _playSinglePop();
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
