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
          initialTitle: title,
          initialCover: cover,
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
    Navigator.of(context).push(
      BiliPageRoute(
        builder: (_) => LivePlayerPage(room: room),
      ),
    );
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

  static void openSearch(BuildContext context, {String initialKeyword = ''}) {
    _clearFocus();
    Navigator.of(context).push(
      BiliPageRoute(
        builder: (_) => SearchPage(initialKeyword: initialKeyword),
      ),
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
