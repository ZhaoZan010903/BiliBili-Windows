import 'dart:io';

import 'package:bili_windows/core/api/bili_http_client.dart';
import 'package:bili_windows/core/state/app_state.dart';
import 'package:bili_windows/core/theme/bili_theme.dart';
import 'package:bili_windows/features/messages/messages_page.dart';
import 'package:bili_windows/features/player/video_detail_page.dart';
import 'package:bili_windows/models/message_models.dart';
import 'package:bili_windows/models/video_models.dart';
import 'package:bili_windows/widgets/bili_comment_section.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'copying and reopening a comment URL preserves the exact AV and RPID',
    () {
      final item = CommentItem.fromJson({
        'type': 1,
        'oid': 170001,
        'rpid': 3123456789012345,
      }).copyWith(liked: true);
      final target = NotificationTarget.parseVideoAddress(
        item.videoCommentUrl!,
      );
      expect(target?.oid, 170001);
      expect(target?.rpid, 3123456789012345);
      expect(NotificationTarget.parseVideoAddress('AV170001')?.oid, 170001);
      expect(
        NotificationTarget.parseVideoAddress('BV1xx411c7mD')?.bvid,
        'BV1xx411c7mD',
      );
      expect(NotificationTarget.parseVideoAddress('av0'), isNull);
      expect(
        NotificationTarget.parseVideoAddress('https://example.org/video/av1'),
        isNull,
      );
      expect(NotificationTarget.parseVideoAddress('搜索关键词'), isNull);
    },
  );

  test('incoming reply uses source_id, not the feed, parent or root ID', () {
    final message = ReplyMessageItem.fromJson({
      'id': '55',
      'user': {'mid': '66'},
      'item': {
        'subject_id': '170001',
        'root_id': '111',
        'source_id': '917312345678901234',
        'target_id': '222',
        'uri': '//www.bilibili.com/video/BV1xx411c7mD/#reply111',
      },
    });
    expect(message.target.bvid, 'BV1xx411c7mD');
    expect(message.target.oid, 170001);
    expect(message.target.rootRpid, 111);
    expect(message.target.rpid, 917312345678901234);
    expect(message.target.canLocate, isTrue);
  });

  test('mentions support native AV paths and incomplete web data', () {
    final message = AtMessageItem.fromJson({
      'item': {
        'native_uri': 'bilibili://video/170001?root_id=100&rpid=102',
        'uri': 'https://www.bilibili.com/video/av170001#reply100',
      },
    });
    expect(message.target.oid, 170001);
    expect(message.target.rpid, 102);
    expect(message.target.rootRpid, 100);
    expect(message.target.webUrl?.scheme, 'https');
  });

  test('likes distinguish video IDs from comment IDs', () {
    NotificationTarget like(Map<String, dynamic> item) =>
        LikeMessageItem.fromJson({'item': item}).target;
    final comment = like({
      'type': 'reply',
      'item_id': '909',
      'uri': 'https://www.bilibili.com/video/av170001/',
    });
    expect(comment.oid, 170001);
    expect(comment.rpid, 909);
    final video = like({'business': '视频', 'item_id': '170001'});
    expect(video.oid, 170001);
    expect(video.isVideo, isTrue);
    expect(video.rpid, isNull);
    expect(
      like({'type': 'reply', 'item_id': 33, 'business_id': 1}).isVideo,
      isFalse,
    );
  });

  test('fragment anchors work and external URLs cannot open automatically', () {
    final target = NotificationTarget.fromItem({
      'uri': 'https://www.bilibili.com/video/BV1xx411c7mD/#reply574',
    }, NotificationKind.at);
    expect(target.rpid, 574);
    for (final uri in [
      'file:///other',
      'https://bilibili.com.example.org/video/av44',
      'https://example.org@www.bilibili.com/video/av44',
    ]) {
      final other = NotificationTarget.fromItem({
        'uri': uri,
      }, NotificationKind.like);
      expect(other.webUrl, isNull);
      expect(other.isVideo, isFalse);
    }
  });

  testWidgets(
    'feed pagination, dynamic thread and video route keep their IDs',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final client = BiliHttpClient.instance;
      await client.initLocal(useMemoryCookieJar: true);
      await client.cookieJar.saveFromResponse(
        Uri.parse('https://www.bilibili.com/'),
        [
          for (final name in ['buvid3', 'b_nut'])
            Cookie(name, 'test')
              ..domain = '.bilibili.com'
              ..path = '/',
        ],
      );
      bool signedIn = true;
      final requests = <RequestOptions>[];
      final first = {
        'id': 333,
        'user': {'nickname': '测试用户', 'mid': 111},
        'item': {
          'source_id': 102,
          'root_id': 100,
          'subject_id': 170001,
          'business_id': 1,
          'source_content': '视频回复',
          'business': '视频',
        },
      };
      final second = {
        'id': 332,
        'user': {'nickname': '另一位用户', 'mid': 123},
        'item': {
          'source_id': 205,
          'subject_id': 308,
          'business_id': 17,
          'source_content': '动态回复',
          'business': '动态',
        },
      };
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (r, handler) {
            requests.add(r);
            final data = switch (r.uri.path) {
              '/x/web-interface/nav' => {
                'isLogin': signedIn,
                'mid': 99,
                'uname': '测试账号',
              },
              '/x/msgfeed/reply' => {
                'items': [first, if (r.queryParameters['id'] == 333) second],
                'cursor': {'time': 12345, 'id': '333', 'is_end': false},
              },
              '/x/v2/reply/detail' => {
                'root': {
                  'oid': 308,
                  'rpid': 205,
                  'member': {'uname': '回复者'},
                  'content': {'message': '目标评论正文'},
                },
              },
              _ => <String, dynamic>{},
            };
            handler.resolve(
              Response(
                requestOptions: r,
                data: {'data': data, 'code': 0},
                statusCode: 200,
              ),
            );
          },
        ),
      );
      await tester.runAsync(AppState.instance.refreshUser);
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: BiliTheme.light(),
            home: const Scaffold(body: MessagesPage()),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('回复我的'));
        await tester.pumpAndSettle();
        expect(find.text('视频回复'), findsOneWidget);
        await tester.tap(find.text('加载更早的消息'));
        await tester.pumpAndSettle();
        expect(find.text('视频回复'), findsOneWidget);
        expect(find.text('动态回复'), findsOneWidget);
        expect(find.text('加载更早的消息'), findsNothing);
        final page = requests.lastWhere(
          (r) => r.uri.path == '/x/msgfeed/reply',
        );
        expect(page.queryParameters['reply_time'], 12345);
        await tester.tap(find.text('动态回复'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<BiliCommentSection>(find.byType(BiliCommentSection))
              .type,
          17,
        );
        expect(find.text('目标评论正文'), findsOneWidget);
        Navigator.pop(tester.element(find.byType(BiliCommentSection)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('定位评论').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 280));
        final video = tester.widget<VideoDetailPage>(
          find.byType(VideoDetailPage),
        );
        expect(video.initialAid, 170001);
        expect(video.targetRpid, 102);
        expect(video.targetRootRpid, 100);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        signedIn = false;
        await tester.runAsync(AppState.instance.refreshUser);
      }
    },
  );
}
