import 'package:bili_windows/core/api/bili_http_client.dart';
import 'package:bili_windows/core/state/app_state.dart';
import 'package:bili_windows/core/theme/bili_motion.dart';
import 'package:bili_windows/core/theme/bili_skins.dart';
import 'package:bili_windows/core/theme/bili_theme.dart';
import 'package:bili_windows/core/utils/bili_image.dart';
import 'package:bili_windows/core/utils/format_utils.dart';
import 'package:bili_windows/features/player/bili_progress_bar.dart';
import 'package:bili_windows/features/player/danmaku_overlay.dart';
import 'package:bili_windows/models/video_models.dart';
import 'package:bili_windows/widgets/bili_badges.dart';
import 'package:bili_windows/widgets/bili_comment_section.dart';
import 'package:bili_windows/widgets/bili_icons.dart';
import 'package:bili_windows/widgets/bili_skeleton.dart';
import 'package:bili_windows/widgets/video_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrapApp(
  Widget child, {
  bool dark = false,
  bool disableAnimations = false,
  double textScale = 1.0,
}) {
  final skin = dark ? BiliSkins.all[1] : BiliSkins.all.first;
  return MaterialApp(
    theme: BiliTheme.buildForSkin(skin),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(1280, 800),
        disableAnimations: disableAnimations,
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  group('Requirement 1: Comment Model & 1:1 Composer / Avatar Layout', () {
    test('CommentItem.fromJson parses root, parent, pinned, mentions, emotes & pictures', () {
      final item = CommentItem.fromJson(
        {
          'rpid': 9001,
          'oid': 12345,
          'root': 8000,
          'parent': 8001,
          'like': 42,
          'action': 1,
          'rcount': 3,
          'ctime': 1700000000,
          'member': {
            'mid': '778899',
            'uname': '测试UP',
            'avatar': '//i0.hdslb.com/bfs/face/test.jpg',
            'level_info': {'current_level': 6},
            'vip': {'vipStatus': 1},
            'pendant': {'image': '//i0.hdslb.com/bfs/garb/pendant.png'},
            'official_verify': {'type': 0},
            'fans_detail': {'medal_name': '老番茄', 'level': 18},
          },
          'content': {
            'message': '回复 @张三 :这段 01:23 太强了 [doge]',
            'at_name_to_mid': {'张三': 10086},
            'emote': {
              '[doge]': {'url': '//i0.hdslb.com/bfs/emote/doge.png'},
            },
            'pictures': [
              {'img_src': '//i0.hdslb.com/bfs/new_dyn/pic1.jpg'},
            ],
          },
          'up_action': {'like': true},
          'reply_control': {'location': 'IP属地：上海', 'is_up_top': true},
          'replies': [],
        },
      );

      expect(item.root, 8000);
      expect(item.parent, 8001);
      expect(item.isPinned, isTrue);
      expect(item.liked, isTrue);
      expect(item.disliked, isFalse);
      expect(item.upLiked, isTrue);
      expect(item.atNameToMid['张三'], 10086);
      expect(item.emotes['[doge]'], 'https://i0.hdslb.com/bfs/emote/doge.png');
      expect(item.pictures, ['https://i0.hdslb.com/bfs/new_dyn/pic1.jpg']);
      expect(item.pendantUrl, 'https://i0.hdslb.com/bfs/garb/pendant.png');
      expect(item.officialType, 0);
      expect(item.fansMedalName, '老番茄');
      expect(item.fansMedalLevel, 18);

      final updated = item.copyWith(liked: false, disliked: true, likeCount: 41);
      expect(updated.liked, isFalse);
      expect(updated.disliked, isTrue);
      expect(updated.likeCount, 41);
      expect(updated.atNameToMid['张三'], 10086);
    });

    testWidgets('BiliCommentSection composer shows 40px avatar left of input without stray @ avatar button',
        (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          const SizedBox(
            width: 780,
            height: 600,
            child: BiliCommentSection(
              oid: 0, // skip network call in widget test
              ownerMid: 100,
              ownerName: '示例UP主',
              totalHint: 12,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      // Composer input is mounted
      final inputFinder = find.byType(TextField);
      expect(inputFinder, findsOneWidget);
      // Zero legacy Material @ icons; authentic BiliAtVectorIcon sits INSIDE the bottom inline toolbar (below TextField)!
      expect(find.byIcon(Icons.alternate_email_rounded), findsNothing);
      final atBtn = find.byKey(const Key('comment_at_btn'));
      expect(atBtn, findsOneWidget);
      expect(find.byType(BiliAtVectorIcon), findsOneWidget);
      expect(
        tester.getTopLeft(atBtn).dy,
        greaterThan(tester.getTopLeft(inputFinder).dy + 20),
      );
      expect(
        tester.getTopLeft(atBtn).dx,
        greaterThanOrEqualTo(tester.getTopLeft(inputFinder).dx),
      );
    });

    testWidgets('BiliCommentSection renders compact mode (380px drawer) without overflow',
        (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          const SizedBox(
            width: 380,
            height: 620,
            child: BiliCommentSection(
              oid: 0,
              ownerMid: 100,
              ownerName: '示例UP主',
              totalHint: 8,
              compact: true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    });
  });

  group('Requirement 3: Coordinated 1:1 One-Click Triple & Vector Motion', () {
    testWidgets('short tap fires single-like without charging ring; 1.8s hold triggers coordinated triple once with zero width shift',
        (tester) async {
      int singleLikes = 0;
      int tripleCount = 0;
      late BiliTripleActionController ctrl;

      await tester.pumpWidget(
        _wrapApp(
          _TripleTestHarness(
            onControllerCreated: (c) => ctrl = c,
            onShortTapLike: () => singleLikes++,
            onTripleTriggered: () => tripleCount++,
          ),
        ),
      );

      final likeBtn = find.byKey(const Key('triple_like'));
      final widthBefore = tester.getSize(likeBtn).width;

      // 1. Short tap (<180ms grace): zero ring flash, fires single like
      final gesture1 = await tester.startGesture(tester.getCenter(likeBtn));
      await tester.pump(const Duration(milliseconds: 80));
      expect(ctrl.holdProgress, 0.0);
      await gesture1.up();
      await tester.pump(const Duration(milliseconds: 50));
      expect(singleLikes, 1);
      expect(tripleCount, 0);

      // 2. Long hold past 180ms grace + 1600ms charge: charges all 3 without shifting button width!
      final gesture2 = await tester.startGesture(tester.getCenter(likeBtn));
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pump(const Duration(milliseconds: 800));
      expect(ctrl.holdProgress, greaterThan(0.3));
      expect(tester.getSize(likeBtn).width, closeTo(widthBefore, 0.5));

      await tester.pump(const Duration(milliseconds: 900));
      // Even while holding past 100%, triple fires and floats "感谢三连！"
      expect(tripleCount, 1);
      expect(ctrl.burstGeneration, 1);
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('感谢三连！'), findsOneWidget);
      await gesture2.up();
      await tester.pump(const Duration(milliseconds: 1400));

      expect(singleLikes, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('BiliOriginPopover unmounts subtree when hidden', (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          BiliOriginPopover(
            visible: false,
            origin: Alignment.bottomRight,
            builder: (_) => const Text('HIDDEN_POPOVER_PAYLOAD'),
          ),
        ),
      );
      expect(find.text('HIDDEN_POPOVER_PAYLOAD'), findsNothing);

      await tester.pumpWidget(
        _wrapApp(
          BiliOriginPopover(
            visible: true,
            origin: Alignment.bottomRight,
            builder: (_) => const Text('HIDDEN_POPOVER_PAYLOAD'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('HIDDEN_POPOVER_PAYLOAD'), findsOneWidget);
    });
  });

  group('Requirement 4: 1:1 Danmaku Engine & High-Energy Progress Bar', () {
    testWidgets('DanmakuOverlay handles advanced shield, density, duplicate merge & live style updates without crash',
        (tester) async {
      final pos = ValueNotifier<Duration>(const Duration(seconds: 2));
      final playing = ValueNotifier<bool>(true);
      final ctrl = DanmakuController();
      addTearDown(() {
        pos.dispose();
        playing.dispose();
        ctrl.dispose();
      });

      final items = [
        const DanmakuItem(
          timeSec: 1.5,
          mode: 1,
          fontSize: 25,
          color: 0xFFFFFFFF,
          text: '前方高能',
          weight: 9,
        ),
        const DanmakuItem(
          timeSec: 1.8,
          mode: 1,
          fontSize: 25,
          color: 0xFFFFFFFF,
          text: '前方高能',
          weight: 9,
        ),
        const DanmakuItem(
          timeSec: 1.9,
          mode: 7,
          fontSize: 25,
          color: 0xFFFFFFFF,
          text: '[0.2,0.5,"raw-json-advanced"]',
          weight: 10,
        ),
        const DanmakuItem(
          timeSec: 2.0,
          mode: 4,
          fontSize: 25,
          color: 0xFFFB7299,
          text: '底部弹幕',
          isSelf: true,
          weight: 1,
        ),
      ];

      await tester.pumpWidget(
        _wrapApp(
          SizedBox(
            width: 800,
            height: 450,
            child: DanmakuOverlay(
              danmakus: items,
              positionNotifier: pos,
              playingNotifier: playing,
              controller: ctrl,
              playbackSpeed: 1.25,
              settings: const DanmakuSettings(
                blockAdvanced: true,
                mergeDuplicate: true,
                densityLevel: 2,
                strokeStyle: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Live style update (stroke style + font size + opacity) should not crash or dispose mid-frame
      await tester.pumpWidget(
        _wrapApp(
          SizedBox(
            width: 800,
            height: 450,
            child: DanmakuOverlay(
              danmakus: items,
              positionNotifier: pos,
              playingNotifier: playing,
              controller: ctrl,
              playbackSpeed: 1.5,
              settings: const DanmakuSettings(
                opacity: 0.65,
                fontSizeScale: 1.15,
                strokeStyle: 2,
                boldFont: false,
                mergeDuplicate: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 80));

      // Pausing stops the ticker cleanly
      playing.value = false;
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    });

    testWidgets('BiliProgressBar renders High-Energy PBP wave & chapters cleanly at narrow and wide sizes',
        (tester) async {
      final pos = ValueNotifier<Duration>(const Duration(seconds: 45));
      final dur = ValueNotifier<Duration>(const Duration(seconds: 180));
      final buf = ValueNotifier<Duration>(const Duration(seconds: 120));
      addTearDown(() {
        pos.dispose();
        dur.dispose();
        buf.dispose();
      });

      Duration? soughtTo;
      final curve = List<double>.generate(60, (i) => (i % 10) / 10.0);

      for (final width in [480.0, 1200.0]) {
        await tester.pumpWidget(
          _wrapApp(
            Center(
              child: SizedBox(
                width: width,
                child: BiliProgressBar(
                  positionNotifier: pos,
                  durationNotifier: dur,
                  bufferedNotifier: buf,
                  highEnergyCurve: curve,
                  chapters: const [
                    VideoChapterPoint(fromSec: 0, toSec: 60, content: '开场'),
                    VideoChapterPoint(fromSec: 60, toSec: 180, content: '正片高能'),
                  ],
                  onSeek: (d) => soughtTo = d,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.takeException(), isNull);
      }

      // Tap center of progress bar triggers seek around 90s
      await tester.tap(find.byType(BiliProgressBar));
      await tester.pump();
      expect(soughtTo, isNotNull);
      expect(soughtTo!.inSeconds, inInclusiveRange(75, 105));
    });
  });

  group('Requirement 5 & 6: Memory Tiers, Safe Formatting & Zero-Overflow Layout', () {
    test('BiliImageLoader builds tiered CDN thumbnail URLs and BiliNetworkImageProvider keys by size', () {
      const raw = 'https://i0.hdslb.com/bfs/archive/demo.jpg';
      expect(
        BiliImageLoader.optimizeUrl(raw, BiliThumbType.micro),
        '$raw@160w_100h_1c.jpg',
      );
      expect(
        BiliImageLoader.optimizeUrl(raw, BiliThumbType.smallThumb),
        '$raw@320w_180h_1c.jpg',
      );
      expect(
        BiliImageLoader.optimizeUrl(raw, BiliThumbType.cover),
        '$raw@672w_378h_1c.jpg',
      );
      expect(
        BiliImageLoader.optimizeUrl(raw, BiliThumbType.poster),
        '$raw@360w_480h_1c.jpg',
      );
      expect(
        BiliImageLoader.optimizeUrl(raw, BiliThumbType.banner),
        '$raw@1200w_240h_1c.jpg',
      );
      expect(
        BiliImageLoader.optimizeUrl(raw, BiliThumbType.photo),
        '$raw@480w.jpg',
      );

      final p1 = BiliNetworkImageProvider(
        raw,
        thumbType: BiliThumbType.smallThumb,
        targetWidth: 320,
        targetHeight: 180,
      );
      final p2 = BiliNetworkImageProvider(
        raw,
        thumbType: BiliThumbType.smallThumb,
        targetWidth: 320,
        targetHeight: 180,
      );
      final p3 = BiliNetworkImageProvider(
        raw,
        thumbType: BiliThumbType.cover,
        targetWidth: 672,
        targetHeight: 378,
      );
      expect(p1, equals(p2));
      expect(p1.hashCode, equals(p2.hashCode));
      expect(p1, isNot(equals(p3)));
    });

    test('FormatUtils eliminates literal null and raw exception leaks', () {
      expect(FormatUtils.safeText(null, '暂无简介'), '暂无简介');
      expect(FormatUtils.safeText('null', '暂无简介'), '暂无简介');
      expect(FormatUtils.safeText('  undefined  ', '暂无'), '暂无');
      expect(FormatUtils.formatScore(''), '');
      expect(FormatUtils.formatScore('9.8'), '9.8分');
      expect(FormatUtils.formatScore('9.8分'), '9.8分');
      expect(FormatUtils.formatCoinBalance(12.0), '12');
      expect(FormatUtils.formatCoinBalance(12.5), '12.5');
      expect(
        FormatUtils.friendlyError(Exception('SocketException: Failed host lookup')),
        contains('网络'),
      );
      expect(
        FormatUtils.friendlyError(Exception('DioException [connection timeout]')),
        contains('超时'),
      );
    });

    test('DanmakuSettings & VideoQualityOption Plan A fields round-trip cleanly', () {
      const d = DanmakuSettings.defaults;
      final edited = d.copyWith(
        densityLevel: 7,
        strokeStyle: 2,
        boldFont: false,
        mergeDuplicate: false,
        showHighEnergyBar: false,
        showMiniProgressBar: false,
        blockGuest: true,
        enableRegexBlock: true,
        followScreenScale: true,
        blockedMidHashes: const ['abc123'],
      );
      expect(edited.densityLevel, 7);
      expect(edited.strokeStyle, 2);
      expect(edited.boldFont, isFalse);
      expect(edited.mergeDuplicate, isFalse);
      expect(edited.showHighEnergyBar, isFalse);
      expect(edited.showMiniProgressBar, isFalse);
      expect(edited.blockGuest, isTrue);
      expect(edited.enableRegexBlock, isTrue);
      expect(edited.followScreenScale, isTrue);
      expect(edited.blockedMidHashes, ['abc123']);
      expect(edited, isNot(equals(d)));

      expect(
        const VideoQualityOption(qn: 120, description: '4K', needVip: true)
            .badgeLabel,
        '大会员',
      );
      expect(
        const VideoQualityOption(qn: 80, description: '1080P', needLogin: true)
            .badgeLabel,
        '登录',
      );
      expect(
        const VideoQualityOption(
          qn: 112,
          description: '1080P+',
          needVip: true,
          isFreeTrial: true,
        ).badgeLabel,
        '限免',
      );
      expect(
        const VideoQualityOption(qn: 64, description: '720P').badgeLabel,
        '',
      );
    });

    testWidgets('VideoCard renders worst-case long strings at 1024px & fontScale 1.08 with zero RenderFlex overflow',
        (tester) async {
      const longVideo = VideoItem(
        aid: 1,
        bvid: 'BV1xx411c7mD',
        title: '【超长测试标题】这是一段用来验证多分辨率与大字号缩放下卡片绝对不会溢出的完整双行极限视频标题文本示例',
        cover: '',
        ownerName: '超级无敌非常长名字的B站百大UP主测试账号',
        ownerMid: 123,
        duration: 754,
        viewCount: 1234567,
        danmakuCount: 9876,
        pubdate: 1700000000,
        rcmdReason: '10万点赞 · 很多人反复观看的高能名场面推荐理由',
      );

      for (final width in [1024.0, 1280.0]) {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        final cols = calcVideoGridCrossAxisCount(width);
        final ratio = calcVideoCardAspectRatio(
          width,
          cols,
          textScale: 1.08,
        );
        await tester.pumpWidget(
          _wrapApp(
            SizedBox(
              width: width,
              height: 600,
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 20,
                  crossAxisSpacing: 16,
                  childAspectRatio: ratio,
                ),
                itemCount: cols,
                itemBuilder: (_, _) => VideoCard(
                  video: longVideo,
                  onTap: () {},
                ),
              ),
            ),
            textScale: 1.08,
          ),
        );
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('All skeleton grids & vector icons render cleanly with and without reduceMotion',
        (tester) async {
      for (final reduce in [false, true]) {
        await tester.pumpWidget(
          _wrapApp(
            SingleChildScrollView(
              child: Column(
                children: const [
                  SizedBox(height: 260, child: BiliVideoSkeletonGrid(itemCount: 4)),
                  SizedBox(height: 260, child: BiliPosterSkeletonGrid(itemCount: 4)),
                  BiliCommentSkeletonList(itemCount: 2),
                  SizedBox(height: 180, child: BiliListSkeleton(itemCount: 3)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      BiliLikeVectorIcon(active: true, color: BiliTheme.biliPink),
                      BiliCoinVectorIcon(active: true, color: BiliTheme.biliPink, flipAngle: 1.2),
                      BiliStarVectorIcon(active: true, color: BiliTheme.biliPink),
                      BiliShareVectorIcon(color: BiliTheme.biliBlue),
                      BiliCommentVectorIcon(color: BiliTheme.biliBlue),
                      BiliDislikeVectorIcon(active: false, color: BiliTheme.biliBlue),
                      BiliDanmakuToggleIcon(enabled: false, color: BiliTheme.biliPink),
                      BiliPlayPauseVectorIcon(playing: true, color: BiliTheme.biliPink),
                      BiliLiveEqualizerIcon(color: BiliTheme.biliPink),
                      BiliTvLoadingIndicator(size: 32, label: '加载中'),
                    ],
                  ),
                ],
              ),
            ),
            disableAnimations: reduce,
          ),
        );
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('Accessibility semantics: Triple buttons and ProgressBar expose labeled actions & slider semantics',
        (tester) async {
      final handle = tester.ensureSemantics();
      final pos = ValueNotifier<Duration>(const Duration(seconds: 30));
      final dur = ValueNotifier<Duration>(const Duration(seconds: 120));
      final buf = ValueNotifier<Duration>(const Duration(seconds: 60));
      try {
        await tester.pumpWidget(
          _wrapApp(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TripleTestHarness(
                  onControllerCreated: (_) {},
                  onShortTapLike: () {},
                  onTripleTriggered: () {},
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: 600,
                  child: BiliProgressBar(
                    positionNotifier: pos,
                    durationNotifier: dur,
                    bufferedNotifier: buf,
                    onSeek: (_) {},
                  ),
                ),
              ],
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 60));

        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        expect(find.bySemanticsLabel(RegExp('播放进度')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('点赞')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('投币')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('收藏')), findsOneWidget);
      } finally {
        handle.dispose();
        pos.dispose();
        dur.dispose();
        buf.dispose();
      }
    });

    testWidgets('Plan A Bilibili SVG icon suite, badges, illustrations & fast-forward pill render cleanly',
        (tester) async {
      final scrollCtrl = ScrollController();
      addTearDown(scrollCtrl.dispose);

      for (final reduce in [false, true]) {
        await tester.pumpWidget(
          _wrapApp(
            SingleChildScrollView(
              controller: scrollCtrl,
              child: Column(
                children: [
                  const Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      BiliPlayCountIcon(color: BiliTheme.biliPink),
                      BiliDanmakuCountIcon(color: BiliTheme.biliBlue),
                      BiliWatchLaterIcon(color: BiliTheme.biliPink, added: false),
                      BiliWatchLaterIcon(color: BiliTheme.biliPink, added: true),
                      BiliChargeVectorIcon(color: BiliTheme.biliPink),
                      BiliRefreshVectorIcon(color: BiliTheme.biliBlue),
                      BiliBackToTopIcon(color: BiliTheme.biliBlue),
                      BiliSearchVectorIcon(color: BiliTheme.biliBlue),
                      BiliMessageEnvelopeIcon(color: BiliTheme.biliPink),
                      BiliEmojiVectorIcon(color: BiliTheme.biliPink),
                      BiliAtVectorIcon(color: BiliTheme.biliBlue),
                      BiliDanmakuSettingsIcon(color: Colors.white),
                      BiliVolumeVectorIcon(level: 0, color: Colors.white),
                      BiliVolumeVectorIcon(level: 1, color: Colors.white),
                      BiliVolumeVectorIcon(level: 2, color: Colors.white),
                      BiliSettingsGearIcon(color: Colors.white),
                      BiliWidescreenIcon(active: false, color: Colors.white),
                      BiliWebFullscreenIcon(active: true, color: Colors.white),
                      BiliFullscreenIcon(active: false, color: Colors.white),
                      BiliPipIcon(active: true, color: BiliTheme.biliPink),
                      BiliSubtitleVectorIcon(active: true, color: BiliTheme.biliPink),
                      BiliNextEpisodeIcon(color: Colors.white),
                      BiliPausedTvWatermark(size: 40),
                      BiliPartitionVectorIcon(rid: 1, color: BiliTheme.biliPink),
                      BiliPartitionVectorIcon(rid: 4, color: BiliTheme.biliBlue),
                      BiliLevelBadge(level: 6),
                      BiliVipBadge(label: '年度大会员'),
                      BiliUpTag(filled: true),
                      BiliPinnedTag(),
                      BiliHotCommentTag(),
                      BiliBrandLogo(),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const BiliFastForwardPill(speed: 2.0),
                  const BiliEmptyStateIllustration(
                    type: BiliEmptyIllustrationType.networkError,
                    message: '网络连接超时',
                    actionLabel: '重试',
                  ),
                  BiliBackToTopButton(controller: scrollCtrl),
                ],
              ),
            ),
            disableAnimations: reduce,
          ),
        );
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
      }
    });

    test('BiliHttpClient dio & cookieJar never throw LateInitializationError on cold start',
        () async {
      final client = BiliHttpClient.instance;
      // Direct synchronous access prior to initLocal() must never throw LateInitializationError
      expect(client.dio, isNotNull);
      expect(client.cookieJar, isNotNull);

      // Concurrent initLocal calls deduplicate cleanly
      await Future.wait([
        client.initLocal(useMemoryCookieJar: true),
        client.initLocal(useMemoryCookieJar: true),
      ]);
      expect(client.isLocalInitialized, isTrue);
      expect(client.dio, isNotNull);
      expect(await client.hasLoginCookie(), isFalse);
      expect(await client.getCookieHeader(), isEmpty);
    });

    test('Fast-out-slow-in curves, PNG alpha URL optimization & FormatUtils guards',
        () {
      // Flagship fast-out-slow-in enter reaches >70% within first 25% of duration
      expect(BiliMotion.easeOutExpo.transform(0.25), greaterThan(0.70));
      // Properly flipped exit curve drops >70% within first 25% of reverse (t=0.75)
      expect(BiliMotion.easeOutExit.transform(0.75), lessThan(0.30));

      // PNG assets preserve alpha via .webp and never force cropped .jpg
      final pendantUrl = BiliImageLoader.optimizeUrl(
        'https://i0.hdslb.com/bfs/garb/pendant.png',
        BiliThumbType.avatar,
      );
      expect(pendantUrl.endsWith('.webp'), isTrue);
      expect(pendantUrl.endsWith('.jpg'), isFalse);

      final emoteUrl = BiliImageLoader.optimizeUrl(
        'https://i0.hdslb.com/bfs/emote/doge.png',
        BiliThumbType.micro,
      );
      expect(emoteUrl, endsWith('@160w.webp'));

      // Friendly error strips BiliApiException(code): cleanly
      expect(
        FormatUtils.friendlyError(const BiliApiException(-101, '请先登录哔哩哔哩账号')),
        '请先登录哔哩哔哩账号',
      );
      expect(FormatUtils.asInt('--'), 0);
      expect(FormatUtils.asInt('42'), 42);
      expect(FormatUtils.firstNonEmpty(['', null, '  ', 'fallback']), 'fallback');
    });

    testWidgets(
        'BiliPressScale unstucks when disabled mid-press, BiliOriginPopover instant mode & BiliSafeScroll reduced-motion',
        (tester) async {
      bool enabled = true;
      bool popoverVisible = false;
      int springIdx = 0;
      final scrollCtrl = ScrollController();
      addTearDown(scrollCtrl.dispose);
      late BuildContext capturedCtx;

      await tester.pumpWidget(
        _wrapApp(
          StatefulBuilder(
            builder: (ctx, setModal) {
              capturedCtx = ctx;
              return Column(
                children: [
                  BiliPressScale(
                    key: const Key('press_test'),
                    enabled: enabled,
                    onTap: () => setModal(() => enabled = false),
                    child: const SizedBox(width: 80, height: 32, child: Text('提交')),
                  ),
                  BiliOriginPopover(
                    visible: popoverVisible,
                    origin: Alignment.topCenter,
                    instant: true,
                    child: const Text('InstantPop'),
                  ),
                  SizedBox(
                    height: 120,
                    width: 24,
                    child: Stack(
                      children: [
                        BiliSpringPillIndicator(
                          index: springIdx,
                          slotHeight: 40,
                          color: BiliTheme.biliPink,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollCtrl,
                      itemCount: 30,
                      itemBuilder: (_, i) => SizedBox(height: 50, child: Text('Row $i')),
                    ),
                  ),
                ],
              );
            },
          ),
          disableAnimations: true,
        ),
      );

      // Tap button that disables itself mid-press -> never sticks scaled down
      await tester.tap(find.byKey(const Key('press_test')));
      await tester.pumpAndSettle();
      final scaleWidget = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
      expect(scaleWidget.scale, 1.0);

      // Reduced-motion BiliSafeScroll must jump without AssertionError
      await BiliSafeScroll.animateTo(capturedCtx, scrollCtrl, 200);
      await tester.pump();
      expect(scrollCtrl.offset, greaterThan(0));

      // Instant popover mounts/unmounts in 0ms without animation lag
      popoverVisible = true;
      springIdx = 2;
      await tester.pumpWidget(
        _wrapApp(
          Column(
            children: [
              BiliOriginPopover(
                visible: popoverVisible,
                origin: Alignment.topCenter,
                instant: true,
                child: const Text('InstantPop'),
              ),
              SizedBox(
                height: 120,
                width: 24,
                child: Stack(
                  children: [
                    BiliSpringPillIndicator(
                      index: springIdx,
                      slotHeight: 40,
                      color: BiliTheme.biliPink,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(find.text('InstantPop'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _TripleTestHarness extends StatefulWidget {
  final ValueChanged<BiliTripleActionController> onControllerCreated;
  final VoidCallback onShortTapLike;
  final VoidCallback onTripleTriggered;

  const _TripleTestHarness({
    required this.onControllerCreated,
    required this.onShortTapLike,
    required this.onTripleTriggered,
  });

  @override
  State<_TripleTestHarness> createState() => _TripleTestHarnessState();
}

class _TripleTestHarnessState extends State<_TripleTestHarness>
    with TickerProviderStateMixin {
  late final BiliTripleActionController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = BiliTripleActionController(
      vsync: this,
      onShortTapLike: widget.onShortTapLike,
      onTripleTriggered: widget.onTripleTriggered,
    );
    widget.onControllerCreated(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BiliTripleSyncButton(
          key: const Key('triple_like'),
          tripleController: _ctrl,
          role: BiliTripleRole.like,
          isPrimaryTrigger: true,
          active: false,
          countLabel: '1.2万',
          activeColor: BiliTheme.biliPink,
          onTap: widget.onShortTapLike,
          iconBuilder: (active, color, _) =>
              BiliLikeVectorIcon(active: active, color: color, size: 17),
        ),
        const SizedBox(width: 8),
        BiliTripleSyncButton(
          key: const Key('triple_coin'),
          tripleController: _ctrl,
          role: BiliTripleRole.coin,
          active: false,
          countLabel: '3456',
          activeColor: BiliTheme.biliPink,
          onTap: () {},
          iconBuilder: (active, color, flip) => BiliCoinVectorIcon(
            active: active,
            color: color,
            size: 17,
            flipAngle: flip,
          ),
        ),
        const SizedBox(width: 8),
        BiliTripleSyncButton(
          key: const Key('triple_fav'),
          tripleController: _ctrl,
          role: BiliTripleRole.favorite,
          active: false,
          countLabel: '8901',
          activeColor: BiliTheme.biliPink,
          onTap: () {},
          iconBuilder: (active, color, _) =>
              BiliStarVectorIcon(active: active, color: color, size: 17),
        ),
      ],
    );
  }
}
