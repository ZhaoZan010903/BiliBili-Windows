import 'dart:io';

import 'package:bili_windows/app.dart';
import 'package:bili_windows/core/api/bili_http_client.dart';
import 'package:bili_windows/core/state/app_state.dart';
import 'package:bili_windows/core/theme/bili_theme.dart';
import 'package:bili_windows/features/dynamics/dynamics_page.dart';
import 'package:bili_windows/features/search/search_page.dart';
import 'package:bili_windows/features/shell/main_shell.dart';
import 'package:bili_windows/models/dynamic_models.dart';
import 'package:bili_windows/widgets/bili_comment_section.dart';
import 'package:bili_windows/widgets/bili_window_controls.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' show WindowCaptionButton;

const _post = <String, dynamic>{
  'id_str': '912345678901234567',
  'type': 'DYNAMIC_TYPE_DRAW',
  'basic': {'comment_id_str': '45678', 'comment_type': '11'},
  'modules': {
    'module_author': {'mid': '18', 'name': '动态作者'},
    'module_dynamic': {
      'desc': {'text': '今天更新了一篇图文动态'},
    },
    'module_stat': {
      'like': {'count': 6, 'status': false},
      'comment': {'count': '12'},
    },
  },
};

Widget _wrap(Widget content) {
  return MaterialApp(
    theme: BiliTheme.light(),
    home: MediaQuery(
      data: const MediaQueryData(
        size: Size(960, 620),
        textScaler: TextScaler.linear(1.35),
      ),
      child: Scaffold(body: content),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = BiliHttpClient.instance;
  var signedIn = false;
  var failLike = false;
  final sentLikes = <Map>[];
  final suggestions = <String>[];
  final batches = <int>[];

  setUpAll(() async {
    await client.initLocal(useMemoryCookieJar: true);
    await client.cookieJar.saveFromResponse(
      Uri.parse('https://api.bilibili.com/'),
      [
        Cookie('bili_jct', 'test')
          ..path = '/'
          ..domain = '.bilibili.com',
      ],
    );
    client.dio.interceptors.insert(
      0,
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final path = request.uri.path;
          Map<String, dynamic> data = {};
          var code = 0;
          if (path.endsWith('/nav')) {
            data = {'isLogin': signedIn, 'mid': 7, 'uname': '测试用户'};
          } else if (path.endsWith('/feed/all')) {
            data = {
              'items': [_post],
              'has_more': false,
            };
          } else if (path.endsWith('/dynamic_like/thumb')) {
            sentLikes.add(request.data as Map);
            code = failLike ? -403 : 0;
          } else if (path.endsWith('/reply')) {
            data = {
              'page': {'count': 15},
              'replies': [],
            };
          } else if (path.endsWith('/feed/rcmd')) {
            final batch = int.parse(request.uri.queryParameters['fresh_idx']!);
            batches.add(batch);
            final entry = {'bvid': 'BV1xx411c7mD', 'title': '第 $batch 批推荐'};
            data = {
              'item': [entry, entry],
            };
          } else if (path.endsWith('/suggest')) {
            suggestions.add(request.uri.queryParameters['term']!);
          }
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: {
                'code': code,
                'message': '测试拒绝',
                'data': data,
                if (path.endsWith('/suggest'))
                  'result': {
                    'tag': [
                      {'value': '桌面客户端'},
                      {'value': '桌面设计'},
                    ],
                  },
              },
            ),
          );
        },
      ),
    );
  });

  test('Original and repost have separate comment targets even with a quoted video', () {
    final item = DynamicItem.fromJson({
      'type': 'DYNAMIC_TYPE_FORWARD',
      'id_str': '912345678901234567',
      'orig': {
        'type': 'DYNAMIC_TYPE_AV',
        'id_str': '912345678901234566',
        'modules': {
          'module_dynamic': {
            'major': {
              'type': 'MAJOR_TYPE_ARCHIVE',
              'archive': {'aid': '456', 'bvid': 'BV1xx411c7mD'},
            },
          },
        },
      },
    });
    expect((item.commentId, item.commentType), (912345678901234567, 17));
    expect((item.origin!.commentId, item.origin!.commentType), (456, 1));
    final post = DynamicItem.fromJson(_post);
    expect((post.commentId, post.commentType), (45678, 11));
    expect(post.commentCount, 12);
    expect(
      post.withFeedback(liked: true).withFeedback(liked: true).likeCount,
      7,
    );
    final closed = DynamicItem.fromJson({
      ..._post,
      'modules': {
        'module_stat': {
          'comment': {'forbidden': true},
        },
      },
    });
    expect(closed.canComment, isFalse);
    expect(
      DynamicItem.fromJson({'type': 'DYNAMIC_TYPE_DRAW', 'id_str': '6'})
          .canComment,
      isFalse,
    );
  });

  testWidgets(
    'Refresh, input suggestions and keyboard selection at minimum window size',
    (tester) async {
      batches.clear();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 620);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_wrap(const MainShell()));
      await tester.pumpAndSettle();
      expect(find.text('第 1 批推荐'), findsOneWidget);
      await tester.tap(find.text('换一换'));
      await tester.pumpAndSettle();
      expect(find.text('第 2 批推荐'), findsOneWidget);
      expect(batches, [1, 2]);
      final field = find.byType(TextField);
      await tester.tap(field);
      await tester.enterText(field, '桌');
      await tester.pump();
      await tester.enterText(field, '桌面');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 230));
      await tester.pumpAndSettle();
      expect(suggestions, ['桌面']);
      expect(find.text('桌面客户端'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        tester.getTopLeft(find.byIcon(Icons.keyboard_return_rounded)).dy,
        greaterThan(tester.getTopLeft(find.text('搜索「桌面」')).dy),
      );
      await tester.tap(find.byTooltip('清空搜索内容'));
      await tester.pumpAndSettle();
      expect(find.text('桌面客户端'), findsNothing);
      expect(find.text('bilibili 热搜'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('bilibili 热搜'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'motion settings track monitor changes and preserve the wheel preference',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 790);
      tester.view.display.refreshRate = 165;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.display.resetRefreshRate);
      addTearDown(() => AppState.instance.setReduceMotion(false));
      addTearDown(() => AppState.instance.setSmoothWheel(true));
      await tester.pumpWidget(const BiliWindowsApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('应用设置'));
      await tester.pumpAndSettle();
      expect(find.text('自适应 · 165 Hz'), findsOneWidget);
      tester.view.display.refreshRate = 60;
      tester.binding.handleMetricsChanged();
      await tester.pumpAndSettle();
      expect(find.text('自适应 · 60 Hz'), findsOneWidget);
      await tester.tap(find.text('平滑滚动'));
      await tester.pumpAndSettle();
      expect(AppState.instance.smoothWheel, isFalse);
      await tester.tap(find.text('减少动态效果'));
      await tester.pumpAndSettle();
      expect(find.text('减少动态效果时暂停'), findsOneWidget);
      await tester.tap(find.text('减少动态效果'));
      await tester.pumpAndSettle();
      expect(AppState.instance.smoothWheel, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Secondary windows reserve caption space while the search field stays interactive',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 620);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_wrap(const SearchPage()));
      await tester.pumpAndSettle();
      expect(find.byType(WindowCaptionButton), findsNWidgets(3));
      final controls = tester.getRect(find.byType(BiliWindowControls));
      expect(controls.width, BiliWindowControls.width);
      expect(controls.right, 960);
      expect(
        tester.getRect(find.byType(TextField)).right,
        lessThan(controls.left),
      );
      await tester.enterText(find.byType(TextField), '单元测试');
      await tester.pump();
      expect(find.text('单元测试'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Dynamic actions post the dynamic ID, roll back failed votes and open the correct thread',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 620);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      signedIn = true;
      await tester.runAsync(AppState.instance.refreshUser);
      try {
        await tester.pumpWidget(_wrap(const DynamicsPage()));
        await tester.pumpAndSettle();
        expect(find.text('评论 12'), findsOneWidget);
        await tester.tap(find.text('点赞 6'));
        await tester.pumpAndSettle();
        expect(find.text('已点赞 7'), findsOneWidget);
        expect(sentLikes.single['dynamic_id'], _post['id_str']);
        expect(sentLikes.single['up'], 1);
        failLike = true;
        await tester.tap(find.text('已点赞 7'));
        await tester.pumpAndSettle();
        expect(sentLikes.last['up'], 2);
        expect(sentLikes, hasLength(2));
        expect(find.text('已点赞 7'), findsOneWidget);
        expect(find.text('取消点赞失败：测试拒绝'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        await tester.tap(find.text('评论 12'));
        await tester.pumpAndSettle();
        final section = tester.widget<BiliCommentSection>(
          find.byType(BiliCommentSection),
        );
        expect((section.oid, section.type, section.ownerMid), (45678, 11, 18));
        Navigator.of(tester.element(find.byType(BiliCommentSection))).pop();
        await tester.pumpAndSettle();
        expect(find.text('评论 15'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        signedIn = false;
        await tester.runAsync(AppState.instance.refreshUser);
      }
    },
  );
}
