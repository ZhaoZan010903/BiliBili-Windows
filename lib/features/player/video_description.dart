import 'package:material_ui/material_ui.dart';

import '../../core/theme/bili_motion.dart';

/// Line count depends on the available width, explicit breaks and text scale.
class VideoDescription extends StatefulWidget {
  const VideoDescription({super.key, required this.text});
  final String text;

  @override
  State<VideoDescription> createState() => _VideoDescriptionState();
}

class _VideoDescriptionState extends State<VideoDescription> {
  static const _previewLines = 3;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(height: 1.55);
    return LayoutBuilder(
      builder: (context, box) {
        final measure = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.localeOf(context),
          maxLines: _previewLines,
        )..layout(maxWidth: box.maxWidth);
        final canExpand = measure.didExceedMaxLines;
        measure.dispose();
        return AnimatedSize(
          duration: BiliMotion.resolveDuration(context, BiliMotion.panel),
          curve: BiliMotion.easeOutExpo,
          alignment: Alignment.topLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                widget.text,
                maxLines: _expanded ? null : _previewLines,
                style: style,
              ),
              if (canExpand)
                TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(_expanded ? '收起简介' : '展开简介'),
                ),
            ],
          ),
        );
      },
    );
  }
}
