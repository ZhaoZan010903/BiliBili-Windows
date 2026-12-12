import 'dart:async';
import 'dart:io';

import 'package:bili_windows/core/api/bili_http_client.dart';
import 'package:bili_windows/core/api/video_api.dart';
import 'package:bili_windows/core/theme/bili_theme.dart';
import 'package:bili_windows/models/video_models.dart';
import 'package:bili_windows/widgets/bili_comment_section.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> reply(
  int id, {
  int oid = 7,
  int root = 0,
  int? parent,
  List<Map<String, dynamic>> replies = const [],
  String? body,
}) => {
  'oid': '$oid',
  'rpid_str': '$id',
  'root': '$root',
  'parent': parent ?? root,
  'member': {'uname': '用户$id', 'mid': '101'},
  'content': {'message': body ?? '内容$id'},
  'rcount': root == 0 ? 256 : 0,
  'replies': replies,
};

Widget panel({
  int oid = 7,
  int? target = 102,
  int? root = 100,
  int type = 1,
  Duration Function()? position,
  VoidCallback? onDismiss,
}) {
  return MaterialApp(
    theme: BiliTheme.build(isDark: false),
    home: Scaffold(
      body: SizedBox(
        width: 354,
        child: BiliCommentSection(
          oid: oid,
          type: type,
          currentPosition: position,
          targetRpid: target,
          targetRootRpid: root,
          onTargetDismissed: onDismiss,
          onRequireLogin: () async => true,
        ),
      ),
    ),
  );
}

void main() {
  final client = BiliHttpClient.instance;
  late FutureOr<Map<String, dynamic>> Function(RequestOptions) respond;
  final calls = <RequestOptions>[];

  setUpAll(() async {
    await client.initLocal(useMemoryCookieJar: true);
    await client.cookieJar.saveFromResponse(
      Uri.parse('https://www.bilibili.com/'),
      [
        for (final name in ['buvid3', 'b_nut', 'bili_jct'])
          Cookie(name, 'test')
            ..domain = '.bilibili.com'
            ..path = '/',
      ],
    );
    // All requests, including submissions, terminate here. No test sends
    // comments, credentials or voting actions over the network.
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          calls.add(request);
          final data = await respond(request);
          handler.resolve(
            Response(requestOptions: request, statusCode: 200, data: data),
          );
        },
      ),
    );
  });
  setUp(calls.clear);

  test('message IDs preserve int64 precision and previews stay unique', () {
    const bigId = 973012345678901234;
    final child = CommentItem.fromJson(reply(bigId, root: 100));
    final root = CommentItem.fromJson(
      reply(100, replies: [reply(101, root: 100), reply(bigId, root: 100)]),
    );
    final next = root.withVisibleReply(child, posted: true);
    expect(next.replyCount, 256);
    expect(next.previewReplies.map((item) => item.rpid), [bigId, 101]);
  });

  test(
    'unknown root resolves exact sub-reply and its immediate parent',
    () async {
      respond = (request) {
        final key = request.queryParameters['root'];
        return {
          'data': {
            'root': switch (key) {
              102 => reply(102, root: 100, parent: 101),
              101 => reply(101, root: 100),
              _ => reply(
                100,
                replies: [for (int i = 200; i < 206; i++) reply(i, root: 100)],
              ),
            },
          },
        };
      };
      final root = await VideoApi.fetchCommentThread(
        oid: 7,
        targetRpid: 102,
        type: 17,
      );
      expect(root.rpid, 100);
      expect(root.previewReplies.map((item) => item.rpid), [101, 102, 200]);
      expect(calls.map((r) => r.queryParameters['root']), [102, 100, 101]);
      expect(calls.every((r) => r.queryParameters['type'] == 17), isTrue);
    },
  );

  test(
    'does not accept a result belonging to another comment section',
    () async {
      respond = (_) => {
        'data': {'root': reply(100, oid: 8)},
      };
      await expectLater(
        VideoApi.fetchCommentThread(oid: 7, targetRpid: 100),
        throwsA(isA<BiliApiException>()),
      );
    },
  );

  test(
    'deduplicating pinned replies does not prematurely end pagination',
    () async {
      respond = (_) => {
        'data': {
          'top': {'upper': reply(1)},
          'replies': [for (int i = 1; i <= 20; i++) reply(i)],
        },
      };
      final page = await VideoApi.fetchComments(oid: 7);
      expect(page.replies.length, 20);
      expect(page.replies.first.isPinned, isTrue);
      expect(page.isEnd, isFalse);
      expect(page.nextPage, 2);
    },
  );

  testWidgets(
    'highlights the target, preserves context and posts to the correct parent',
    (tester) async {
      final root = reply(
        100,
        replies: [
          for (int i = 201; i <= 204; i++) reply(i, root: 100),
          reply(102, root: 100, parent: 101),
          reply(101, root: 100),
        ],
      );
      respond = (r) => {
        'data': switch (r.uri.path) {
          '/x/v2/reply/detail' => {'root': root},
          '/x/v2/reply/add' => {
            'reply': reply(103, root: 100, parent: 102, body: '新回复'),
          },
          _ => {
            'page': {'count': 256},
            'replies': [reply(100)],
          },
        },
      };
      var dismissed = false;
      await tester.pumpWidget(
        panel(type: 12, onDismiss: () => dismissed = true),
      );
      await tester.pumpAndSettle();
      expect(find.text('已定位到消息中的评论'), findsOneWidget);
      expect(find.text('内容100'), findsOneWidget);
      expect(find.text('内容101'), findsOneWidget);
      expect(find.text('内容102'), findsOneWidget);
      await tester.tap(find.text('回复').at(2));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '新回复');
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(FilledButton),
          matching: find.text('回复'),
        ),
      );
      await tester.pumpAndSettle();
      final post = calls.singleWhere((c) => c.method == 'POST');
      expect(post.data, containsPair('root', 100));
      expect(post.data, containsPair('parent', 102));
      expect(post.data, containsPair('message', '回复 @用户102 :新回复'));
      expect(post.data, containsPair('type', 12));
      expect(find.text('刚刚发布'), findsOneWidget);
      expect(find.text('新回复'), findsOneWidget);
      await tester.tap(find.byTooltip('返回全部评论'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(dismissed, isTrue);
      expect(find.text('刚刚发布'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'opening a thread retains a deep reply and deduplicates its first page',
    (tester) async {
      final thread = reply(100, replies: [reply(102, root: 100)]);
      respond = (r) => {
        'data': switch (r.uri.path) {
          '/x/v2/reply/detail' => {'root': thread},
          '/x/v2/reply/reply' => {
            'replies': [reply(102, root: 100), reply(103, root: 100)],
          },
          _ => {
            'replies': [thread],
          },
        },
      };
      await tester.pumpWidget(panel(type: 17));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('点击查看'));
      await tester.pumpAndSettle();
      final dialog = find.byType(Dialog);
      expect(dialog, findsOneWidget);
      for (final id in [100, 102, 103]) {
        expect(
          find.descendant(of: dialog, matching: find.text('内容$id')),
          findsOneWidget,
        );
      }
      final query = calls
          .singleWhere((r) => r.uri.path.endsWith('/reply/reply'))
          .queryParameters;
      expect(query, containsPair('type', 17));
      expect(query, containsPair('root', 100));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'video and nested composers sample the current position independently',
    (tester) async {
      var clock = const Duration(seconds: 85);
      final thread = reply(100, replies: [reply(102, root: 100)]);
      respond = (request) => {
        'data': {
          'root': thread,
          'replies': request.uri.path.endsWith('/reply/reply')
              ? [reply(102, root: 100)]
              : [thread],
        },
      };
      await tester.pumpWidget(panel(position: () => clock));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('插入当前播放时间'));
      await tester.pumpAndSettle();
      expect(find.text('01:25 '), findsOneWidget);
      await tester.tap(find.textContaining('点击查看'));
      await tester.pumpAndSettle();
      clock = const Duration(seconds: 3710);
      final button = find.descendant(
        of: find.byType(Dialog),
        matching: find.byTooltip('插入当前播放时间'),
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('1:01:50 '), findsOneWidget);
      expect(calls.any((c) => c.method == 'POST'), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a new draft survives an in-flight post and double submission is blocked',
    (tester) async {
      final pending = Completer<Map<String, dynamic>>();
      respond = (r) {
        if (r.method == 'POST') return pending.future;
        return {
          'data': {
            'replies': [reply(90)],
          },
        };
      };
      await tester.pumpWidget(panel(root: null, target: null));
      await tester.pumpAndSettle();
      final editor = find.byType(TextField);
      await tester.enterText(editor, '第一条');
      await tester.pump();
      await tester.tap(find.text('发布'));
      await tester.tap(find.text('发布'));
      await tester.pump();
      await tester.enterText(editor, '下一条');
      pending.complete({
        'data': {'reply': reply(99, body: '第一条')},
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'POST'), hasLength(1));
      expect(find.text('第一条'), findsOneWidget);
      expect(tester.widget<TextField>(editor).controller!.text, '下一条');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'unavailable notification can be retried without losing the list',
    (tester) async {
      var retry = false;
      respond = (r) {
        if (r.uri.path.endsWith('/detail')) {
          if (!retry) return {'code': 12002, 'message': '该评论已删除'};
          return {
            'data': {'root': reply(102)},
          };
        }
        return {
          'data': {
            'replies': [reply(9)],
          },
        };
      };
      await tester.pumpWidget(panel(root: null));
      await tester.pumpAndSettle();
      expect(find.text('该评论已删除'), findsOneWidget);
      expect(find.text('内容9'), findsOneWidget);
      retry = true;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('内容102'), findsOneWidget);
      expect(find.text('内容9'), findsOneWidget);
    },
  );

  testWidgets('late thread cannot overwrite another video or leak its draft', (
    tester,
  ) async {
    final lateDetail = Completer<Map<String, dynamic>>();
    respond = (r) {
      if (r.uri.path.endsWith('/detail')) return lateDetail.future;
      final oid = r.queryParameters['oid'] as int;
      return {
        'data': {
          'replies': [reply(oid, oid: oid)],
        },
      };
    };
    await tester.pumpWidget(panel());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), '旧草稿');
    await tester.pumpWidget(panel(oid: 8, target: null, root: null));
    lateDetail.complete({
      'data': {
        'root': reply(100, replies: [reply(102, root: 100)]),
      },
    });
    await tester.pumpAndSettle();
    expect(find.text('旧草稿'), findsNothing);
    expect(find.text('内容102'), findsNothing);
    expect(find.text('内容8'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
