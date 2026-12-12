import 'dart:async';

import 'package:bili_windows/core/state/app_state.dart';
import 'package:bili_windows/core/utils/share_address.dart';
import 'package:bili_windows/core/utils/video_link.dart';
import 'package:bili_windows/features/player/danmaku_overlay.dart';
import 'package:bili_windows/features/player/danmaku_timeline.dart';
import 'package:bili_windows/features/player/playback_timer.dart';
import 'package:bili_windows/models/message_models.dart';
import 'package:bili_windows/models/video_models.dart';
import 'package:bili_windows/widgets/bili_comment_section.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const pages = [
  VideoPage(cid: 101, page: 1, part: '第一集', duration: 50),
  VideoPage(cid: 777, page: 2, part: '第二集', duration: 150),
];

DanmakuItem dm(int id, double time, {String text = '测试'}) => DanmakuItem(
  dmid: id,
  timeSec: time,
  text: text,
  mode: 1,
  color: 0xffffffff,
  fontSize: 25,
);

void main() {
  test(
    'mobile short links isolate the code and accept only video destinations',
    () {
      expect(
        ShareAddress.shortUrl('【分享】 https://b23.tv/abC123?share_source=copy')
            ?.toString(),
        'https://b23.tv/abC123',
      );
      for (final input in [
        'https://b23.tv.example.org/foo',
        'https://other.example/b23.tv/foo',
        'https://b23.tv:8080/foo',
        'https://b23.tv/user@host',
        'https://b23.tv/../',
      ]) {
        expect(ShareAddress.shortUrl(input), isNull);
      }
      expect(
        ShareAddress.videoDestination(
          'http://www.bilibili.com/video/av170001?p=2',
        ),
        'https://www.bilibili.com/video/av170001?p=2',
      );
      for (final url in [
        'https://www.bilibili.com@other.example/video/av1',
        'https://www.bilibili.com/account',
        'http://127.0.0.1/video/av1',
        'https://www.bilibili.com:8086/video/av1',
        'file:///video/av1',
      ]) {
        expect(ShareAddress.videoDestination(url), isNull);
      }
    },
  );

  test('season and episode links retain the episode number and timestamp', () {
    final link = ShareAddress.bangumi(
      '【正片】https://www.bilibili.com/bangumi/play/ep999?t=65',
    );
    expect((link?.episode, link?.time), (999, const Duration(seconds: 65)));
    expect(
      ShareAddress.bangumi('https://m.bilibili.com/bangumi/play/ss123')?.season,
      123,
    );
    expect(
      ShareAddress.bangumi('https://example.org/bangumi/play/ep101'),
      isNull,
    );
    expect(
      ShareAddress.bangumi('https://www.bilibili.com/bangumi/play/ep0'),
      isNull,
    );
  });
  test('a copied time link retains the part, reply and exact target video', () {
    final base = VideoCue.share('BV1xx411c7mD', part: 2);
    final url = VideoCue.atTime(
      '$base&t=1#reply5566',
      const Duration(seconds: 95),
    );
    expect(
      url,
      'https://www.bilibili.com/video/BV1xx411c7mD?p=2&t=95#reply5566',
    );
    final target = NotificationTarget.parseVideoAddress('【第二集】 $url')!;
    expect(target.bvid, 'BV1xx411c7mD');
    expect(target.rpid, 5566);
    final playback = target.cue.resolve(
      pages: pages,
      defaultCid: 101,
      duration: 200,
    );
    expect(
      (playback.cid, playback.duration, playback.start?.inSeconds),
      (777, 150, 95),
    );
    expect(
      VideoCue.share('av170001', part: 1),
      'https://www.bilibili.com/video/av170001',
    );
  });

  test(
    'native links resolve valid CIDs, clamp time and reject foreign ones',
    () {
      final cue = NotificationTarget.parseVideoAddress(
        'bilibili://video/170001?cid=777&t=3:45',
      )!.cue;
      final selected = cue.resolve(
        pages: pages,
        defaultCid: 101,
        duration: 200,
      );
      expect(
        (selected.cid, selected.start?.inSeconds, selected.missingPart),
        (777, 149, false),
      );
      for (final bad in [
        const VideoCue(cid: 666, position: Duration(seconds: 32)),
        const VideoCue(part: 100, position: Duration(seconds: 32)),
      ]) {
        final fallback = bad.resolve(
          pages: pages,
          defaultCid: 101,
          duration: 200,
        );
        expect(
          (fallback.cid, fallback.start, fallback.missingPart),
          (101, null, true),
        );
      }
      expect(
        NotificationTarget.parseVideoAddress(
          'https://other.example/video/av170001?p=2',
        ),
        isNull,
      );
    },
  );

  test(
    'link parser accepts explicit zero and rejects malformed timestamps',
    () {
      expect(VideoCue.parseTime('0'), Duration.zero);
      expect(VideoCue.parseTime('1.5'), const Duration(milliseconds: 1500));
      expect(VideoCue.parseTime('1:02:03'), const Duration(seconds: 3723));
      for (final v in [
        '-1',
        'abc',
        '1:78',
        '1:90:09',
        '1e6',
        '9999999999999999',
        'NaN',
      ]) {
        expect(VideoCue.parseTime(v), isNull);
      }
    },
  );

  test('windowing loads the actual destination after 48 minutes and prefetches at the boundary', () async {
    final windows = <(int, int, bool)>[];
    final timeline = DanmakuTimeline(
      load: (first, count, xml) async {
        windows.add((first, count, xml));
        return [];
      },
      onBatch: (_) => fail('empty segment must not clear the visible list'),
    );
    addTearDown(timeline.dispose);
    timeline.follow(const Duration(hours: 1), duration: 4500);
    await Future<void>.delayed(Duration.zero);
    for (int i = 0; i < 180; i++) {
      timeline.follow(Duration(seconds: 3600 + i));
    }
    expect(windows, [(11, 2, true)]);
    timeline.follow(const Duration(seconds: 4290));
    await Future<void>.delayed(Duration.zero);
    timeline.follow(const Duration(seconds: 4350));
    expect(windows, [(11, 2, true), (13, 1, false)]);
    timeline.follow(const Duration(seconds: 4499));
    expect(windows, hasLength(2));
    await timeline.refresh(const Duration(seconds: 4400));
    expect(windows, hasLength(3));
  });

  test('rapid seeks coalesce and expired requests cannot bleed into another episode', () async {
    final calls = <int>[];
    final replies = <Completer<List<DanmakuItem>>>[];
    final batches = <int>[];
    final timeline = DanmakuTimeline(
      load: (first, _, _) {
        calls.add(first);
        final c = Completer<List<DanmakuItem>>();
        replies.add(c);
        return c.future;
      },
      onBatch: (items) => batches.add(items.first.dmid),
    );
    for (final sec in [0, 720, 1440, 2160]) {
      timeline.follow(Duration(seconds: sec));
    }
    expect(calls, [1, 3]);
    replies.first.complete([dm(1, 0)]);
    await Future<void>.delayed(Duration.zero);
    expect(calls, [1, 3, 7]);
    timeline.dispose();
    for (final next in replies.skip(1)) {
      next.complete([dm(2, 720)]);
    }
    await Future<void>.delayed(Duration.zero);
    expect(batches, [1]);
  });

  test('refresh keeps local items, replaces known IDs, and selects the nearest time', () {
    final merged = DanmakuTimeline.merge(
      [dm(1, 1), dm(0, 1.5), dm(2, 5)],
      [dm(1, 1, text: '更新'), dm(1, 1), dm(3, 4)],
    );
    expect(merged.map((v) => v.dmid), [1, 0, 3, 2]);
    expect(merged.first.text, '更新');
    expect(DanmakuTimeline.nearest(merged, Duration.zero), 0);
    expect(DanmakuTimeline.nearest(merged, const Duration(seconds: 3)), 2);
    expect(DanmakuTimeline.nearest(merged, const Duration(seconds: 500)), 3);
    expect(DanmakuTimeline.nearest([], Duration.zero), -1);
  });

  testWidgets(
    'font preference survives a style change and updates live layout',
    (tester) async {
      expect(DanmakuFont.fromName('obsolete'), DanmakuFont.recommended);
      for (final font in DanmakuFont.values) {
        final settings = DanmakuSettings.defaults
            .copyWith(font: font)
            .copyWith(opacity: 0.8);
        expect(settings.font, DanmakuFont.fromName(font.name));
        final layout = DanmakuTypography.layout(
          item: dm(12, 0),
          cfg: settings,
          fontSize: 25,
          duplicateCount: 2,
        );
        expect(layout.fillPainter.text!.style!.fontFamily, font.family);
        expect(layout.strokePainter!.size, layout.fillPainter.size);
        layout.fillPainter.dispose();
        layout.strokePainter!.dispose();
      }
    },
  );

  testWidgets(
    'timer replacement, cancellation, single fire and end-of-episode override',
    (tester) async {
      final stops = <bool>[];
      final timer = PlaybackTimer(stops.add);
      timer.start(const Duration(minutes: 15));
      timer.start(const Duration(minutes: 30));
      await tester.pump(const Duration(minutes: 16));
      expect(stops, isEmpty);
      timer.afterEpisode();
      expect(timer.consumeCompletion(), isTrue);
      expect(timer.consumeCompletion(), isFalse);
      await tester.pump(const Duration(minutes: 30));
      expect(stops, [true]);
      timer.start(const Duration(minutes: 15));
      await tester.pump(const Duration(minutes: 15));
      expect(stops, [true, false]);
      expect(timer.active, isFalse);
      timer.start(const Duration(minutes: 15));
      timer.cancel();
      await tester.pump(const Duration(minutes: 16));
      expect(stops, hasLength(2));
      timer.start(const Duration(minutes: 15));
      timer.dispose();
      await tester.pump(const Duration(minutes: 16));
      expect(stops, hasLength(2));
    },
  );

  testWidgets(
    'narrow timer panel supports playback, live restrictions and large text',
    (tester) async {
      final timer = PlaybackTimer((_) {});
      addTearDown(timer.dispose);
      bool armed = false;
      Widget panel(bool live) => MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.35)),
            child: SizedBox(
              width: 246,
              child: PlaybackTimerPanel(
                timer: timer,
                live: live,
                onEndSelected: () {
                  armed = true;
                },
                onFeedback: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(panel(false));
      await tester.tap(find.text('30 分钟'));
      await tester.pump();
      expect(timer.interval, const Duration(minutes: 30));
      await tester.tap(find.text('播完暂停'));
      await tester.pump();
      expect((timer.atEnd, armed), (true, true));
      await tester.tap(find.text('关闭'));
      await tester.pumpWidget(panel(true));
      expect(find.text('播完暂停'), findsNothing);
      expect(timer.active, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'timestamp samples current position on click, preserving selection and focus',
    (tester) async {
      final input = TextEditingController(text: '左边选区右边');
      final focus = FocusNode();
      addTearDown(input.dispose);
      addTearDown(focus.dispose);
      var position = Duration.zero;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                Expanded(
                  child: TextField(controller: input, focusNode: focus),
                ),
                CommentTimeButton(
                  controller: input,
                  focus: focus,
                  currentPosition: () => position,
                ),
              ],
            ),
          ),
        ),
      );
      input.selection = const TextSelection(baseOffset: 4, extentOffset: 2);
      position = const Duration(seconds: 3723);
      await tester.tap(find.byTooltip('插入当前播放时间'));
      await tester.pump();
      expect(input.text, '左边 1:02:03 右边');
      expect(input.selection.baseOffset, '左边 1:02:03 '.length);
      expect(focus.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
