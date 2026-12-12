import 'dart:ui' as ui;

import 'package:bili_windows/core/state/app_state.dart';
import 'package:bili_windows/features/player/bili_progress_bar.dart';
import 'package:bili_windows/features/player/bili_video_player.dart';
import 'package:bili_windows/features/player/danmaku_overlay.dart';
import 'package:bili_windows/models/video_models.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _sample = DanmakuItem(
  timeSec: 0,
  mode: 5,
  fontSize: 25,
  color: 0xFFFFFFFF,
  text: '前方高能 2333',
  dmid: 42,
);

Future<bool> _hasVisiblePixels(WidgetTester tester, GlobalKey canvasKey) async {
  final layer = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(canvasKey),
  );
  return (await tester.runAsync(() async {
    final image = await layer.toImage();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      for (var i = 3; i < bytes!.lengthInBytes; i += 4) {
        if (bytes.getUint8(i) != 0) return true;
      }
      return false;
    } finally {
      image.dispose();
    }
  }))!;
}

void main() {
  const defaults = DanmakuSettings.defaults;

  test(
    'danmaku respects standard and small sizes and bounded screen scaling',
    () {
      expect(DanmakuTypography.fontSize(25, 960, defaults), 25);
      expect(DanmakuTypography.fontSize(18, 960, defaults), 18);
      final follow = defaults.copyWith(followScreenScale: true);
      expect(DanmakuTypography.fontSize(25, 480, follow), 17.5);
      expect(DanmakuTypography.fontSize(25, 1920, follow), 35);
      expect(DanmakuTypography.fontSize(36, 1920, follow), 48);
      expect(DanmakuTypography.outlineColor(0xFF111111), Colors.white);
      expect(DanmakuTypography.outlineColor(0xFFFFFFFF), Colors.black);
    },
  );

  testWidgets('bundled Chinese font and duplicate count share stroke metrics', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final font = FontLoader(DanmakuTypography.family)
        ..addFont(rootBundle.load('assets/fonts/NotoSansSC.ttf'));
      await font.load();
    });
    for (final effect in [0, 1, 2]) {
      for (final bold in [true, false]) {
        final cfg = defaults.copyWith(boldFont: bold, strokeStyle: effect);
        final painters = DanmakuTypography.layout(
          item: _sample,
          cfg: cfg,
          fontSize: 25,
          duplicateCount: 23,
        );
        try {
          expect(painters.fillPainter.text!.toPlainText(), '前方高能 2333 ×23');
          if (effect == 1) {
            expect(painters.strokePainter, isNull);
          } else {
            expect(painters.strokePainter!.size, painters.fillPainter.size);
          }
        } finally {
          painters.strokePainter?.dispose();
          painters.fillPainter.dispose();
        }
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 300,
                child: DanmakuStylePreview(settings: cfg, playerWidth: 960),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('live overlay sleeps when idle and never renders BAS code', (
    tester,
  ) async {
    final key = GlobalKey();
    final controller = DanmakuController();
    final position = ValueNotifier(Duration.zero);
    final playing = ValueNotifier(true);
    addTearDown(controller.dispose);
    addTearDown(position.dispose);
    addTearDown(playing.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 180,
            child: RepaintBoundary(
              key: key,
              child: DanmakuOverlay(
                isLive: true,
                controller: controller,
                danmakus: const [],
                positionNotifier: position,
                playingNotifier: playing,
                settings: defaults.copyWith(blockAdvanced: false),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 1),
    );
    controller.addInstantDanmaku(
      const DanmakuItem(
        timeSec: 0,
        mode: 9,
        fontSize: 12,
        color: 0xFFFFFFFF,
        text: 'def text t { content = "unexpected" }',
      ),
    );
    await tester.pump();
    expect(await _hasVisiblePixels(tester, key), isFalse);
    controller.addInstantDanmaku(_sample);
    await tester.pump();
    expect(await _hasVisiblePixels(tester, key), isTrue);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 6),
    );
    expect(await _hasVisiblePixels(tester, key), isFalse);
  });

  testWidgets('last fixed danmaku leaves no pixels after expiration', (
    tester,
  ) async {
    final key = GlobalKey();
    final pos = ValueNotifier(Duration.zero);
    final playing = ValueNotifier(true);
    addTearDown(pos.dispose);
    addTearDown(playing.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 180,
            child: RepaintBoundary(
              key: key,
              child: DanmakuOverlay(
                danmakus: const [_sample],
                positionNotifier: pos,
                playingNotifier: playing,
                settings: defaults,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(await _hasVisiblePixels(tester, key), isTrue);
    for (int second = 1; second <= 5; second++) {
      pos.value = Duration(seconds: second);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(await _hasVisiblePixels(tester, key), isFalse);
  });

  testWidgets('inspection uses the parent like state and dismisses on seek', (
    tester,
  ) async {
    final key = GlobalKey<DanmakuOverlayState>();
    final pos = ValueNotifier(Duration.zero);
    final playing = ValueNotifier(true);
    addTearDown(pos.dispose);
    addTearDown(playing.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 540,
            height: 270,
            child: DanmakuOverlay(
              key: key,
              danmakus: const [_sample],
              positionNotifier: pos,
              playingNotifier: playing,
              settings: defaults,
              likedDanmakuIds: const {42},
              onLikeDanmaku: (_) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(key.currentState!.handleCanvasTap(const Offset(270, 20)), isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('已赞'), findsOneWidget);
    pos.value = const Duration(seconds: 10);
    await tester.pump();
    expect(find.text('已赞'), findsNothing);
    expect(key.currentState!.isInspecting, isFalse);
  });

  test('full-featured web player only embeds input when there is room', () {
    final player = BiliVideoPlayer(
      title: '测试',
      isWebFullscreen: true,
      qualities: const [VideoQualityOption(qn: 80, description: '1080P 高码率')],
      chapters: const [VideoChapterPoint(fromSec: 0, toSec: 30, content: '章节')],
      subtitleTracks: const [
        SubtitleTrackInfo(id: 1, lan: 'zh', lanDoc: '中文', subtitleUrl: ''),
      ],
      hasPrevEpisode: true,
      hasNextEpisode: true,
      episodes: const [(title: '1', subtitle: ''), (title: '2', subtitle: '')],
      onSelectEpisode: (_) {},
      onTogglePip: () {},
      onToggleWebFullscreen: (_) {},
      onToggleWidescreen: (_) {},
      onSendDanmaku: (_, _, _) async {},
    );
    for (final width in [460.0, 569.0, 570.0, 680.0, 840.0, 960.0, 1280.0]) {
      final layout = PlayerBarLayout(player, width);
      final reserved =
          (layout.compact ? 16 : 24) +
          (layout.compact ? (layout.narrow ? 7 : 8) * 32 : 12 * 34) +
          layout.timeWidth +
          layout.qualityWidth +
          layout.buttonWidth * (layout.compact ? 1 : 2) +
          layout.speedWidth +
          layout.chapterWidth +
          (layout.showInput ? 222 : 0);
      expect(reserved, lessThanOrEqualTo(width), reason: 'width $width');
    }
    expect(PlayerBarLayout(player, 460).showInput, isFalse);
    expect(PlayerBarLayout(player, 1280).showInput, isTrue);
  });

  testWidgets(
    'switching media cancels a drag without seeking in the next video',
    (tester) async {
      final pos = ValueNotifier(Duration.zero);
      final duration = ValueNotifier(const Duration(seconds: 120));
      final buffer = ValueNotifier(Duration.zero);
      addTearDown(pos.dispose);
      addTearDown(duration.dispose);
      addTearDown(buffer.dispose);
      final dragging = <bool>[];
      final seeks = <Duration>[];
      Widget build(String id) => MaterialApp(
        home: Center(
          child: SizedBox(
            width: 480,
            child: BiliProgressBar(
              mediaKey: id,
              positionNotifier: pos,
              bufferedNotifier: buffer,
              durationNotifier: duration,
              highEnergyCurve: const [0.1, 0.8, 0.5, 0.3],
              onSeek: seeks.add,
              onScrubStateChanged: dragging.add,
            ),
          ),
        ),
      );
      await tester.pumpWidget(build('first'));
      final drag = await tester.startGesture(
        tester.getCenter(find.byType(BiliProgressBar)),
      );
      await drag.moveBy(const Offset(72, 0));
      await tester.pump();
      expect(dragging, [true]);
      await tester.pumpWidget(build('next'));
      await drag.up();
      await tester.pumpAndSettle();
      expect(dragging, [true, false]);
      expect(seeks, isEmpty);
    },
  );
}
