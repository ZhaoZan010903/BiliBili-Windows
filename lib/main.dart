import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';
import 'app.dart';
import 'core/api/bili_http_client.dart';
import 'core/state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Tune desktop image memory cache for silky scrolling & instant tab switches
  PaintingBinding.instance.imageCache.maximumSize = 300;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 150 * 1024 * 1024;

  // Initialize native libmpv playback engine
  MediaKit.ensureInitialized();

  // Initialize persistent Bilibili HTTP client & user session/settings
  await BiliHttpClient.instance.init();
  await AppState.instance.init();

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
}
