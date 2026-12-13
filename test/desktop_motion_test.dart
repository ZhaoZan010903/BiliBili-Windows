import 'dart:math' as math;

import 'package:bili_windows/core/state/app_state.dart';
import 'package:bili_windows/core/theme/bili_motion.dart';
import 'package:bili_windows/core/theme/bili_scroll.dart';
import 'package:bili_windows/features/player/bili_progress_bar.dart';
import 'package:bili_windows/features/player/danmaku_overlay.dart';
import 'package:bili_windows/models/video_models.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _list(ScrollController scroll, {bool reduced = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: ListView.builder(
        controller: scroll,
        itemCount: 100,
        itemExtent: 54,
        itemBuilder: (context, i) => Text('Row $i'),
      ),
    ),
  );
}

void main() {
  testWidgets('wheel distance depends on elapsed time, not refresh rate', (
    tester,
  ) async {
    final scroll = BiliScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(_list(scroll));
    for (final hz in [60, 90, 120, 144, 165, 240]) {
      scroll.jumpTo(0);
      scroll.position.pointerScroll(240);
      await tester.pump();
      var elapsed = 0;
      while (elapsed < 100000) {
        final dt = math.min((1e6 / hz).round(), 100000 - elapsed);
        await tester.pump(Duration(microseconds: dt));
        elapsed += dt;
      }
      expect(scroll.offset, closeTo(240 * (1 - math.exp(-2.52)), 0.001));
      await tester.pumpAndSettle();
      expect(scroll.offset, 240);
      expect(scroll.position.isScrollingNotifier.value, isFalse);
    }
  });

  testWidgets(
    'wheel bursts accumulate, reverse immediately and yield to a jump',
    (tester) async {
      final scroll = BiliScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(_list(scroll));
      final pointer = TestPointer(4, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(const Offset(200, 200)));
      for (var i = 0; i < 4; i++) {
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, 90)));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 24));
      final partial = scroll.offset;
      expect(partial, inExclusiveRange(100, 360));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -60)));
      await tester.pump(const Duration(milliseconds: 8));
      expect(scroll.offset, lessThan(partial));
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(partial - 60, 0.001));

      scroll.position.pointerScroll(9000);
      await tester.pumpAndSettle();
      expect(scroll.offset, scroll.position.maxScrollExtent);
      scroll.position.pointerScroll(-500);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 18));
      scroll.jumpTo(345);
      await tester.pumpAndSettle();
      expect(scroll.offset, 345);
      scroll.position.pointerScroll(-120);
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion and the local wheel preference both bypass smoothing',
    (tester) async {
      final scroll = BiliScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(_list(scroll, reduced: true));
      scroll.position.pointerScroll(120);
      expect(scroll.offset, 120);
      await tester.pumpWidget(_list(scroll));
      final settings = AppState.instance;
      await settings.setSmoothWheel(false);
      addTearDown(() => settings.setSmoothWheel(true));
      scroll.position.pointerScroll(60);
      expect(scroll.offset, 180);
      expect(scroll.position.isScrollingNotifier.value, isFalse);
    },
  );

  test(
    'motion settings persist independently from theme and font size',
    () async {
      SharedPreferences.setMockInitialValues({});
      final settings = AppState.instance;
      await settings.initLocal();
      await settings.setSmoothWheel(false);
      await settings.setReduceMotion(true);
      await settings.initLocal();
      expect(settings.themeNotifier.value.reduceMotion, isTrue);
      expect(settings.smoothWheel, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('smooth_wheel'), isFalse);
      expect(prefs.getBool('reduce_motion'), isTrue);
      await settings.setSmoothWheel(true);
      await settings.setReduceMotion(false);
    },
  );

  testWidgets(
    'quick primary click shows feedback immediately and activates once',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: BiliPressScale(
              onTap: () => taps++,
              child: const SizedBox(width: 140, height: 50),
            ),
          ),
        ),
      );
      final button = find.byType(BiliPressScale);
      double target() =>
          tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;
      await tester.tap(button, kind: PointerDeviceKind.mouse);
      expect(taps, 1);
      await tester.pump();
      expect(target(), lessThan(1));
      await tester.pump(BiliMotion.pressDown);
      await tester.pumpAndSettle();
      expect(target(), 1);
      final secondary = await tester.startGesture(
        tester.getCenter(button),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();
      expect(target(), 1);
      await secondary.up();
      final drag = await tester.startGesture(tester.getCenter(button));
      await drag.moveBy(const Offset(90, 0));
      await tester.pump();
      expect(target(), 1);
      await drag.cancel();
      expect(taps, 1);
    },
  );

  testWidgets('grid entry leaves the original child mounted', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: BiliStaggerItem(index: 5, child: Text('card'))),
    );
    final element = tester.element(find.text('card'));
    await tester.pump(const Duration(milliseconds: 155));
    await tester.pumpAndSettle();
    expect(tester.element(find.text('card')), same(element));
  });

  testWidgets('reversing a route mid-entry keeps its visual progress', (
    tester,
  ) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: key, home: const SizedBox()),
    );
    key.currentState!.push(
      BiliPageRoute<void>(builder: (_) => const Text('detail')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 65));
    final detail = find.text('detail');
    final x = tester.getTopLeft(detail).dx;
    key.currentState!.pop();
    await tester.pump();
    expect(tester.getTopLeft(detail).dx, closeTo(x, 0.01));
    await tester.pumpAndSettle();
    expect(detail, findsNothing);
  });

  testWidgets('sparse danmaku stops scheduling frames and wakes near its cue', (
    tester,
  ) async {
    final position = ValueNotifier(Duration.zero);
    final playing = ValueNotifier(true);
    addTearDown(position.dispose);
    addTearDown(playing.dispose);
    final key = GlobalKey<DanmakuOverlayState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 540,
            height: 270,
            child: DanmakuOverlay(
              key: key,
              danmakus: const [
                DanmakuItem(
                  timeSec: 20,
                  mode: 5,
                  fontSize: 25,
                  color: 0xFFFFFFFF,
                  text: '弹幕',
                  dmid: 42,
                ),
              ],
              positionNotifier: position,
              playingNotifier: playing,
              settings: DanmakuSettings.defaults,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    position.value = const Duration(seconds: 19);
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    position.value = const Duration(milliseconds: 19990);
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    position.value = const Duration(seconds: 20);
    await tester.pump(const Duration(milliseconds: 16));
    expect(key.currentState!.handleCanvasTap(const Offset(270, 20)), isTrue);
    position.value = const Duration(seconds: 50);
    await tester.pumpAndSettle();
    expect(key.currentState!.isInspecting, isFalse);
  });

  testWidgets('progress updates reuse the same bar and waveform painters', (
    tester,
  ) async {
    final pos = ValueNotifier(Duration.zero);
    final buffer = ValueNotifier(Duration.zero);
    final duration = ValueNotifier(const Duration(seconds: 60));
    addTearDown(pos.dispose);
    addTearDown(buffer.dispose);
    addTearDown(duration.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: BiliProgressBar(
            positionNotifier: pos,
            durationNotifier: duration,
            bufferedNotifier: buffer,
            highEnergyCurve: const [0.1, 0.6, 0.4, 0.9],
            onSeek: (_) {},
          ),
        ),
      ),
    );
    final paints = find.descendant(
      of: find.byType(BiliProgressBar),
      matching: find.byType(CustomPaint),
    );
    final before = tester.widgetList<CustomPaint>(paints).toList();
    expect(before.length, greaterThanOrEqualTo(2));
    pos.value = const Duration(seconds: 20);
    buffer.value = const Duration(seconds: 40);
    await tester.pump();
    expect(tester.widgetList<CustomPaint>(paints), orderedEquals(before));
  });
}
