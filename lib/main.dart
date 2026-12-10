import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';
import 'app.dart';
import 'core/api/bili_http_client.dart';
import 'core/state/app_state.dart';
import 'core/utils/bili_image.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Bounded desktop image memory cache (cuts decoded RGBA RAM ceiling from 150 MiB -> 64 MiB)
  PaintingBinding.instance.imageCache.maximumSize = 160;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 * 1024 * 1024;

  // Initialize native libmpv playback engine
  MediaKit.ensureInitialized();

  // Fast local-only init (preferences + PersistCookieJar/Dio) before window.show / runApp
  // so first-frame HomePage requests never race against an uninitialized HTTP client.
  await Future.wait([
    AppState.instance.initLocal(),
    BiliHttpClient.instance.initLocal(),
  ]);

  // Configure native Windows frameless window ergonomics
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    try {
      final window = WindowManager.instance.getCurrent();
      if (window != null) {
        window.title = '哔哩哔哩 - Flutter Windows';
        window.titleBarStyle = TitleBarStyle.hidden;
        window.minimumSize = const Size(960, 620).toNative();
        window.setSize(const Size(1360, 840).toNative(), false);
        window.center();
        window.show();
      }
    } catch (_) {}
  }

  runApp(const BiliWindowsApp());

  // Non-blocking background bootstrap: anonymous buvid cookies + auth session + disk cache housekeeping
  unawaited(_bootstrapAsync());
}

Future<void> _bootstrapAsync() async {
  try {
    await BiliHttpClient.instance.ensureBaseCookies();
    await AppState.instance.refreshUser();
  } catch (_) {}
  unawaited(BiliImageLoader.instance.pruneDiskCacheIfNeeded());
}
