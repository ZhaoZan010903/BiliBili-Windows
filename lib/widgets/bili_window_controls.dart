import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../core/state/app_state.dart';

/// The Flutter test runner and detached views have no native caption host.
Window? _currentWindow() {
  try {
    return WindowManager.instance.getCurrent();
  } catch (_) {
    return null;
  }
}

/// Title text and unused space form the native drag / double-click area.
/// Editable controls belong in the interactive title or the action strip.
class BiliWindowAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget title;
  final double? titleSpacing;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;
  final bool interactiveTitle;

  const BiliWindowAppBar({
    super.key,
    required this.title,
    this.titleSpacing = 0,
    this.actions = const [],
    this.bottom,
    this.interactiveTitle = false,
  });

  @override
  Size get preferredSize => Size.fromHeight(
    kToolbarHeight + (bottom?.preferredSize.height ?? 0),
  );

  @override
  Widget build(BuildContext context) {
    final window = _currentWindow();
    final titleArea = SizedBox(
      width: double.infinity,
      height: kToolbarHeight,
      child: interactiveTitle
          ? null
          : Align(alignment: Alignment.centerLeft, child: title),
    );
    return AppBar(
      titleSpacing: titleSpacing,
      centerTitle: false,
      title: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (window == null)
            titleArea
          else
            DragToMoveArea(window: window, child: titleArea),
          if (interactiveTitle)
            // Only the invisible background accepts drag events. Leave a
            // guaranteed gap between search controls and the caption buttons.
            Padding(
              padding: const EdgeInsets.only(right: 72),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 670),
                child: title,
              ),
            ),
        ],
      ),
      actionsPadding: EdgeInsets.zero,
      actions: [...actions, const BiliWindowControls()],
      bottom: bottom,
    );
  }
}

/// Shared caption for the shell and all secondary routes. The exact width also
/// defines the unobscured region beside a cinema-mode dimming layer.
class BiliWindowControls extends StatefulWidget {
  static const double width = 3 * 46;
  final VoidCallback? onWindowResized;

  const BiliWindowControls({super.key, this.onWindowResized});

  @override
  State<BiliWindowControls> createState() => _BiliWindowControlsState();
}

class _BiliWindowControlsState extends State<BiliWindowControls> {
  final Window? _window = _currentWindow();
  ListenerId? _listener;
  bool _maximized = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    final window = _window;
    if (window == null) return;
    _maximized = window.isMaximized;
    _listener = window.addListener(_onWindowEvent);
  }

  void _onWindowEvent(WindowEvent event) {
    if (!mounted) return;
    switch (event) {
      case WindowMaximizedEvent():
      case WindowRestoredEvent():
      case WindowResizedEvent():
        widget.onWindowResized?.call();
        final maximized = _window?.isMaximized ?? false;
        if (_maximized != maximized) {
          setState(() => _maximized = maximized);
        }
      default:
        break;
    }
  }

  @override
  void dispose() {
    final listener = _listener;
    if (listener != null) _window?.removeListener(listener);
    super.dispose();
  }

  void _toggleMaximize() {
    final window = _window;
    if (window == null) return;
    if (window.isMaximized) {
      window.unmaximize();
    } else {
      window.maximize();
    }
  }

  Future<void> _close() async {
    if (_closing || _window == null) return;
    _closing = true;
    try {
      await AppState.instance.flushPendingSaves();
    } finally {
      _closing = false;
      _window.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final window = _window;
    final maximize = _maximized
        ? WindowCaptionButton.unmaximize(
            brightness: brightness,
            onPressed: _toggleMaximize,
          )
        : WindowCaptionButton.maximize(
            brightness: brightness,
            onPressed: _toggleMaximize,
          );
    return SizedBox(
      width: BiliWindowControls.width,
      height: kToolbarHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Semantics(
              label: '最小化',
              child: WindowCaptionButton.minimize(
                brightness: brightness,
                onPressed: () => window?.minimize(),
              ),
            ),
          ),
          Expanded(
            child: Semantics(
              label: _maximized ? '还原窗口' : '最大化',
              child: window == null
                  ? maximize
                  : MaximizeButtonArea(window: window, child: maximize),
            ),
          ),
          Expanded(
            child: Semantics(
              label: '关闭窗口',
              child: WindowCaptionButton.close(
                brightness: brightness,
                onPressed: _close,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
