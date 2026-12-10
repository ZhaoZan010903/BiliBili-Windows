import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';
import '../../core/api/search_api.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/bili_motion.dart';
import '../../core/theme/bili_theme.dart';
import '../../core/utils/app_navigator.dart';
import '../../core/utils/bili_image.dart';
import '../../models/user_models.dart';
import '../../models/video_models.dart';
import '../../widgets/bili_badges.dart';
import '../../widgets/bili_icons.dart';
import '../auth/qr_login_dialog.dart';
import '../dynamics/dynamics_page.dart';
import '../home/home_page.dart';
import '../messages/messages_page.dart';
import '../partitions/partitions_page.dart';
import '../profile/profile_page.dart';
import '../profile/skin_center_dialog.dart';
import '../short_video/short_video_page.dart';

/// Authentic BILIBILI Windows Desktop Shell:
/// - Lazy tab mounting (`_mountedTabs`) + [TickerMode] per tab so offscreen tabs freeze all tickers/animations.
/// - Sliding left-edge pink dock indicator + focused search history & 2-column hot-search dropdown.
/// - Scoped ValueListenableBuilders (themeNotifier, unreadNotifier, authNotifier) for minimal rebuilds.
/// - Clean [DragToMoveArea] strictly limited to empty drag spacers (never hijacking interactive controls).
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const double _navSlotHeight = 58.0;

  int _selectedIndex = 0;
  final Set<int> _mountedTabs = {0};
  final TextEditingController _topSearchController = TextEditingController();
  final FocusNode _topSearchFocus = FocusNode();
  final LayerLink _searchLayerLink = LayerLink();
  final Object _searchTapGroup = Object();
  final ScrollController _searchDropdownScroll = ScrollController();

  bool _searchDropdownOpen = false;
  bool _searchOpenedByKeyboard = false;
  bool _pendingKeyboardSearchOpen = false;
  bool _hotWordsLoaded = false;
  bool _loadingHotWords = false;
  List<HotSearchWord> _hotWords = const [];

  @override
  void initState() {
    super.initState();
    _topSearchFocus.addListener(_onSearchFocusChanged);
  }

  @override
  void dispose() {
    _topSearchFocus.removeListener(_onSearchFocusChanged);
    _topSearchController.dispose();
    _topSearchFocus.dispose();
    _searchDropdownScroll.dispose();
    super.dispose();
  }

  void _onSearchFocusChanged() {
    if (_topSearchFocus.hasFocus) {
      if (!_searchDropdownOpen && mounted) {
        setState(() {
          _searchOpenedByKeyboard = _pendingKeyboardSearchOpen;
          _searchDropdownOpen = true;
        });
      }
      _ensureHotWordsLoaded();
    } else if (_searchDropdownOpen && mounted) {
      // Focus moved away (e.g. Tab key): dismiss dropdown so Escape is never hijacked.
      setState(() {
        _searchOpenedByKeyboard = false;
        _searchDropdownOpen = false;
      });
    }
  }

  Future<void> _ensureHotWordsLoaded({bool force = false}) async {
    if (_loadingHotWords || (_hotWordsLoaded && !force)) return;
    setState(() => _loadingHotWords = true);
    try {
      final words = await SearchApi.fetchHotWords();
      if (!mounted) return;
      setState(() {
        _hotWords = words;
        _hotWordsLoaded = words.isNotEmpty;
        _loadingHotWords = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingHotWords = false);
    }
  }

  void _closeSearchDropdown({bool unfocus = true, bool instant = false}) {
    if (_searchDropdownOpen && mounted) {
      setState(() {
        _searchOpenedByKeyboard = instant;
        _searchDropdownOpen = false;
      });
    }
    if (unfocus && _topSearchFocus.hasFocus) {
      _topSearchFocus.unfocus();
    }
  }

  void _openSearchByKeyboard() {
    _pendingKeyboardSearchOpen = true;
    _topSearchFocus.requestFocus();
    if (mounted) {
      setState(() {
        _searchOpenedByKeyboard = true;
        _searchDropdownOpen = true;
      });
    }
    _pendingKeyboardSearchOpen = false;
    _ensureHotWordsLoaded();
  }

  void _selectTab(int idx) {
    _closeSearchDropdown(unfocus: false);
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _selectedIndex = idx;
      _mountedTabs.add(idx);
    });
  }

  void _openSearch([String keyword = '']) {
    _closeSearchDropdown();
    AppNavigator.openSearch(context, initialKeyword: keyword);
  }

  void _selectSearchTerm(String keyword) {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    _topSearchController.text = trimmed;
    _topSearchController.selection = TextSelection.collapsed(
      offset: trimmed.length,
    );
    _openSearch(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final reduce = BiliMotion.reduceMotion(context);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _openSearchByKeyboard,
        if (_searchDropdownOpen || _topSearchFocus.hasFocus)
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              _closeSearchDropdown(instant: true),
      },
      child: Focus(
        autofocus: true,
        child: DragToResizeArea(
          child: ValueListenableBuilder<ThemePreference>(
            valueListenable: AppState.instance.themeNotifier,
            builder: (context, _, _) {
              final state = AppState.instance;
              final skin = state.skin;
              final primary = skin.primary;
              final sidebarBg =
                  isDark ? BiliTheme.darkSidebar : BiliTheme.lightBg;
              final dropdownWidth = math.min(
                460.0,
                math.max(300.0, MediaQuery.sizeOf(context).width - 120),
              );

              return Scaffold(
                body: Stack(
                  children: [
                    Row(
                      children: [
                        // Authentic BILIBILI PC Left Dock Sidebar
                        Container(
                          width: 68,
                          color: sidebarBg,
                          child: Column(
                            children: [
                              SizedBox(
                                height: 54,
                                width: double.infinity,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    DragToMoveArea(
                                      child: const SizedBox.expand(),
                                    ),
                                    BiliTvMark(
                                      size: 29,
                                      color: primary,
                                      onTap: () => _selectTab(0),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                width: 68,
                                height: _navSlotHeight * 6,
                                child: Stack(
                                  children: [
                                    Column(
                                      children: [
                                        _BiliSideNavItem(
                                          slotHeight: _navSlotHeight,
                                          iconType: BiliNavIconType.home,
                                          label: '首页',
                                          selected: _selectedIndex == 0,
                                          activeColor: primary,
                                          onTap: () => _selectTab(0),
                                        ),
                                        _BiliSideNavItem(
                                          slotHeight: _navSlotHeight,
                                          iconType: BiliNavIconType.shorts,
                                          label: '短视频',
                                          selected: _selectedIndex == 1,
                                          activeColor: primary,
                                          onTap: () => _selectTab(1),
                                        ),
                                        _BiliSideNavItem(
                                          slotHeight: _navSlotHeight,
                                          iconType: BiliNavIconType.dynamic,
                                          label: '动态',
                                          selected: _selectedIndex == 2,
                                          activeColor: primary,
                                          onTap: () => _selectTab(2),
                                        ),
                                        _BiliSideNavItem(
                                          slotHeight: _navSlotHeight,
                                          iconType: BiliNavIconType.partition,
                                          label: '分区',
                                          selected: _selectedIndex == 3,
                                          activeColor: primary,
                                          onTap: () => _selectTab(3),
                                        ),
                                        ValueListenableBuilder<UnreadSummary>(
                                          valueListenable:
                                              AppState.instance.unreadNotifier,
                                          builder: (context, unread, _) {
                                            return _BiliSideNavItem(
                                              slotHeight: _navSlotHeight,
                                              iconType: BiliNavIconType.message,
                                              label: '消息',
                                              badgeCount: unread.total,
                                              selected: _selectedIndex == 4,
                                              activeColor: primary,
                                              onTap: () => _selectTab(4),
                                            );
                                          },
                                        ),
                                        _BiliSideNavItem(
                                          slotHeight: _navSlotHeight,
                                          iconType: BiliNavIconType.mine,
                                          label: '我的',
                                          selected: _selectedIndex == 5,
                                          activeColor: primary,
                                          onTap: () => _selectTab(5),
                                        ),
                                      ],
                                    ),
                                    // GPU spring-gliding 3px x 18px vertical pink active indicator pill
                                    Positioned(
                                      left: 0,
                                      top: 0,
                                      child: BiliSpringPillIndicator(
                                        index: _selectedIndex,
                                        slotHeight: _navSlotHeight,
                                        color: primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: DragToMoveArea(
                                  child: const SizedBox.expand(),
                                ),
                              ),
                              _SidebarUserAvatar(
                                primary: primary,
                                onTap: () {
                                  _closeSearchDropdown(unfocus: false);
                                  FocusManager.instance.primaryFocus?.unfocus();
                                  if (state.isLoggedIn) {
                                    _selectTab(5);
                                  } else {
                                    QrLoginDialog.show(context);
                                  }
                                },
                              ),
                              const SizedBox(height: 10),
                              BiliTooltip(
                                message: '个性皮肤 (${skin.name})',
                                preferBelow: false,
                                child: BiliPressScale(
                                  child: IconButton(
                                    icon: BiliHangerIcon(
                                      size: 20,
                                      color: isDark
                                          ? BiliTheme.darkTextSecondary
                                          : BiliTheme.lightTextSecondary,
                                    ),
                                    onPressed: () {
                                      _closeSearchDropdown(unfocus: false);
                                      FocusManager.instance.primaryFocus
                                          ?.unfocus();
                                      SkinCenterDialog.show(context);
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              BiliTooltip(
                                message: skin.isDark ? '切换浅色' : '切换夜间模式',
                                preferBelow: false,
                                child: BiliPressScale(
                                  child: IconButton(
                                    icon: AnimatedSwitcher(
                                      duration: BiliMotion.resolveDuration(
                                        context,
                                        const Duration(milliseconds: 180),
                                      ),
                                      switchInCurve: BiliMotion.easeOutExpo,
                                      switchOutCurve: BiliMotion.easeOutExit,
                                      transitionBuilder: (child, anim) {
                                        if (reduce) {
                                          return FadeTransition(
                                            opacity: anim,
                                            child: child,
                                          );
                                        }
                                        final angle = Tween<double>(
                                          begin: -math.pi / 12,
                                          end: 0.0,
                                        ).animate(anim);
                                        return FadeTransition(
                                          opacity: anim,
                                          child: AnimatedBuilder(
                                            animation: angle,
                                            child: child,
                                            builder: (_, c) => Transform.rotate(
                                              angle: angle.value,
                                              child: c,
                                            ),
                                          ),
                                        );
                                      },
                                      child: Icon(
                                        skin.isDark
                                            ? Icons.light_mode_outlined
                                            : Icons.dark_mode_outlined,
                                        key: ValueKey(skin.isDark),
                                        size: 19,
                                        color: isDark
                                            ? BiliTheme.darkTextSecondary
                                            : BiliTheme.lightTextSecondary,
                                      ),
                                    ),
                                    onPressed: () =>
                                        state.toggleDarkLightQuick(),
                                  ),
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
                                searchLayerLink: _searchLayerLink,
                                searchTapGroup: _searchTapGroup,
                                onSearchTap: () {
                                  if (!_searchDropdownOpen) {
                                    setState(() {
                                      _searchOpenedByKeyboard = false;
                                      _searchDropdownOpen = true;
                                    });
                                    _ensureHotWordsLoaded();
                                  }
                                },
                                onLogoTap: () => _selectTab(0),
                                onSearchSubmit: (kw) {
                                  _openSearch(kw);
                                  _topSearchController.clear();
                                },
                                onOpenMessages: () => _selectTab(4),
                                onWindowResized: () {
                                  if (_searchDropdownOpen) {
                                    _closeSearchDropdown(instant: true);
                                  }
                                },
                              ),
                              Expanded(
                                child: IndexedStack(
                                  index: _selectedIndex,
                                  children: [
                                    TickerMode(
                                      enabled: _selectedIndex == 0,
                                      child: const HomePage(),
                                    ),
                                    TickerMode(
                                      enabled: _selectedIndex == 1,
                                      child: _mountedTabs.contains(1)
                                          ? ShortVideoPage(
                                              isTabActive: _selectedIndex == 1,
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                    TickerMode(
                                      enabled: _selectedIndex == 2,
                                      child: _mountedTabs.contains(2)
                                          ? const DynamicsPage()
                                          : const SizedBox.shrink(),
                                    ),
                                    TickerMode(
                                      enabled: _selectedIndex == 3,
                                      child: _mountedTabs.contains(3)
                                          ? const PartitionsPage()
                                          : const SizedBox.shrink(),
                                    ),
                                    TickerMode(
                                      enabled: _selectedIndex == 4,
                                      child: _mountedTabs.contains(4)
                                          ? const MessagesPage()
                                          : const SizedBox.shrink(),
                                    ),
                                    TickerMode(
                                      enabled: _selectedIndex == 5,
                                      child: _mountedTabs.contains(5)
                                          ? const ProfilePage()
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    // Focused Top Search Dropdown (搜索历史 + 2-column bilibili 热搜 with 热/新/梗 badges)
                    Positioned(
                      left: 0,
                      top: 0,
                      child: CompositedTransformFollower(
                        link: _searchLayerLink,
                        showWhenUnlinked: false,
                        targetAnchor: Alignment.bottomCenter,
                        followerAnchor: Alignment.topCenter,
                        offset: const Offset(0, 6),
                        child: BiliOriginPopover(
                          visible: _searchDropdownOpen,
                          origin: Alignment.topCenter,
                          instant: _searchOpenedByKeyboard,
                          builder: (_) => TapRegion(
                            groupId: _searchTapGroup,
                            onTapOutside: (_) => _closeSearchDropdown(),
                            child: _TopSearchDropdownPanel(
                              width: dropdownWidth,
                              scrollController: _searchDropdownScroll,
                              hotWords: _hotWords,
                              loadingHotWords: _loadingHotWords,
                              onSelectKeyword: _selectSearchTerm,
                              onRefreshHotWords: () =>
                                  _ensureHotWordsLoaded(force: true),
                            ),
                          ),
                        ),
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

class _TopSearchDropdownPanel extends StatelessWidget {
  final double width;
  final ScrollController scrollController;
  final List<HotSearchWord> hotWords;
  final bool loadingHotWords;
  final ValueChanged<String> onSelectKeyword;
  final VoidCallback onRefreshHotWords;

  const _TopSearchDropdownPanel({
    required this.width,
    required this.scrollController,
    required this.hotWords,
    required this.loadingHotWords,
    required this.onSelectKeyword,
    required this.onRefreshHotWords,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final top10 = hotWords.take(10).toList(growable: false);
    final rowCount = (top10.length + 1) ~/ 2;

    return Material(
      color: Colors.transparent,
      child: Container(
        width: width,
        constraints: const BoxConstraints(maxHeight: 420),
        decoration: BoxDecoration(
          color: isDark ? BiliTheme.darkCard : BiliTheme.lightCanvas,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: theme.dividerColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.12),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ListenableBuilder(
            listenable: AppState.instance,
            builder: (context, _) {
              final history = AppState.instance.searchHistory;
              return Scrollbar(
                controller: scrollController,
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (history.isNotEmpty) ...[
                        Row(
                          children: [
                            const Text(
                              '搜索历史',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            BiliPressScale(
                              semanticLabel: '清空搜索历史',
                              onTap: () =>
                                  AppState.instance.clearSearchHistory(),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Text(
                                  '清空',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: history.take(10).map((word) {
                            return _SearchHistoryChip(
                              label: word,
                              onTap: () => onSelectKeyword(word),
                              onDelete: () =>
                                  AppState.instance.removeSearchHistory(word),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 16),
                      ],
                      Row(
                        children: [
                          const Text(
                            'bilibili 热搜',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          if (!loadingHotWords)
                            BiliTooltip(
                              message: '刷新热搜',
                              child: BiliPressScale(
                                semanticLabel: '刷新热搜',
                                onTap: onRefreshHotWords,
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: BiliRefreshVectorIcon(
                                    size: 13.5,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (loadingHotWords && top10.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 22),
                          child: Center(
                            child: BiliTvLoadingIndicator(
                              size: 28,
                              label: '正在获取热搜...',
                            ),
                          ),
                        )
                      else if (top10.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: Text(
                              '暂未获取到热搜词',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      else
                        Column(
                          children: List.generate(rowCount, (row) {
                            final leftIdx = row * 2;
                            final rightIdx = leftIdx + 1;
                            return Padding(
                              padding: EdgeInsets.only(
                                bottom: row == rowCount - 1 ? 0 : 2,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _HotSearchDropdownTile(
                                      rank: leftIdx + 1,
                                      word: top10[leftIdx],
                                      onTap: () => onSelectKeyword(
                                        top10[leftIdx].keyword,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: rightIdx < top10.length
                                        ? _HotSearchDropdownTile(
                                            rank: rightIdx + 1,
                                            word: top10[rightIdx],
                                            onTap: () => onSelectKeyword(
                                              top10[rightIdx].keyword,
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SearchHistoryChip extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _SearchHistoryChip({
    required this.label,
    required this.onTap,
    required this.onDelete,
  });

  @override
  State<_SearchHistoryChip> createState() => _SearchHistoryChipState();
}

class _SearchHistoryChipState extends State<_SearchHistoryChip> {
  bool _hovered = false;
  bool _deleteHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final linkHoverColor = BiliTheme.linkColorFor(theme.brightness);
    final bg = _hovered
        ? (isDark ? BiliTheme.darkFill : const Color(0xFFE7E9EC))
        : (isDark ? BiliTheme.darkSurface : BiliTheme.lightFill);
    final hoverDuration = BiliMotion.resolveDuration(context, BiliMotion.hover);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _deleteHovered = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: hoverDuration,
          curve: BiliMotion.easeOutExpo,
          constraints: const BoxConstraints(maxWidth: 168),
          padding: const EdgeInsets.fromLTRB(10, 5, 5, 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(BiliTheme.rSm),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BiliTheme.textStyle(
                    fontSize: 12,
                    color: _hovered && !_deleteHovered
                        ? linkHoverColor
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _deleteHovered = true),
                onExit: (_) => setState(() => _deleteHovered = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onDelete,
                  child: AnimatedContainer(
                    duration: hoverDuration,
                    curve: BiliMotion.easeOutExpo,
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      color: _deleteHovered
                          ? (isDark
                              ? Colors.white.withValues(alpha: 0.14)
                              : Colors.black.withValues(alpha: 0.08))
                          : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 12,
                      color: _deleteHovered
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HotSearchDropdownTile extends StatefulWidget {
  final int rank;
  final HotSearchWord word;
  final VoidCallback onTap;

  const _HotSearchDropdownTile({
    required this.rank,
    required this.word,
    required this.onTap,
  });

  @override
  State<_HotSearchDropdownTile> createState() => _HotSearchDropdownTileState();
}

class _HotSearchDropdownTileState extends State<_HotSearchDropdownTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final linkHoverColor = BiliTheme.linkColorFor(theme.brightness);
    final rankColor = switch (widget.rank) {
      1 => const Color(0xFFFF4D4F),
      2 => const Color(0xFFFF661A),
      3 => const Color(0xFFFF922B),
      _ => isDark ? BiliTheme.darkTextMuted : BiliTheme.lightTextMuted,
    };

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
          curve: BiliMotion.easeOutExpo,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: _hovered
                ? theme.colorScheme.surfaceContainerHighest
                : Colors.transparent,
            borderRadius: BorderRadius.circular(BiliTheme.rSm),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 19,
                child: Text(
                  '${widget.rank}',
                  style: BiliTheme.textStyle(
                    fontSize: 12.5,
                    fontWeight:
                        widget.rank <= 3 ? FontWeight.w700 : FontWeight.w400,
                    color: rankColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  widget.word.showName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BiliTheme.textStyle(
                    fontSize: 12.5,
                    color: _hovered
                        ? linkHoverColor
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (widget.word.iconUrl.isNotEmpty) ...[
                const SizedBox(width: 5),
                BiliImage(
                  url: widget.word.iconUrl,
                  width: 15,
                  height: 15,
                  fit: BoxFit.contain,
                  thumbType: BiliThumbType.micro,
                  borderRadius: BorderRadius.circular(3),
                  errorWidget: const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BiliSideNavItem extends StatelessWidget {
  final double slotHeight;
  final BiliNavIconType iconType;
  final String label;
  final bool selected;
  final Color activeColor;
  final int badgeCount;
  final VoidCallback onTap;

  const _BiliSideNavItem({
    required this.slotHeight,
    required this.iconType,
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inactiveColor =
        isDark ? BiliTheme.darkTextSecondary : BiliTheme.lightTextSecondary;
    final hoverBg = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.045);
    final animDuration = BiliMotion.resolveDuration(context, BiliMotion.press);

    final semanticText =
        badgeCount > 0 ? '$label，$badgeCount条未读' : label;

    return SizedBox(
      height: slotHeight,
      width: 68,
      child: Center(
        child: Semantics(
          button: true,
          selected: selected,
          label: semanticText,
          child: ExcludeSemantics(
            child: BiliPressScale(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(10),
                  hoverColor: hoverBg,
                  focusColor: activeColor.withValues(alpha: 0.16),
                  child: AnimatedContainer(
                    duration: animDuration,
                    curve: BiliMotion.easeOutExpo,
                    width: 54,
                    height: 52,
                    decoration: BoxDecoration(
                      color: selected
                          ? activeColor
                              .withValues(alpha: isDark ? 0.14 : 0.10)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            BiliNavVectorIcon(
                              type: iconType,
                              active: selected,
                              size: 22,
                              color: selected ? activeColor : inactiveColor,
                            ),
                            if (badgeCount > 0)
                              Positioned(
                                right: -8,
                                top: -5,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4.5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFF3B30),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Text(
                                    badgeCount > 99 ? '99+' : '$badgeCount',
                                    style: BiliTheme.textStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      height: 1.15,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        AnimatedDefaultTextStyle(
                          duration: animDuration,
                          curve: BiliMotion.easeOutExpo,
                          style: BiliTheme.textStyle(
                            fontSize: 12,
                            height: 1.2,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w400,
                            color: selected ? activeColor : inactiveColor,
                          ),
                          child: Text(label),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarUserAvatar extends StatelessWidget {
  final Color primary;
  final VoidCallback onTap;

  const _SidebarUserAvatar({
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<BiliUser?>(
      valueListenable: AppState.instance.authNotifier,
      builder: (context, user, _) {
        return BiliTooltip(
          message: user != null
              ? '${user.uname}（点击进入我的）'
              : '登录 BILIBILI（支持扫码/账密/短信）',
          preferBelow: false,
          child: BiliPressScale(
            semanticLabel: user != null ? '${user.uname}，个人中心' : '登录 BILIBILI',
            onTap: onTap,
            child: user != null
                ? BiliAvatar(url: user.face, radius: 18)
                : Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: primary.withValues(alpha: 0.35),
                        width: 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '登录',
                      style: BiliTheme.textStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: primary,
                      ),
                    ),
                  ),
          ),
        );
      },
    );
  }
}

class _DesktopTitleBar extends StatefulWidget {
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final LayerLink searchLayerLink;
  final Object searchTapGroup;
  final VoidCallback onSearchTap;
  final VoidCallback onLogoTap;
  final ValueChanged<String> onSearchSubmit;
  final VoidCallback onOpenMessages;
  final VoidCallback? onWindowResized;

  const _DesktopTitleBar({
    required this.searchController,
    required this.searchFocus,
    required this.searchLayerLink,
    required this.searchTapGroup,
    required this.onSearchTap,
    required this.onLogoTap,
    required this.onSearchSubmit,
    required this.onOpenMessages,
    this.onWindowResized,
  });

  @override
  State<_DesktopTitleBar> createState() => _DesktopTitleBarState();
}

class _DesktopTitleBarState extends State<_DesktopTitleBar> {
  ListenerId? _windowListenerId;
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    _initWindowListener();
  }

  void _initWindowListener() {
    try {
      _isMaximized = WindowManager.instance.getCurrent()?.isMaximized ?? false;
      _windowListenerId = WindowManager.instance.addListener(_onWindowEvent);
    } catch (_) {}
  }

  void _onWindowEvent(WindowEvent event) {
    switch (event) {
      case WindowMaximizedEvent():
      case WindowRestoredEvent():
      case WindowResizedEvent():
        widget.onWindowResized?.call();
        try {
          final next =
              WindowManager.instance.getCurrent()?.isMaximized ?? false;
          if (next != _isMaximized && mounted) {
            setState(() => _isMaximized = next);
          }
        } catch (_) {}
      default:
        break;
    }
  }

  @override
  void dispose() {
    final id = _windowListenerId;
    _windowListenerId = null;
    if (id != null) {
      try {
        WindowManager.instance.removeListener(id);
      } catch (_) {}
    }
    super.dispose();
  }

  void _toggleMaximize() {
    try {
      final win = WindowManager.instance.getCurrent();
      if (win == null) return;
      if (win.isMaximized) {
        win.unmaximize();
        if (mounted) setState(() => _isMaximized = false);
      } else {
        win.maximize();
        if (mounted) setState(() => _isMaximized = true);
      }
    } catch (_) {}
  }

  Future<void> _handleWindowClose() async {
    try {
      await AppState.instance.flushPendingSaves();
    } catch (_) {}
    try {
      WindowManager.instance.getCurrent()?.close();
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
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 12),
            child: BiliBrandLogo(
              color: brandColor,
              showTvIcon: false,
              onTap: widget.onLogoTap,
            ),
          ),
          // DragToMoveArea strictly on empty left/right spacers — NEVER wrapping TextField or buttons
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final searchW = math.min(
                  440.0,
                  math.max(180.0, constraints.maxWidth - 16),
                );
                return Row(
                  children: [
                    Expanded(
                      child: DragToMoveArea(child: const SizedBox.expand()),
                    ),
                    TapRegion(
                      groupId: widget.searchTapGroup,
                      child: CompositedTransformTarget(
                        link: widget.searchLayerLink,
                        child: SizedBox(
                          width: searchW,
                          height: 36,
                          child: Semantics(
                            label: '搜索你感兴趣的视频、番剧、UP主或 BV 号',
                            child: TextField(
                              controller: widget.searchController,
                              focusNode: widget.searchFocus,
                              textAlignVertical: TextAlignVertical.center,
                              onTap: widget.onSearchTap,
                              onSubmitted: widget.onSearchSubmit,
                              style: BiliTheme.textStyle(
                                fontSize: 13,
                                color: colored
                                    ? Colors.white
                                    : theme.colorScheme.onSurface,
                              ),
                              cursorColor:
                                  colored ? Colors.white : skin.primary,
                              decoration: InputDecoration(
                                filled: true,
                                isDense: true,
                                fillColor: colored
                                    ? Colors.white.withValues(alpha: 0.22)
                                    : theme.colorScheme.surfaceContainerHighest,
                                hintText: '搜索你感兴趣的视频、番剧、UP主或 BV 号',
                                hintStyle: BiliTheme.textStyle(
                                  fontSize: 12.5,
                                  color: colored
                                      ? Colors.white.withValues(alpha: 0.85)
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                                contentPadding:
                                    const EdgeInsets.fromLTRB(14, 0, 4, 0),
                                suffixIconConstraints: const BoxConstraints(
                                  minWidth: 34,
                                  minHeight: 34,
                                ),
                                suffixIcon: BiliTooltip(
                                  message: '搜索',
                                  child: IconButton(
                                    constraints: const BoxConstraints.tightFor(
                                      width: 34,
                                      height: 34,
                                    ),
                                    padding: EdgeInsets.zero,
                                    icon: BiliSearchVectorIcon(
                                      size: 17,
                                      color: colored
                                          ? Colors.white
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                    onPressed: () => widget.onSearchSubmit(
                                      widget.searchController.text,
                                    ),
                                  ),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide.none,
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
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
                    Expanded(
                      child: DragToMoveArea(child: const SizedBox.expand()),
                    ),
                  ],
                );
              },
            ),
          ),
          ValueListenableBuilder<UnreadSummary>(
            valueListenable: AppState.instance.unreadNotifier,
            builder: (context, unread, _) {
              final count = unread.total;
              return BiliTooltip(
                message: count > 0 ? '消息与私信 ($count 条未读)' : '消息与私信',
                child: IconButton(
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      BiliMessageEnvelopeIcon(
                        size: 19,
                        color: fgColor,
                      ),
                      if (count > 0)
                        Positioned(
                          right: -7,
                          top: -5,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4.5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: colored
                                  ? Colors.white
                                  : const Color(0xFFFF3B30),
                              borderRadius: BorderRadius.circular(9),
                              boxShadow: colored
                                  ? [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.14),
                                        blurRadius: 4,
                                        offset: const Offset(0, 1),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Text(
                              count > 99 ? '99+' : '$count',
                              style: BiliTheme.textStyle(
                                color: colored ? skin.primary : Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  onPressed: widget.onOpenMessages,
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Container(
              width: 1,
              height: 16,
              color: colored
                  ? Colors.white.withValues(alpha: 0.24)
                  : theme.dividerColor.withValues(alpha: 0.85),
            ),
          ),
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
                MaximizeButtonArea(
                  child: _isMaximized
                      ? WindowCaptionButton.unmaximize(
                          brightness: captionBrightness,
                          onPressed: _toggleMaximize,
                        )
                      : WindowCaptionButton.maximize(
                          brightness: captionBrightness,
                          onPressed: _toggleMaximize,
                        ),
                ),
                WindowCaptionButton.close(
                  brightness: captionBrightness,
                  onPressed: _handleWindowClose,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
