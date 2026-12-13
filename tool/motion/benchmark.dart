// Offline Windows release-mode scroll benchmark. No credentials, video, or HTTP.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:bili_windows/core/theme/bili_scroll.dart';
import 'package:bili_windows/core/theme/bili_theme.dart';
import 'package:bili_windows/models/video_models.dart';
import 'package:bili_windows/widgets/video_card.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

final _native = Platform.environment['BILI_BENCH_WHEEL'] == 'native';
final _scroll = _native ? ScrollController() : BiliScrollController();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      theme: BiliTheme.light(),
      home: Scaffold(
        body: LayoutBuilder(
          builder: (context, box) {
            final columns = calcVideoGridCrossAxisCount(box.maxWidth);
            return GridView.builder(
              controller: _scroll,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              scrollCacheExtent: const ScrollCacheExtent.pixels(360),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: 20,
                crossAxisSpacing: 16,
                childAspectRatio: calcVideoCardAspectRatio(
                  box.maxWidth,
                  columns,
                  horizontalPadding: 48,
                ),
              ),
              itemCount: 600,
              itemBuilder: (context, index) => VideoCard(
                video: VideoItem(
                  aid: index + 1,
                  bvid: 'offline-$index',
                  title: '哔哩哔哩桌面端 · 推荐视频卡片滚动测试 $index',
                  cover: '',
                  ownerName: '桌面体验',
                  ownerMid: 1,
                  viewCount: 165000,
                  danmakuCount: 388,
                  duration: 123,
                ),
                onTap: () {},
                onUpTap: () {},
              ),
            );
          },
        ),
      ),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) => _run());
}

Future<void> _run() async {
  final view = ui.PlatformDispatcher.instance.views.first;
  final info = <String, Object>{
    'mode': _native ? 'native' : 'smooth',
    'displayHz': view.display.refreshRate,
    'width': view.physicalSize.width,
    'height': view.physicalSize.height,
  };
  final frames = <ui.FrameTiming>[];
  SchedulerBinding.instance.addTimingsCallback(frames.addAll);
  // Build and rasterize a few rows before measuring. Wait for the engine's
  // batched timing reports at the end of each phase.
  await _scroll.animateTo(
    1300,
    duration: const Duration(seconds: 1),
    curve: Curves.linear,
  );
  await Future<void>.delayed(const Duration(milliseconds: 1300));
  frames.clear();
  await _scroll.animateTo(
    6100,
    duration: const Duration(seconds: 4),
    curve: Curves.linear,
  );
  await Future<void>.delayed(const Duration(milliseconds: 1300));
  info['linear'] = _stats(frames);
  frames.clear();
  final start = _scroll.offset;
  // Count distinct positions separately. The engine can also render frames
  // for a scrollbar or a hover without moving the actual viewport.
  final clock = Stopwatch()..start();
  var lastOffset = start;
  final measured = <int>{};
  final changes = <int>{};
  SchedulerBinding.instance.addPersistentFrameCallback((_) {
    final time = clock.elapsedMicroseconds;
    if (time >= 300000 && time < 3800000) {
      final id = ui.PlatformDispatcher.instance.frameData.frameNumber;
      measured.add(id);
      if (_scroll.offset != lastOffset) changes.add(id);
    }
    lastOffset = _scroll.offset;
  });
  for (var i = 0; i < 50; i++) {
    _scroll.position.pointerScroll(96);
    await Future<void>.delayed(const Duration(milliseconds: 80));
  }
  await Future<void>.delayed(const Duration(milliseconds: 1600));
  // FrameTiming batches can contain late reports from earlier scrollbar fades.
  // Match by frame ID instead of anchoring the window to the first report.
  final wheel = frames.where((f) => measured.contains(f.frameNumber)).toList();
  if (wheel.length < 2) throw StateError('Missing wheel frame timings');
  info['wheel'] = _stats(wheel);
  info['wheelDistance'] = _scroll.offset - start;
  info['wheelPositionChangesPerSecond'] =
      wheel.where((f) => changes.contains(f.frameNumber)).length / 3.5;
  final file = File(Platform.environment['BILI_BENCH_OUTPUT'] ?? 'motion.json');
  await file.writeAsString(
    const JsonEncoder.withIndent('  ').convert(info),
    flush: true,
  );
  exit(0);
}

Map<String, Object> _stats(List<ui.FrameTiming> frames) {
  final times = frames
      .map((f) => f.timestampInMicroseconds(ui.FramePhase.buildStart))
      .toList();
  if (times.length < 2) return {'frames': times.length};
  double p95(Iterable<int> values) {
    final sorted = values.toList()..sort();
    return sorted[((sorted.length - 1) * 0.95).round()] / 1000;
  }

  return {
    'frames': times.length,
    'framesPerSecond': (times.length - 1) * 1e6 / (times.last - times.first),
    'intervalP95Ms': p95([
      for (var i = 1; i < times.length; i++) times[i] - times[i - 1],
    ]),
    'buildP95Ms': p95(frames.map((f) => f.buildDuration.inMicroseconds)),
    'rasterP95Ms': p95(frames.map((f) => f.rasterDuration.inMicroseconds)),
  };
}
