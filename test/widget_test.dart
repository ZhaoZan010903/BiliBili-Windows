import 'dart:ui' show Brightness;

import 'package:bili_windows/core/api/wbi_signer.dart';
import 'package:bili_windows/core/theme/bili_theme.dart';
import 'package:bili_windows/core/utils/format_utils.dart';
import 'package:bili_windows/models/video_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FormatUtils', () {
    test('comment text decodes quotes, emoji and ampersands exactly once', () {
      final comment = CommentItem.fromJson({
        'content': {
          'message': '1 < 2 &#34;干杯&#34; &#x1F37B; &amp;lt; &#55296;',
        },
      });
      expect(comment.message, '1 < 2 "干杯" 🍻 &lt; &#55296;');
    });

    test('formats counts and durations accurately', () {
      expect(FormatUtils.formatCount(999), '999');
      expect(FormatUtils.formatCount(12500), '1.3万');
      expect(FormatUtils.formatCount(230000000), '2.3亿');
      expect(FormatUtils.formatDuration(65), '01:05');
      expect(FormatUtils.formatDuration(3661), '1:01:01');
      expect(FormatUtils.parseDurationString('12:34'), 754);
      expect(
        FormatUtils.stripHtmlTags('<em class="keyword">Flutter</em> B站'),
        'Flutter B站',
      );
      expect(
        FormatUtils.normalizeUrl('//i0.hdslb.com/test.jpg'),
        'https://i0.hdslb.com/test.jpg',
      );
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

  group('Playback models and themes', () {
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

      final flac = DashMediaStream(
        id: 30251,
        baseUrl: 'https://example.com/a1.m4s',
        bandwidth: 1000000,
      );
      final dolby = DashMediaStream(
        id: 30250,
        baseUrl: 'https://example.com/a2.m4s',
        bandwidth: 500000,
      );
      final hiAudio = DashMediaStream(
        id: 30280,
        baseUrl: 'https://example.com/a3.m4s',
        bandwidth: 192000,
      );
      expect(flac.audioLabel, 'Hi-Res 无损');
      expect(dolby.audioLabel, '杜比全景声');
      expect(hiAudio.audioLabel, '192K 高音质');

      const shot = VideoShotData(
        images: [
          'https://example.com/sheet1.jpg',
          'https://example.com/sheet2.jpg',
        ],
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
