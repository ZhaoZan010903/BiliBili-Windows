import 'dart:math' as math;

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../state/app_state.dart';
import 'motion_samples.dart';

/// Only customize resolved wheel signals. Flutter still owns nested scrolling,
/// Shift+wheel, trackpad pan/zoom, scrollbars, drag gestures and accessibility.
class BiliScrollController extends ScrollController {
  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _WheelPosition(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    debugLabel: debugLabel,
  );
}

class _WheelPosition extends ScrollPositionWithSingleContext {
  _WheelPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    super.initialPixels,
    super.keepScrollOffset,
    super.debugLabel,
  });

  bool get smooth {
    final element = context.storageContext;
    if (!element.mounted || !AppState.instance.smoothWheel) return false;
    return !(element
            .getInheritedWidgetOfExactType<MediaQuery>()
            ?.data
            .disableAnimations ??
        false);
  }

  @override
  void pointerScroll(double delta) {
    if (delta == 0 || !smooth || outOfRange) {
      super.pointerScroll(delta);
      return;
    }
    final current = activity;
    // Accumulate notches in the same direction. Reversing immediately discards
    // the untravelled distance, even in a long burst of wheel events.
    final base =
        current is _WheelActivity && (current.target - pixels) * delta > 0
        ? current.target
        : pixels;
    final target = (base + delta).clamp(minScrollExtent, maxScrollExtent);
    if (current is _WheelActivity) {
      current.target = target;
    } else if (target != pixels) {
      beginActivity(_WheelActivity(this, target));
    } else {
      return;
    }
    updateUserScrollDirection(
      delta > 0 ? ScrollDirection.reverse : ScrollDirection.forward,
    );
  }
}

/// One ticker for the whole burst. Replacing the activity (seek, drag, hold,
/// jumpTo, or detach) cancels it through the usual ScrollPosition lifecycle.
class _WheelActivity extends ScrollActivity {
  _WheelActivity(_WheelPosition position, this.target) : super(position) {
    _ticker = position.context.vsync.createTicker(_tick)..start();
  }

  late final Ticker _ticker;
  double target;
  Duration _previous = Duration.zero;

  @override
  bool get shouldIgnorePointer => false;
  @override
  bool get isScrolling => true;
  @override
  double get velocity => 0; // Don't hand wheel momentum to a new drag.

  void _tick(Duration elapsed) {
    final position = delegate as _WheelPosition;
    final seconds =
        (elapsed - _previous).inMicroseconds / Duration.microsecondsPerSecond;
    _previous = elapsed;
    target = target.clamp(position.minScrollExtent, position.maxScrollExtent);
    final remaining =
        (target - position.pixels) * math.exp(-wheelDecay * seconds);
    final done = remaining.abs() < 0.5 || !position.smooth;
    final over = position.setPixels(done ? target : target - remaining);
    if (_ticker.isActive && (done || over != 0)) position.goBallistic(0);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
