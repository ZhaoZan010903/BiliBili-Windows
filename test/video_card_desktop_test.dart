import 'package:bili_windows/core/theme/bili_theme.dart';
import 'package:bili_windows/models/video_models.dart';
import 'package:bili_windows/widgets/video_card.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _short = VideoItem(
  aid: 1,
  bvid: 'BV1xx411c7mD',
  title: '短标题',
  cover: '',
  ownerName: '甲',
  ownerMid: 1,
  rcmdReason: 'null',
);

const _long = VideoItem(
  aid: 2,
  bvid: 'BV2xx411c7mD',
  title:
      '超长标题包含中英文符号与表情🎵，用于验证不同宽度、多列网格和大字号的双行标题排版。'
      'Flutter on Windows',
  cover: '',
  ownerName: '另一名 UP 主',
  ownerMid: 2,
  duration: 39999,
  viewCount: 123456789,
  danmakuCount: 987654,
  rcmdReason: '大家都在看这个超长推荐理由',
);

Widget _grid(double width, double scale, {VoidCallback? onTap}) {
  final cols = calcVideoGridCrossAxisCount(width);
  return MaterialApp(
    theme: BiliTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, 700),
        textScaler: TextScaler.linear(scale),
      ),
      child: Scaffold(
        body: GridView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 20,
            crossAxisSpacing: 16,
            childAspectRatio: calcVideoCardAspectRatio(
              width,
              cols,
              textScale: scale,
            ),
          ),
          itemCount: 2,
          itemBuilder: (_, i) => VideoCard(
            video: i == 0 ? _short : _long,
            onTap: onTap ?? () {},
            onUpTap: () {},
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'Grid keeps 16:9 covers and aligns both author rows across widths and scales',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final width in [
        544.0,
        890.0,
        1056.0,
        1312.0,
        1851.0,
        2560.0,
        3840.0,
      ]) {
        tester.view.physicalSize = Size(width, 700);
        for (final scale in [0.85, 1.0, 1.35]) {
          await tester.pumpWidget(_grid(width, scale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('null'), findsNothing);
          final cover = tester.getSize(find.byType(AspectRatio).first);
          expect(cover.aspectRatio, closeTo(16 / 9, 0.001));
          expect(cover.width, inInclusiveRange(240, 400));
          final author1 = tester.getCenter(find.text('甲', findRichText: true));
          final author2 = tester.getCenter(
            find.text('另一名 UP 主', findRichText: true),
          );
          expect(author1.dy, closeTo(author2.dy, 1));
        }
      }
    },
  );

  testWidgets(
    'Secondary click copies the canonical video link without navigating',
    (tester) async {
      String? copied;
      var taps = 0;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(_grid(800, 1, onTap: () => taps++));
      await tester.tap(find.text('短标题'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.text('复制视频链接'), findsOneWidget);
      expect(find.text('复制 BV 号'), findsOneWidget);
      await tester.tap(find.text('复制视频链接'));
      await tester.pumpAndSettle();
      expect(copied, 'https://www.bilibili.com/video/BV1xx411c7mD/');
      expect(taps, 0);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
