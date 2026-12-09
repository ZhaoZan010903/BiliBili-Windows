import 'package:material_ui/material_ui.dart';
import 'core/state/app_state.dart';
import 'core/theme/bili_theme.dart';
import 'features/shell/main_shell.dart';

class BiliWindowsApp extends StatelessWidget {
  const BiliWindowsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final state = AppState.instance;
        return MaterialApp(
          title: '哔哩哔哩 - Flutter Windows',
          debugShowCheckedModeBanner: false,
          theme: BiliTheme.buildForSkin(state.skin, fontScale: state.fontScale),
          home: const MainShell(),
        );
      },
    );
  }
}
