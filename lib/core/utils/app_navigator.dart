import 'package:material_ui/material_ui.dart';

import '../../features/messages/messages_page.dart';
import '../../features/player/bangumi_detail_page.dart';
import '../../features/player/live_player_page.dart';
import '../../features/player/video_detail_page.dart';
import '../../features/profile/space_page.dart';
import '../../features/search/search_page.dart';
import '../../models/message_models.dart';
import '../../models/video_models.dart';
import '../theme/bili_motion.dart';
import 'video_link.dart';
import 'share_address.dart';
import '../../widgets/bili_comment_section.dart';

class AppNavigator {
  AppNavigator._();

  static void _clearFocus() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  static void openVideo(
    BuildContext context, {
    required String bvid,
    int? aid,
    int? cid,
    VideoCue cue = const VideoCue(),
    int? targetRpid,
    int? targetRootRpid,
    String? title,
    String? cover,
  }) {
    final trimmed = bvid.trim();
    if (trimmed.isEmpty && (aid == null || aid <= 0)) return;
    _clearFocus();
    Navigator.of(context).push(
      BiliPageRoute(
        builder: (_) => VideoDetailPage(
          bvid: trimmed,
          initialAid: aid,
          initialCid: cid,
          initialCue: cue,
          targetRpid: targetRpid,
          targetRootRpid: targetRootRpid,
          initialTitle: title,
          initialCover: cover,
        ),
      ),
    );
  }

  static Future<void> openComments(
    BuildContext context, {
    required int oid,
    required int type,
    int? targetRpid,
    int? targetRootRpid,
    int ownerMid = 0,
    String ownerName = '',
    int totalHint = 0,
    ValueChanged<int>? onTotalChanged,
  }) async {
    if (oid <= 0 || type <= 0) return;
    _clearFocus();
    await showBiliDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 640,
          height: 720,
          child: BiliCommentSection(
            oid: oid,
            type: type,
            targetRpid: targetRpid,
            targetRootRpid: targetRootRpid,
            ownerMid: ownerMid,
            ownerName: ownerName,
            totalHint: totalHint,
            onTotalChanged: onTotalChanged,
            headerTitle: switch (type) {
              12 => '专栏评论',
              1 => '视频评论',
              _ => '动态评论',
            },
            onClose: () => Navigator.pop(ctx),
          ),
        ),
      ),
    );
  }

  static void openSpace(BuildContext context, int mid, {String? uname}) {
    if (mid <= 0) return;
    _clearFocus();
    Navigator.of(context).push(
      BiliPageRoute(
        builder: (_) => SpacePage(mid: mid, initialName: uname),
      ),
    );
  }

  static void openLiveRoom(BuildContext context, LiveRoomItem room) {
    if (room.roomId <= 0) return;
    _clearFocus();
    Navigator.of(context)
        .push(BiliPageRoute(builder: (_) => LivePlayerPage(room: room)));
  }

  static void openBangumi(BuildContext context, BangumiItem item) {
    if (item.seasonId <= 0) return;
    _clearFocus();
    Navigator.of(context).push(
      BiliPageRoute(
        builder: (_) => BangumiDetailPage(
          seasonId: item.seasonId,
          initialTitle: item.title,
          initialCover: item.cover,
        ),
      ),
    );
  }

  static int _addressSeq = 0;

  static Future<void> _resolveShare(
    BuildContext context,
    String input,
    int seq,
  ) async {
    final url = await ShareAddress.resolve(input);
    if (!context.mounted ||
        seq != _addressSeq ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    if (url == null || !openVideoAddress(context, url)) {
      BiliToast.show(context, '无法打开这条短链接，请粘贴完整的视频或番剧链接');
    }
  }

  static bool openVideoAddress(BuildContext context, String input) {
    final seq = ++_addressSeq;
    if (ShareAddress.shortUrl(input) != null) {
      _clearFocus();
      BiliToast.show(
        context,
        '正在解析视频短链接…',
        duration: const Duration(milliseconds: 1000),
      );
      _resolveShare(context, input, seq);
      return true;
    }
    final bangumi = ShareAddress.bangumi(input);
    if (bangumi != null) {
      _clearFocus();
      Navigator.of(context).push(
        BiliPageRoute(
          builder: (_) => BangumiDetailPage(
            seasonId: bangumi.season,
            initialEpisodeId: bangumi.episode,
            initialPosition: bangumi.time,
          ),
        ),
      );
      return true;
    }
    final target = NotificationTarget.parseVideoAddress(input);
    if (target == null) return false;
    openVideo(
      context,
      bvid: target.bvid,
      cue: target.cue,
      aid: target.oid > 0 ? target.oid : null,
      targetRpid: target.rpid,
      targetRootRpid: target.rootRpid,
    );
    return true;
  }

  static void openSearch(BuildContext context, {String initialKeyword = ''}) {
    if (openVideoAddress(context, initialKeyword)) return;
    _clearFocus();
    Navigator.of(context).push(
      BiliPageRoute(builder: (_) => SearchPage(initialKeyword: initialKeyword)),
    );
  }

  static void openDirectChat(
    BuildContext context, {
    required int mid,
    required String name,
    required String avatar,
  }) {
    if (mid <= 0) return;
    _clearFocus();
    Navigator.of(context).push(
      BiliPageRoute(
        builder: (_) => MessagesPage(
          initialDirectSession: WhisperSession(
            talkerId: mid,
            talkerName: name,
            talkerAvatar: avatar,
          ),
        ),
      ),
    );
  }
}
