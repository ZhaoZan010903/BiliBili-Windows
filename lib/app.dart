import 'dart:ui' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'core/state/app_state.dart';
import 'core/theme/bili_motion.dart';
import 'core/theme/bili_theme.dart';
import 'features/shell/main_shell.dart';

/// Global route observer restricted strictly to [PageRoute] so opening popups,
/// dialogs, right-click context menus, or dropdowns never triggers `didPushNext`
/// to pause video playback or tear down Shorts streams.
final RouteObserver<PageRoute<dynamic>> appRouteObserver =
    RouteObserver<PageRoute<dynamic>>();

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
    // Only app-wide appearance and motion preferences rebuild MaterialApp.
    return ValueListenableBuilder<ThemePreference>(
      valueListenable: AppState.instance.themeNotifier,
      builder: (context, pref, _) {
        final reduce = pref.reduceMotion ||
            (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
        return MaterialApp(
          title: '哔哩哔哩桌面端',
          debugShowCheckedModeBanner: false,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [
            Locale('zh', 'CN'),
            Locale('en', 'US'),
          ],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          scrollBehavior: const BiliDesktopScrollBehavior(),
          navigatorObservers: [appRouteObserver],
          theme: BiliTheme.build(isDark: pref.isDark),
          themeAnimationCurve: BiliMotion.easeOutExpo,
          themeAnimationDuration: reduce
              ? Duration.zero
              : const Duration(milliseconds: 220),
          builder: (ctx, child) {
            final mq = MediaQuery.of(ctx);
            final effectiveScale =
                (mq.textScaler.scale(1.0) * pref.fontScale).clamp(0.85, 1.35);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(effectiveScale),
                disableAnimations: mq.disableAnimations || pref.reduceMotion,
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: const MainShell(),
        );
      },
    );
  }
}
