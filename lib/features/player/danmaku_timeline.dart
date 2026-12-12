import 'dart:async';

import '../../core/api/video_api.dart';
import '../../models/video_models.dart';

typedef SegmentLoader = Future<List<DanmakuItem>> Function(
  int firstSegment,
  int count,
  bool allowXmlFallback,
);

/// Six-minute segments are loaded in pairs. Seeking directly to an hour into
/// a video does not require downloading the previous hour of comments.
class DanmakuTimeline {
  static const _span = 720;
  final SegmentLoader load;
  final void Function(List<DanmakuItem>) onBatch;
  final _seen = <int>{};
  final _pending = <int, Future<int>>{};
  bool _disposed = false;
  bool _first = true;
  int _lastSecond = -1;
  int _duration = 0;
  int? _queued;

  DanmakuTimeline({required this.load, required this.onBatch});

  factory DanmakuTimeline.forVideo({
    required int aid,
    required int cid,
    required void Function(List<DanmakuItem>) onBatch,
  }) => DanmakuTimeline(
    load: (first, count, fallback) => VideoApi.fetchDanmakuSegments(
      aid: aid,
      cid: cid,
      firstSegment: first,
      segmentCount: count,
      allowXmlFallback: fallback,
    ),
    onBatch: onBatch,
  );

  void dispose() {
    _disposed = true;
    _queued = null;
  }

  void follow(Duration position, {int duration = 0}) {
    if (duration > 0) _duration = duration;
    final sec = position.inSeconds;
    if (_disposed || sec < 0 || sec == _lastSecond) return;
    _lastSecond = sec;
    final window = sec ~/ _span;
    _queued = null;
    _schedule(window);
    if (sec % _span >= _span - 30) _schedule(window + 1);
  }

  void _schedule(int window) {
    if (_seen.contains(window) ||
        _pending.containsKey(window) ||
        (_duration > 0 && window * _span >= _duration)) {
      return;
    }
    // Rapid scrubbing keeps just the most recent destination queued.
    if (_pending.length >= 2) {
      _queued ??= window;
      return;
    }
    unawaited(_request(window));
  }

  Future<int> refresh(Duration position) =>
      _request(position.inSeconds ~/ _span);

  Future<int> _request(int window) {
    if (_disposed) return Future.value(0);
    return _pending.putIfAbsent(
      window,
      () => _fetch(window).whenComplete(() {
        _pending.remove(window);
        final queued = _queued;
        _queued = null;
        if (!_disposed && queued != null) _schedule(queued);
      }),
    );
  }

  Future<int> _fetch(int window) async {
    final fallback = _first;
    _first = false;
    final count = _duration > 0 && _duration - window * _span <= 360 ? 1 : 2;
    try {
      final items = await load(1 + 2 * window, count, fallback);
      if (_disposed) return 0;
      // An empty window can be legitimate. Do not retry it every second.
      _seen.add(window);
      if (items.isNotEmpty) onBatch(items);
      return items.length;
    } on Exception {
      _seen.add(window);
      return 0;
    }
  }

  /// Linear merge of sorted batches. Keep freshly sent local entries without
  /// server IDs, and let refreshed copies of known server IDs replace old ones.
  static List<DanmakuItem> merge(
    List<DanmakuItem> current,
    List<DanmakuItem> batch,
  ) {
    if (batch.isEmpty) return current;
    final ids = <int>{};
    final fresh = batch.where((d) => d.dmid <= 0 || ids.add(d.dmid)).toList();
    if (current.isEmpty) return fresh;
    final result = <DanmakuItem>[];
    var j = 0;
    for (final item in current) {
      if (ids.contains(item.dmid)) continue;
      while (j < fresh.length && fresh[j].timeSec < item.timeSec) {
        result.add(fresh[j++]);
      }
      result.add(item);
    }
    return result..addAll(fresh.skip(j));
  }

  static int nearest(List<DanmakuItem> sorted, Duration pos) {
    if (sorted.isEmpty) return -1;
    final time = pos.inMilliseconds / 1000;
    var low = 0;
    var high = sorted.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (sorted[mid].timeSec < time) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    if (low == 0) return 0;
    if (low == sorted.length ||
        time - sorted[low - 1].timeSec < sorted[low].timeSec - time) {
      return low - 1;
    }
    return low;
  }
}
