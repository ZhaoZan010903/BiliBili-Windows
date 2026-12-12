import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/format_utils.dart';

/// One timer per player. A wall-clock countdown survives a change of episode,
/// while "end of this episode" is explicitly bound to the current media.
class PlaybackTimer extends ChangeNotifier {
  final void Function(bool atEnd) onDue;
  Timer? _alarm;
  DateTime? _deadline;
  bool _atEnd = false;
  Duration? _interval;

  PlaybackTimer(this.onDue);

  bool get atEnd => _atEnd;
  Duration? get interval => _interval;
  bool get active => _atEnd || _deadline != null;
  int get remainingSeconds {
    final deadline = _deadline;
    if (deadline == null) return 0;
    return (deadline.difference(DateTime.now()).inMilliseconds / 1000)
        .ceil()
        .clamp(0, 86400);
  }

  void start(Duration duration) {
    if (duration <= Duration.zero) throw ArgumentError.value(duration);
    _alarm?.cancel();
    _atEnd = false;
    _interval = duration;
    _deadline = DateTime.now().add(duration);
    _alarm = Timer(duration, () {
      cancel();
      onDue(false);
    });
    notifyListeners();
  }

  void afterEpisode() {
    _alarm?.cancel();
    _deadline = null;
    _interval = null;
    _atEnd = true;
    notifyListeners();
  }

  bool consumeCompletion() {
    if (!_atEnd) return false;
    cancel();
    onDue(true);
    return true;
  }

  void cancel() {
    _alarm?.cancel();
    _deadline = null;
    _interval = null;
    _atEnd = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _alarm?.cancel();
    super.dispose();
  }
}

/// Only this counter repaints once a second while the settings panel is open.
class PlaybackTimerPanel extends StatelessWidget {
  final PlaybackTimer timer;
  final bool live;
  final VoidCallback onEndSelected;
  final ValueChanged<String> onFeedback;

  const PlaybackTimerPanel({
    super.key,
    required this.timer,
    required this.live,
    required this.onEndSelected,
    required this.onFeedback,
  });

  @override
  Widget build(BuildContext context) {
    const accent = BiliTheme.biliPink;
    Widget option(String label, bool selected, VoidCallback action) {
      return Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: action,
          child: AnimatedContainer(
            duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
            curve: BiliMotion.easeOutExpo,
            decoration: BoxDecoration(
              color: selected ? accent.withValues(alpha: 0.18) : Colors.white10,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: selected ? accent : Colors.transparent),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? const Color(0xFFFFA3C2) : Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.bedtime_outlined,
                size: 17,
                color: timer.active ? accent : Colors.white70,
              ),
              const SizedBox(width: 6),
              const Flexible(
                child: Text(
                  '定时暂停',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
              ),
              const SizedBox(width: 10),
              if (timer.interval != null) _CountdownLabel(timer: timer),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              option('关闭', !timer.active, () {
                timer.cancel();
                onFeedback('定时暂停已关闭');
              }),
              for (final minutes in [15, 30, 60, 90])
                option('$minutes 分钟', timer.interval?.inMinutes == minutes, () {
                  timer.start(Duration(minutes: minutes));
                  onFeedback('$minutes 分钟后暂停播放');
                }),
              if (!live)
                option('播完暂停', timer.atEnd, () {
                  timer.afterEpisode();
                  onEndSelected();
                  onFeedback('本集播完后暂停，不再自动连播');
                }),
            ],
          ),
        ],
      ),
    );
  }
}

class _CountdownLabel extends StatefulWidget {
  final PlaybackTimer timer;
  const _CountdownLabel({required this.timer});
  @override
  State<_CountdownLabel> createState() => _CountdownLabelState();
}

class _CountdownLabelState extends State<_CountdownLabel> {
  late final Timer _ticker;
  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
    FormatUtils.formatDuration(widget.timer.remainingSeconds),
    style: const TextStyle(
      color: Color(0xFFFFA3C2),
      fontSize: 14,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
  );
}
