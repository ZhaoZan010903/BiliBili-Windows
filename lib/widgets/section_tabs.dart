import 'package:material_ui/material_ui.dart';

import '../core/theme/bili_theme.dart';

/// Lines the first tab label up with the first cover, keeping actions on the right.
class SectionTabs extends StatelessWidget implements PreferredSizeWidget {
  @override
  Size get preferredSize => const Size.fromHeight(56);

  const SectionTabs({
    super.key,
    required this.tabs,
    this.controller,
    this.onTap,
    this.trailing,
  });

  final List<Widget> tabs;
  final TabController? controller;
  final ValueChanged<int>? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: preferredSize.height,
      child: Padding(
        padding: const EdgeInsets.only(left: 8, right: 24),
        child: Row(
          children: [
            Expanded(
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                controller: controller,
                onTap: onTap,
                labelColor: theme.colorScheme.onSurface,
                unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                labelStyle: BiliTheme.textStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: BiliTheme.textStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                ),
                labelPadding: const EdgeInsets.symmetric(horizontal: 16),
                tabs: tabs,
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}
