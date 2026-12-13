import 'package:bili_windows/app.dart';
import 'package:bili_windows/core/api/bili_http_client.dart';
import 'package:bili_windows/core/state/app_state.dart';
import 'package:bili_windows/core/theme/bili_theme.dart';
import 'package:bili_windows/features/auth/qr_login_dialog.dart';
import 'package:bili_windows/features/messages/messages_page.dart';
import 'package:bili_windows/features/player/danmaku_input_bar.dart';
import 'package:bili_windows/features/player/video_description.dart';
import 'package:bili_windows/features/search/search_page.dart';
import 'package:bili_windows/widgets/bili_skeleton.dart';
import 'package:bili_windows/widgets/video_card.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  final client = BiliHttpClient.instance;
  final state = AppState.instance;
  var signedIn = false;
  var expireQr = false;
  var failQr = false;
  var delaySearch = false;
  final requests = <String>[];
  final pending = <void Function()>[];

  setUpAll(() async {
    await client.initLocal(useMemoryCookieJar: true);
    client.dio.interceptors.insert(
      0,
      InterceptorsWrapper(
        onRequest: (q, h) {
          final path = q.uri.path;
          requests.add(path);
          var code = 0;
          Map<String, dynamic> data = {};
          if (path.endsWith('/nav')) {
            data = {'isLogin': signedIn, 'mid': 8, 'uname': '测试账号'};
          } else if (path.endsWith('/qrcode/generate')) {
            if (failQr) code = -400;
            data = {
              'url': 'https://example.org/login',
              'qrcode_key': 'example',
            };
          } else if (path.endsWith('/qrcode/poll')) {
            data = {'code': expireQr ? 86038 : 86101};
          } else if (path.endsWith('/search/type')) {
            data = {
              'result': [
                {'bvid': 'BV1xx411c7mD', 'title': '搜索结果', 'author': '测试作者'},
              ],
            };
          }
          void resolve() => h.resolve(
            Response(
              requestOptions: q,
              statusCode: 200,
              data: {'code': code, 'message': '获取失败', 'data': data},
            ),
          );
          if (delaySearch && path.endsWith('/search/type')) {
            pending.add(resolve);
          } else {
            resolve();
          }
        },
      ),
    );
  });

  void window(WidgetTester tester, {double width = 960, double scale = 1.35}) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 620);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Widget wrap(Widget child) => MaterialApp(
    theme: BiliTheme.light(),
    home: Scaffold(body: child),
  );

  testWidgets('Settings collapse below the width needed for both columns', (
    tester,
  ) async {
    window(tester, width: 1280, scale: 1);
    await tester.pumpWidget(const BiliWindowsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.text('去登录'), findsOneWidget);
    await tester.tap(find.text('应用设置'));
    await tester.pumpAndSettle();
    expect(find.text('去登录'), findsNothing);
    final heading = find.text('外观与操作');
    final keyboard = find.text('快捷键');
    expect(tester.getTopLeft(heading).dy, tester.getTopLeft(keyboard).dy);
    expect(
      tester.getTopLeft(heading).dx,
      tester.getTopLeft(find.text('历史记录')).dx,
    );
    tester.view.physicalSize = const Size(960, 620);
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(keyboard).dy,
      greaterThan(tester.getBottomLeft(find.text('默认开启弹幕')).dy),
    );
    await tester.ensureVisible(find.text('快捷键帮助'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Sorting keeps search filters and the grid origin stable while fetching',
    (tester) async {
      window(tester);
      await tester.pumpWidget(wrap(const SearchPage(initialKeyword: '绘画')));
      await tester.pumpAndSettle();
      final origin = tester.getTopLeft(find.byType(VideoCard));
      final filter = find.text('最多播放');
      final before = tester.getCenter(filter);
      delaySearch = true;
      addTearDown(() {
        delaySearch = false;
      });
      await tester.tap(filter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getCenter(filter), before);
      expect(find.byType(BiliVideoSkeletonGrid), findsOneWidget);
      expect(
        tester.getTopLeft(
          find
              .descendant(
                of: find.byType(BiliVideoSkeletonGrid),
                matching: find.byType(AspectRatio),
              )
              .first,
        ),
        origin,
      );
      expect(pending, hasLength(1));
      pending.removeAt(0)();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(VideoCard)), origin);
      await tester.tap(find.text('番剧'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(BiliSearchPosterSkeleton), findsOneWidget);
      expect(pending, hasLength(1));
      pending.removeAt(0)();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Message tabs preserve unread badges and present a single empty state',
    (tester) async {
      window(tester);
      signedIn = true;
      final refresh = state.refreshUser();
      await tester.pump(const Duration(milliseconds: 50));
      await refresh;
      try {
        await tester.pumpWidget(wrap(const MessagesPage()));
        await tester.pumpAndSettle();
        state.unreadNotifier.value = const UnreadSummary(
          whisper: 120,
          reply: 456,
          at: 32,
          like: 300,
        );
        await tester.pumpAndSettle();
        expect(find.text('99+'), findsNWidgets(3));
        expect(find.text('暂无私信'), findsOneWidget);
        expect(find.text('选择一个会话查看私信'), findsNothing);
        await tester.tap(find.text('回复我的'));
        await tester.pumpAndSettle();
        expect(find.text('暂无回复通知'), findsOneWidget);
        final count = requests
            .where((p) => p.endsWith('/msgfeed/reply'))
            .length;
        expect(count, greaterThan(0));
        await tester.tap(find.byTooltip('刷新消息'));
        await tester.pumpAndSettle();
        expect(
          requests.where((p) => p.endsWith('/msgfeed/reply')).length,
          count + 1,
        );
        await tester.tap(find.text('收到的赞'));
        await tester.pumpAndSettle();
        expect(find.text('暂无收到的赞'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        signedIn = false;
        state.unreadNotifier.value = const UnreadSummary();
        final refresh = state.refreshUser();
        await tester.pump(const Duration(milliseconds: 50));
        await refresh;
      }
    },
  );

  testWidgets(
    'Expired QR has one refresh action and a failed replacement cannot show the old QR',
    (tester) async {
      window(tester);
      await tester.pumpWidget(wrap(const QrLoginDialog()));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      expireQr = true;
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('刷新二维码'), findsOneWidget);
      expect(find.text('换一个二维码'), findsNothing);
      failQr = true;
      await tester.tap(find.text('刷新二维码'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('重试'), findsOneWidget);
      failQr = false;
      expireQr = false;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Danmaku input retains focus, text and actions on resize', (
    tester,
  ) async {
    window(tester);
    final field = TextEditingController();
    final focus = FocusNode();
    addTearDown(field.dispose);
    addTearDown(focus.dispose);
    var sent = 0;
    var opened = 0;
    Widget bar(double width, {bool sending = false}) => wrap(
      Center(
        child: SizedBox(
          width: width,
          child: DanmakuInputBar(
            controller: field,
            focusNode: focus,
            sending: sending,
            color: 0xFFFFFF,
            onSend: () => sent++,
            onStyle: () => opened++,
            status: '1.2 万人正在看',
          ),
        ),
      ),
    );
    await tester.pumpWidget(bar(710));
    expect(find.text('1.2 万人正在看'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '细节');
    await tester.pumpWidget(bar(320));
    expect(find.text('1.2 万人正在看'), findsNothing);
    expect(focus.hasFocus, isTrue);
    expect(field.text, '细节');
    await tester.tap(find.byTooltip('弹幕样式'));
    expect(opened, 1);
    await tester.tap(find.text('发送'));
    expect(sent, 1);
    await tester.pumpWidget(bar(320, sending: true));
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Description expands by rendered lines and adapts when resized', (
    tester,
  ) async {
    window(tester, scale: 1);
    const description = '这段简介在宽屏窗口里可以完整显示，缩小窗口后需要允许手动展开。';
    Widget display(double width) => wrap(
      Center(
        child: SizedBox(
          width: width,
          child: const VideoDescription(text: description),
        ),
      ),
    );
    await tester.pumpWidget(display(900));
    expect(find.text('展开简介'), findsNothing);
    await tester.pumpWidget(display(84));
    await tester.pumpAndSettle();
    await tester.tap(find.text('展开简介'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).maxLines,
      isNull,
    );
    await tester.tap(find.text('收起简介'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).maxLines,
      3,
    );
    await tester.pumpWidget(display(900));
    await tester.pumpAndSettle();
    expect(find.text('展开简介'), findsNothing);
  });
}
