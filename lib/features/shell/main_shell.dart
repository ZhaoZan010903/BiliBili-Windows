import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/bili_image.dart';
import '../../widgets/bili_badges.dart';
import '../../widgets/bili_icons.dart';
import '../auth/qr_login_dialog.dart';
import '../dynamics/dynamics_page.dart';
import '../home/home_page.dart';
import '../messages/messages_page.dart';
import '../partitions/partitions_page.dart';
import '../profile/profile_page.dart';
import '../profile/skin_center_dialog.dart';
import '../search/search_page.dart';
import '../short_video/short_video_page.dart';

/// Authentic BILIBILI Windows Desktop Shell:
/// - Lazy tab mounting (`_mountedTabs`) so ShortVideo libmpv & secondary tabs consume 0 RAM until opened.
/// - Custom Bilibili vector sidebar icons (including spinning Windmill Dynamics icon & blinking Small-TV emblem).
/// - Unified 12px corner radius across cards, sidebar tiles, search bar, and dialogs.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;
  final Set<int> _mountedTabs = {0};
  final TextEditingController _topSearchController = TextEditingController();
  final FocusNode _topSearchFocus = FocusNode();

  @override
  void dispose() {
    _topSearchController.dispose();
    _topSearchFocus.dispose();
    super.dispose();
  }

  void _selectTab(int idx) {
    setState(() {
      _selectedIndex = idx;
      _mountedTabs.add(idx);
    });
  }

  void _openSearch([String keyword = '']) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SearchPage(initialKeyword: keyword),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
          _topSearchFocus.requestFocus();
        },
      },
      child: Focus(
        autofocus: true,
        child: DragToResizeArea(
          child: ListenableBuilder(
            listenable: AppState.instance,
            builder: (context, _) {
              final state = AppState.instance;
              final skin = state.skin;
              final primary = skin.primary;
              final unreadTotal = state.unread.total;
              final sidebarBg =
                  isDark ? BiliTheme.darkSidebar : BiliTheme.lightBg;

              return Scaffold(
                body: Row(
                  children: [
                    // Authentic BILIBILI PC Left Dock Sidebar
                    Container(
                      width: 68,
                      color: sidebarBg,
                      child: Column(
                        children: [
                          DragToMoveArea(
                            child: SizedBox(
                              height: 60,
                              width: double.infinity,
                              child: Center(
                                child: BiliTvMark(
                                  size: 29,
                                  color: primary,
                                  onTap: () => _selectTab(0),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          _BiliSideNavItem(
                            iconType: BiliNavIconType.home,
                            label: '首页',
                            selected: _selectedIndex == 0,
                            activeColor: primary,
                            onTap: () => _selectTab(0),
                          ),
                          _BiliSideNavItem(
                            iconType: BiliNavIconType.shorts,
                            label: '短视频',
                            selected: _selectedIndex == 1,
                            activeColor: primary,
                            onTap: () => _selectTab(1),
                          ),
                          _BiliSideNavItem(
                            iconType: BiliNavIconType.dynamic,
                            label: '动态',
                            selected: _selectedIndex == 2,
                            activeColor: primary,
                            onTap: () => _selectTab(2),
                          ),
                          _BiliSideNavItem(
                            iconType: BiliNavIconType.partition,
                            label: '分区',
                            selected: _selectedIndex == 3,
                            activeColor: primary,
                            onTap: () => _selectTab(3),
                          ),
                          _BiliSideNavItem(
                            iconType: BiliNavIconType.message,
                            label: '消息',
                            badgeCount: unreadTotal,
                            selected: _selectedIndex == 4,
                            activeColor: primary,
                            onTap: () => _selectTab(4),
                          ),
                          _BiliSideNavItem(
                            iconType: BiliNavIconType.mine,
                            label: '我的',
                            selected: _selectedIndex == 5,
                            activeColor: primary,
                            onTap: () => _selectTab(5),
                          ),
                          const Spacer(),
                          _SidebarUserAvatar(
                            onTap: () {
                              if (state.isLoggedIn) {
                                _selectTab(5);
                              } else {
                                QrLoginDialog.show(context);
                              }
                            },
                          ),
                          const SizedBox(height: 10),
                          Tooltip(
                            message: '个性皮肤 (${skin.name})',
                            child: IconButton(
                              icon: BiliHangerIcon(
                                size: 20,
                                color: isDark
                                    ? BiliTheme.darkTextSecondary
                                    : BiliTheme.lightTextSecondary,
                              ),
                              onPressed: () => SkinCenterDialog.show(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Tooltip(
                            message: skin.isDark ? '切换浅色' : '切换夜间模式',
                            child: IconButton(
                              icon: Icon(
                                skin.isDark
                                    ? Icons.light_mode_outlined
                                    : Icons.dark_mode_outlined,
                                size: 19,
                                color: isDark
                                    ? BiliTheme.darkTextSecondary
                                    : BiliTheme.lightTextSecondary,
                              ),
                              onPressed: () => state.toggleDarkLightQuick(),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                      ),
                    ),
                    VerticalDivider(
                      width: 1,
                      color: theme.dividerColor.withValues(alpha: 0.7),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          _DesktopTitleBar(
                            searchController: _topSearchController,
                            searchFocus: _topSearchFocus,
                            onSearchSubmit: (kw) {
                              _openSearch(kw);
                              _topSearchController.clear();
                            },
                            onOpenMessages: () => _selectTab(4),
                          ),
                          Expanded(
                            child: IndexedStack(
                              index: _selectedIndex,
                              children: [
                                const HomePage(),
                                _mountedTabs.contains(1)
                                    ? ShortVideoPage(
                                        isTabActive: _selectedIndex == 1,
                                      )
                                    : const SizedBox.shrink(),
                                _mountedTabs.contains(2)
                                    ? const DynamicsPage()
                                    : const SizedBox.shrink(),
                                _mountedTabs.contains(3)
                                    ? const PartitionsPage()
                                    : const SizedBox.shrink(),
                                _mountedTabs.contains(4)
                                    ? const MessagesPage()
                                    : const SizedBox.shrink(),
                                _mountedTabs.contains(5)
                                    ? const ProfilePage()
                                    : const SizedBox.shrink(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BiliSideNavItem extends StatefulWidget {
  final BiliNavIconType iconType;
  final String label;
  final bool selected;
  final Color activeColor;
  final int badgeCount;
  final VoidCallback onTap;

  const _BiliSideNavItem({
    required this.iconType,
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  State<_BiliSideNavItem> createState() => _BiliSideNavItemState();
}

class _BiliSideNavItemState extends State<_BiliSideNavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inactiveColor =
        isDark ? BiliTheme.darkTextSecondary : BiliTheme.lightTextSecondary;
    final hoverBg = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.045);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 54,
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              color: widget.selected
                  ? widget.activeColor.withValues(alpha: isDark ? 0.14 : 0.10)
                  : (_hovered ? hoverBg : Colors.transparent),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    BiliNavVectorIcon(
                      type: widget.iconType,
                      active: widget.selected,
                      size: 22,
                      color:
                          widget.selected ? widget.activeColor : inactiveColor,
                    ),
                    if (widget.badgeCount > 0)
                      Positioned(
                        right: -8,
                        top: -5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 0.5,
                          ),
                          decoration: BoxDecoration(
                            color: BiliTheme.biliPink,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            widget.badgeCount > 99
                                ? '99+'
                                : '${widget.badgeCount}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w400,
                    color: widget.selected ? widget.activeColor : inactiveColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarUserAvatar extends StatelessWidget {
  final VoidCallback onTap;

  const _SidebarUserAvatar({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final user = AppState.instance.currentUser;
    final primary = AppState.instance.skin.primary;
    return Tooltip(
      message: user != null ? '${user.uname}（点击进入我的）' : '登录 BILIBILI（支持扫码/账密/短信）',
      child: BiliPressScale(
        onTap: onTap,
        child: user != null
            ? BiliAvatar(url: user.face, radius: 17)
            : Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  '登录',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: primary,
                  ),
                ),
              ),
      ),
    );
  }
}

class _DesktopTitleBar extends StatefulWidget {
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final ValueChanged<String> onSearchSubmit;
  final VoidCallback onOpenMessages;

  const _DesktopTitleBar({
    required this.searchController,
    required this.searchFocus,
    required this.onSearchSubmit,
    required this.onOpenMessages,
  });

  @override
  State<_DesktopTitleBar> createState() => _DesktopTitleBarState();
}

class _DesktopTitleBarState extends State<_DesktopTitleBar> {
  bool _isMaximized = false;

  void _toggleMaximize() {
    try {
      final win = WindowManager.instance.getCurrent();
      if (win == null) return;
      if (win.isMaximized) {
        win.unmaximize();
        setState(() => _isMaximized = false);
      } else {
        win.maximize();
        setState(() => _isMaximized = true);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = AppState.instance;
    final skin = state.skin;
    final colored = state.coloredHeader;
    final captionBrightness = colored ? Brightness.dark : theme.brightness;
    final fgColor = colored ? Colors.white : theme.colorScheme.onSurface;
    final brandColor = colored ? Colors.white : skin.primary;

    return Container(
      height: 54,
      decoration: BoxDecoration(
        color: colored ? null : theme.scaffoldBackgroundColor,
        gradient: colored
            ? LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: skin.bannerGradient,
              )
            : null,
        border: colored
            ? null
            : Border(
                bottom: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.65),
                ),
              ),
      ),
      child: Row(
        children: [
          DragToMoveArea(
            child: Padding(
              padding: const EdgeInsets.only(left: 20, right: 12),
              child: BiliBrandLogo(
                color: brandColor,
                showTvIcon: false,
              ),
            ),
          ),
          Expanded(
            child: DragToMoveArea(
              child: Align(
                alignment: Alignment.center,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: SizedBox(
                    height: 36,
                    child: TextField(
                      controller: widget.searchController,
                      focusNode: widget.searchFocus,
                      onSubmitted: widget.onSearchSubmit,
                      style: TextStyle(
                        fontSize: 13,
                        color: colored ? Colors.white : theme.colorScheme.onSurface,
                      ),
                      cursorColor: colored ? Colors.white : skin.primary,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: colored
                            ? Colors.white.withValues(alpha: 0.22)
                            : theme.colorScheme.surfaceContainerHighest,
                        hintText: '搜索你感兴趣的视频、番剧、UP主或 BV 号',
                        hintStyle: TextStyle(
                          fontSize: 12.5,
                          color: colored
                              ? Colors.white.withValues(alpha: 0.85)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        contentPadding:
                            const EdgeInsets.fromLTRB(14, 0, 8, 0),
                        suffixIcon: IconButton(
                          tooltip: '搜索',
                          icon: Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: colored
                                ? Colors.white
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          onPressed: () =>
                              widget.onSearchSubmit(widget.searchController.text),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: colored
                                ? Colors.white.withValues(alpha: 0.7)
                                : theme.dividerColor,
                            width: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: '消息与私信',
            icon: Icon(Icons.notifications_none_rounded, size: 19, color: fgColor),
            onPressed: widget.onOpenMessages,
          ),
          const SizedBox(width: 2),
          SizedBox(
            height: 54,
            child: Row(
              children: [
                WindowCaptionButton.minimize(
                  brightness: captionBrightness,
                  onPressed: () {
                    try {
                      WindowManager.instance.getCurrent()?.minimize();
                    } catch (_) {}
                  },
                ),
                _isMaximized
                    ? WindowCaptionButton.unmaximize(
                        brightness: captionBrightness,
                        onPressed: _toggleMaximize,
                      )
                    : WindowCaptionButton.maximize(
                        brightness: captionBrightness,
                        onPressed: _toggleMaximize,
                      ),
                WindowCaptionButton.close(
                  brightness: captionBrightness,
                  onPressed: () {
                    try {
                      WindowManager.instance.getCurrent()?.close();
                    } catch (_) {}
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
