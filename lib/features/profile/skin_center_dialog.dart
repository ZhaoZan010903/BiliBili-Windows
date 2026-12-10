import 'package:material_ui/material_ui.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_skins.dart';
import '../../widgets/bili_icons.dart';

class SkinCenterDialog extends StatefulWidget {
  const SkinCenterDialog({super.key});

  static Future<void> show(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    return showBiliDialog<void>(
      context: context,
      builder: (_) => const SkinCenterDialog(),
    );
  }

  @override
  State<SkinCenterDialog> createState() => _SkinCenterDialogState();
}

class _SkinCenterDialogState extends State<SkinCenterDialog> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxDialogHeight = MediaQuery.sizeOf(context).height * 0.85;

    return ValueListenableBuilder<ThemePreference>(
      valueListenable: AppState.instance.themeNotifier,
      builder: (context, _, _) {
        final state = AppState.instance;
        final activeSkin = state.skin;

        return Dialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 580,
              maxHeight: maxDialogHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      BiliHangerIcon(
                        color: theme.colorScheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          '个性装扮 · 主题皮肤',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        icon: const Icon(Icons.close, size: 19),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: Scrollbar(
                      controller: _scrollController,
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        padding: const EdgeInsets.only(right: 4),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                childAspectRatio: 1.65,
                              ),
                              itemCount: BiliSkins.all.length,
                              itemBuilder: (context, index) {
                                final s = BiliSkins.all[index];
                                final selected = s.id == activeSkin.id;
                                return BiliPressScale(
                                  onTap: () => state.setSkin(s),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: selected
                                            ? s.primary
                                            : theme.dividerColor,
                                        width: selected ? 2 : 1,
                                      ),
                                      color: s.isDark
                                          ? const Color(0xFF1E2023)
                                          : Colors.white,
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          height: 34,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: s.bannerGradient,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 14,
                                                height: 14,
                                                decoration: BoxDecoration(
                                                  color: s.primary,
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Colors.white,
                                                    width: 1.5,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  s.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              if (selected)
                                                const Icon(
                                                  Icons.check_circle,
                                                  color: Colors.white,
                                                  size: 16,
                                                ),
                                            ],
                                          ),
                                        ),
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 8,
                                            ),
                                            child: Text(
                                              s.subtitle,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: s.isDark
                                                    ? const Color(0xFFA2A7AE)
                                                    : const Color(0xFF61666D),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 16),
                            const Divider(),
                            const SizedBox(height: 8),
                            SwitchListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                '沉浸主题色顶栏',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              subtitle: Text(
                                activeSkin.isDark
                                    ? '深色皮肤固定为护眼暗色顶栏'
                                    : '类似手机 B 站顶栏，启用皮肤主题渐变色',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              value: state.coloredHeader,
                              onChanged: activeSkin.isDark
                                  ? null
                                  : (v) => state.setColoredHeader(v),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 12,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                const Text(
                                  '字号大小',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                SegmentedButton<double>(
                                  segments: const [
                                    ButtonSegment(
                                      value: 0.94,
                                      label: Text('紧凑'),
                                    ),
                                    ButtonSegment(
                                      value: 1.0,
                                      label: Text('标准'),
                                    ),
                                    ButtonSegment(
                                      value: 1.08,
                                      label: Text('舒适'),
                                    ),
                                  ],
                                  selected: {
                                    state.fontScale < 0.97
                                        ? 0.94
                                        : (state.fontScale > 1.04 ? 1.08 : 1.0),
                                  },
                                  onSelectionChanged: (set) =>
                                      state.setFontScale(set.first),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
