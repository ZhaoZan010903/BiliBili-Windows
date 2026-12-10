import 'dart:ui' show Brightness;
import 'package:bili_windows/core/api/auth_api.dart';
import 'package:bili_windows/core/api/bili_http_client.dart';
import 'package:bili_windows/core/api/feed_api.dart';
import 'package:bili_windows/core/api/message_api.dart';
import 'package:bili_windows/core/api/search_api.dart';
import 'package:bili_windows/core/api/user_api.dart';
import 'package:bili_windows/core/api/video_api.dart';
import 'package:bili_windows/core/api/wbi_signer.dart';
import 'package:bili_windows/core/theme/bili_theme.dart';
import 'package:bili_windows/core/utils/bili_image.dart';
import 'package:bili_windows/core/utils/format_utils.dart';
import 'package:bili_windows/core/utils/rsa_encryptor.dart';
import 'package:bili_windows/models/message_models.dart';
import 'package:bili_windows/models/video_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FormatUtils', () {
    test('formats counts and durations accurately', () {
      expect(FormatUtils.formatCount(999), '999');
      expect(FormatUtils.formatCount(12500), '1.3万');
      expect(FormatUtils.formatCount(230000000), '2.3亿');
      expect(FormatUtils.formatDuration(65), '01:05');
      expect(FormatUtils.formatDuration(3661), '1:01:01');
      expect(FormatUtils.parseDurationString('12:34'), 754);
      expect(FormatUtils.stripHtmlTags('<em class="keyword">Flutter</em> B站'),
          'Flutter B站');
      expect(FormatUtils.normalizeUrl('//i0.hdslb.com/test.jpg'),
          'https://i0.hdslb.com/test.jpg');
    });
  });

  group('WbiSigner', () {
    test('extracts keys and signs query parameters with w_rid and wts', () {
      final signer = WbiSigner();
      signer.updateKeysFromUrls(
        'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png',
        'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png',
      );
      expect(signer.hasValidKeys, isTrue);
      final signed = signer.signParams({'foo': '114', 'bar': '514'});
      expect(signed['wts'], isNotEmpty);
      expect(signed['w_rid'], matches(RegExp(r'^[0-9a-f]{32}$')));
    });
  });

  group('Live Bilibili Public Web API Smoke Tests', () {
    String sampleBvid = '';
    int sampleAid = 0;
    int sampleCid = 0;

    setUpAll(() async {
      await BiliHttpClient.instance.init(useMemoryCookieJar: true);
    });

    test('official QR code login session', () async {
      final qr = await AuthApi.generateQrCode();
      expect(qr.url, contains('bilibili.com'));
      expect(qr.qrcodeKey, isNotEmpty);
    });

    test('official password login RSA key encryption & Geetest captcha session', () async {
      final rsa = await AuthApi.fetchRsaPublicKey();
      expect(rsa.hash, isNotEmpty);
      expect(rsa.key, contains('BEGIN PUBLIC KEY'));
      final encrypted = RsaEncryptor.encryptPkcs1Base64(rsa.key, '${rsa.hash}TestPass123');
      expect(encrypted.length, greaterThan(100));

      final captcha = await AuthApi.fetchLoginCaptcha();
      expect(captcha.token, isNotEmpty);
      expect(captcha.gt, isNotEmpty);
      expect(captcha.challenge, isNotEmpty);
    });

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
      sampleBvid = popular.first.bvid;
      sampleAid = popular.first.aid;
    });

    test('hot search words & suggestions', () async {
      final hotWords = await SearchApi.fetchHotWords();
      expect(hotWords, isNotEmpty);
      final suggestions = await SearchApi.fetchSuggestions('flutter');
      expect(suggestions, isNotEmpty);
    });

    test('search videos', () async {
      final videos = await SearchApi.searchVideos(keyword: 'Flutter', pageSize: 5);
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
      final latest = await FeedApi.fetchRegionFeed(rid: 1, page: 1, pageSize: 10);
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

    test('video detail, playurl, danmaku, full comments (fixed 3-item cap)', () async {
      final detail = await VideoApi.fetchVideoDetail(bvid: sampleBvid);
      expect(detail.bvid, sampleBvid);
      expect(detail.cid, greaterThan(0));
      sampleCid = detail.cid;
      sampleAid = detail.aid;

      final playUrl = await VideoApi.fetchPlayUrl(
        bvid: sampleBvid,
        cid: sampleCid,
        qn: 80,
      );
      expect(
        playUrl.dashVideos.isNotEmpty || (playUrl.fallbackDurl?.isNotEmpty ?? false),
        isTrue,
      );

      final danmakus = await VideoApi.fetchDanmakuXml(sampleCid);
      expect(danmakus, isA<List>());

      final comments = await VideoApi.fetchComments(oid: sampleAid);
      expect(comments.replies, isNotEmpty);

      // Verify newly added pro player APIs (videoshot, online viewers, player v2)
      final shot = await VideoApi.fetchVideoShot(bvid: sampleBvid, cid: sampleCid);
      expect(shot, isNotNull);
      expect(shot!.isValid, isTrue);
      final frame = shot.resolveFrame(10, 120);
      expect(frame, isNotNull);
      expect(frame!.imageUrl, startsWith('https://'));

      final online = await VideoApi.fetchOnlineTotal(bvid: sampleBvid, cid: sampleCid);
      expect(online, isNotEmpty);

      final v2 = await VideoApi.fetchPlayerV2(bvid: sampleBvid, cid: sampleCid);
      expect(v2.subtitles, isA<List<SubtitleTrackInfo>>());
      expect(v2.chapters, isA<List<VideoChapterPoint>>());

      if (playUrl.dashVideos.isNotEmpty) {
        final codecs = playUrl.availableCodecsForQuality(playUrl.currentQuality);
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
    });

    test('DASH codec & audio labeling + videoshot coordinate math', () {
      final avc = DashMediaStream.fromJson({
        'id': 80,
        'codecid': 7,
        'codecs': 'avc1.640033',
        'baseUrl': 'https://example.com/v1.m4s',
      });
      final hevc = DashMediaStream.fromJson({
        'id': 80,
        'codecid': 12,
        'codecs': 'hvc1.1.6.L120.90',
        'baseUrl': 'https://example.com/v2.m4s',
      });
      final av1 = DashMediaStream.fromJson({
        'id': 80,
        'codecid': 13,
        'codecs': 'av01.0.08M.08',
        'baseUrl': 'https://example.com/v3.m4s',
      });
      expect(avc.codecLabel, 'AVC');
      expect(hevc.codecLabel, 'HEVC');
      expect(av1.codecLabel, 'AV1');

      final flac = DashMediaStream(id: 30251, baseUrl: 'https://example.com/a1.m4s', bandwidth: 1000000);
      final dolby = DashMediaStream(id: 30250, baseUrl: 'https://example.com/a2.m4s', bandwidth: 500000);
      final hiAudio = DashMediaStream(id: 30280, baseUrl: 'https://example.com/a3.m4s', bandwidth: 192000);
      expect(flac.audioLabel, 'Hi-Res 无损');
      expect(dolby.audioLabel, '杜比全景声');
      expect(hiAudio.audioLabel, '192K 高音质');

      const shot = VideoShotData(
        images: ['https://example.com/sheet1.jpg', 'https://example.com/sheet2.jpg'],
        imgXLen: 10,
        imgYLen: 10,
        imgXSize: 160,
        imgYSize: 90,
        index: [0, 0, 5, 10, 15, 20],
      );
      final f = shot.resolveFrame(12, 100)!;
      expect(f.imageUrl, 'https://example.com/sheet1.jpg');
      expect(f.row, 0);
      expect(f.col, 2);
    });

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

    test('light and dark Bilibili themes build valid ThemeData', () {
      final light = BiliTheme.light();
      final dark = BiliTheme.dark();
      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
      expect(light.colorScheme.primary, BiliTheme.biliPink);
      expect(dark.colorScheme.primary, BiliTheme.biliPink);
    });
  });
}
