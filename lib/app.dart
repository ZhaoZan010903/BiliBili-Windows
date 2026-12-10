import 'dart:ui' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'core/state/app_state.dart';
import 'core/theme/bili_theme.dart';
import 'features/shell/main_shell.dart';

/// Global route observer so active video players (ShortVideoPage / BiliVideoPlayer)
/// reliably pause when another route is pushed on top and resume cleanly when uncovered.
final RouteObserver<ModalRoute<void>> appRouteObserver =
    RouteObserver<ModalRoute<void>>();

/// Desktop-friendly scroll behavior enabling mouse drag on horizontal chip bars
/// in addition to touch/trackpad/stylus input.
class BiliDesktopScrollBehavior extends MaterialScrollBehavior {
  const BiliDesktopScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      };
}

class BiliWindowsApp extends StatelessWidget {
  const BiliWindowsApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Only rebuild MaterialApp when skin/coloredHeader/fontScale actually changes —
    // never on unread polls, search history edits, or 60fps danmaku slider drags!
    return ValueListenableBuilder<ThemePreference>(
      valueListenable: AppState.instance.themeNotifier,
      builder: (context, pref, _) {
        final skin = AppState.instance.skin;
        return MaterialApp(
          title: '哔哩哔哩 - Flutter Windows',
          debugShowCheckedModeBanner: false,
          scrollBehavior: const BiliDesktopScrollBehavior(),
          navigatorObservers: [appRouteObserver],
          theme: BiliTheme.buildForSkin(skin, fontScale: pref.fontScale),
          home: const MainShell(),
        );
      },
    );
  }
}
