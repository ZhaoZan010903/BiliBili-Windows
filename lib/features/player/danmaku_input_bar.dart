import 'package:material_ui/material_ui.dart';

import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../widgets/bili_icons.dart';

/// Shared desktop composer. The style picker may be a popover or a dialog.
class DanmakuInputBar extends StatelessWidget {
  const DanmakuInputBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.sending,
    required this.color,
    required this.onSend,
    required this.onStyle,
    this.styleLink,
    this.status = '',
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool sending;
  final int color;
  final VoidCallback onSend;
  final VoidCallback onStyle;
  final LayerLink? styleLink;
  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final height = 20 + 18 * scale;
    final styleButton = IconButton(
      tooltip: '弹幕样式',
      onPressed: onStyle,
      icon: Icon(
        Icons.format_color_text_rounded,
        size: 21,
        color: color == 0xFFFFFF
            ? theme.colorScheme.onSurface
            : Color(0xFF000000 | color),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: LayoutBuilder(
        builder: (context, box) {
          final showStatus =
              status.isNotEmpty && box.maxWidth >= 320 + 180 * scale;
          return Row(
            children: [
              if (showStatus) ...[
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * 0.32),
                  child: Text(
                    status,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              ValueListenableBuilder(
                valueListenable: AppState.instance.danmakuNotifier,
                builder: (context, settings, _) {
                  final toggle = settings.enabled ? '关闭弹幕 (D)' : '开启弹幕 (D)';
                  return IconButton(
                    tooltip: !showStatus && status.isNotEmpty
                        ? '$toggle\n$status'
                        : toggle,
                    onPressed: () => AppState.instance.updateDanmakuSettings(
                      settings.copyWith(enabled: !settings.enabled),
                    ),
                    icon: BiliDanmakuToggleIcon(
                      enabled: settings.enabled,
                      color: settings.enabled
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                      size: 21,
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: height,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(BiliTheme.rMd),
                  ),
                  child: Row(
                    children: [
                      if (styleLink != null)
                        CompositedTransformTarget(
                          link: styleLink!,
                          child: styleButton,
                        )
                      else
                        styleButton,
                      SizedBox(
                        height: 16,
                        child: VerticalDivider(
                          width: 1,
                          color: theme.dividerColor,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: controller,
                          focusNode: focusNode,
                          onSubmitted: (_) {
                            if (!sending) onSend();
                          },
                          style: theme.textTheme.bodyMedium,
                          textAlignVertical: TextAlignVertical.center,
                          decoration: const InputDecoration(
                            hintText: '发弹幕',
                            filled: false,
                            isDense: true,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                          ),
                        ),
                      ),
                      BiliPressScale(
                        enabled: !sending,
                        child: FilledButton(
                          onPressed: sending ? null : onSend,
                          style: FilledButton.styleFrom(
                            backgroundColor: BiliTheme.biliBlueHover,
                            minimumSize: Size(64 * scale, height),
                            shape: const RoundedRectangleBorder(),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: sending
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    semanticsLabel: '发送中',
                                  ),
                                )
                              : const Text('发送'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
