import 'package:bili_windows/core/api/auth_api.dart';
import 'package:bili_windows/core/api/bili_http_client.dart';
import 'package:bili_windows/core/api/feed_api.dart';
import 'package:bili_windows/core/api/message_api.dart';
import 'package:bili_windows/core/api/search_api.dart';
import 'package:bili_windows/core/api/user_api.dart';
import 'package:bili_windows/core/api/video_api.dart';
import 'package:bili_windows/core/utils/bili_image.dart';
import 'package:bili_windows/core/utils/rsa_encryptor.dart';
import 'package:bili_windows/models/message_models.dart';
import 'package:bili_windows/models/video_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Live Bilibili Public Web API Smoke Tests', () {
    setUpAll(() async {
      await BiliHttpClient.instance.init(useMemoryCookieJar: true);
    });

    test('official QR code login session', () async {
      final qr = await AuthApi.generateQrCode();
      expect(qr.url, contains('bilibili.com'));
      expect(qr.qrcodeKey, isNotEmpty);
    });

    test(
      'official password login RSA key encryption & Geetest captcha session',
      () async {
        final rsa = await AuthApi.fetchRsaPublicKey();
        expect(rsa.hash, isNotEmpty);
        expect(rsa.key, contains('BEGIN PUBLIC KEY'));
        final encrypted = RsaEncryptor.encryptPkcs1Base64(
          rsa.key,
          '${rsa.hash}TestPass123',
        );
        expect(encrypted.length, greaterThan(100));

        final captcha = await AuthApi.fetchLoginCaptcha();
        expect(captcha.token, isNotEmpty);
        expect(captcha.gt, isNotEmpty);
        expect(captcha.challenge, isNotEmpty);
      },
    );

    test('home recommend & popular', () async {
      final rcmd = await FeedApi.fetchRecommend(pageSize: 6);
      expect(rcmd, isNotEmpty);
      final coverBytes = await BiliImageLoader.instance.load(
        rcmd.first.cover,
        type: BiliThumbType.cover,
      );
      expect(coverBytes, isNotNull);
      expect(coverBytes!.length, greaterThan(1000));
      final popular = await FeedApi.fetchPopular(page: 1, pageSize: 5);
      expect(popular, isNotEmpty);
      expect(popular.first.bvid, isNotEmpty);
    });

    test('hot search words & suggestions', () async {
      final hotWords = await SearchApi.fetchHotWords();
      expect(hotWords, isNotEmpty);
      final suggestions = await SearchApi.fetchSuggestions('flutter');
      expect(suggestions, isNotEmpty);
    });

    test('search videos', () async {
      final videos = await SearchApi.searchVideos(
        keyword: 'Flutter',
        pageSize: 5,
      );
      expect(videos, isNotEmpty);
    });

    test('ranking feed', () async {
      final ranking = await FeedApi.fetchRanking(rid: 0);
      expect(ranking, isNotEmpty);
    });

    test('pgc bangumi index', () async {
      final pgc = await FeedApi.fetchPgcIndex(seasonType: 1, pageSize: 6);
      expect(pgc, isNotEmpty);
    });

    test('live rooms feed & live play info', () async {
      final rooms = await FeedApi.fetchLiveRooms(parentAreaId: 0, pageSize: 6);
      expect(rooms, isNotEmpty);
      final liveInfo = await VideoApi.fetchLivePlayInfo(rooms.first.roomId);
      expect(liveInfo.streamUrl, isNotEmpty);
    });

    test('partition latest & hot feeds (fixed -404)', () async {
      final latest = await FeedApi.fetchRegionFeed(
        rid: 1,
        page: 1,
        pageSize: 10,
      );
      expect(latest, isNotEmpty);
      final hot = await FeedApi.fetchRegionHot(rid: 1);
      expect(hot, isNotEmpty);
    });

    test('UP space profile & uploaded videos (fixed -352 / 412)', () async {
      final info = await UserApi.fetchUpSpaceInfo(946974);
      expect(info.name, isNotEmpty);
      expect(info.follower, greaterThan(0));
      final videos = await UserApi.fetchUpVideos(
        mid: 946974,
        page: 1,
        pageSize: 10,
        ownerName: info.name,
      );
      expect(videos.items, isNotEmpty);
      expect(videos.total, greaterThan(0));
    });

    test(
      'video detail, playurl, danmaku, full comments (fixed 3-item cap)',
      () async {
        const sampleBvid = 'BV1xx411c7mD';
        final detail = await VideoApi.fetchVideoDetail(bvid: sampleBvid);
        expect(detail.bvid, sampleBvid);
        expect(detail.cid, greaterThan(0));
        final sampleCid = detail.cid;
        final sampleAid = detail.aid;

        final playUrl = await VideoApi.fetchPlayUrl(
          bvid: sampleBvid,
          cid: sampleCid,
          qn: 80,
        );
        expect(
          playUrl.dashVideos.isNotEmpty ||
              (playUrl.fallbackDurl?.isNotEmpty ?? false),
          isTrue,
        );

        final danmakus = await VideoApi.fetchDanmakuXml(sampleCid);
        expect(danmakus, isA<List>());

        final comments = await VideoApi.fetchComments(oid: sampleAid);
        expect(comments.replies, isNotEmpty);

        // Verify newly added pro player APIs (videoshot, online viewers, player v2)
        final shot = await VideoApi.fetchVideoShot(
          bvid: sampleBvid,
          cid: sampleCid,
        );
        expect(shot, isNotNull);
        expect(shot!.isValid, isTrue);
        final frame = shot.resolveFrame(10, 120);
        expect(frame, isNotNull);
        expect(frame!.imageUrl, startsWith('https://'));

        final online = await VideoApi.fetchOnlineTotal(
          bvid: sampleBvid,
          cid: sampleCid,
        );
        expect(online, isNotEmpty);

        final v2 = await VideoApi.fetchPlayerV2(
          bvid: sampleBvid,
          cid: sampleCid,
        );
        expect(v2.subtitles, isA<List<SubtitleTrackInfo>>());
        expect(v2.chapters, isA<List<VideoChapterPoint>>());

        if (playUrl.dashVideos.isNotEmpty) {
          final codecs = playUrl.availableCodecsForQuality(
            playUrl.currentQuality,
          );
          expect(codecs, isNotEmpty);
          final pickedHevc = playUrl.pickVideoStream(
            playUrl.currentQuality,
            preferredCodec: 'HEVC',
          );
          expect(pickedHevc, isNotNull);
          if (codecs.contains('HEVC')) {
            expect(pickedHevc!.codecLabel, 'HEVC');
          }
        }
      },
    );

    test('message models & live VC user cards batch lookup', () async {
      final msg = WhisperMessage.fromJson({
        'msg_key': 1,
        'msg_seqno': 2,
        'sender_uid': 100,
        'receiver_id': 200,
        'msg_type': 1,
        'content': '{"content":"你好B站"}',
        'timestamp': 1700000000,
      });
      expect(msg.displayText, '你好B站');

      final cards = await MessageApi.fetchUserCardsBatch([2, 208259]);
      expect(cards, isNotEmpty);
    });
  });
}
