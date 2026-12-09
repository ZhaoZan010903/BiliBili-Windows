import 'package:material_ui/material_ui.dart';
import '../../features/messages/messages_page.dart';
import '../../features/player/bangumi_detail_page.dart';
import '../../features/player/live_player_page.dart';
import '../../features/player/video_detail_page.dart';
import '../../features/profile/space_page.dart';
import '../../models/message_models.dart';
import '../../models/video_models.dart';

class AppNavigator {
  AppNavigator._();

  static void openVideo(
    BuildContext context, {
    required String bvid,
    int? aid,
    int? cid,
    String? title,
    String? cover,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoDetailPage(
          bvid: bvid,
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
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SpacePage(mid: mid, initialName: uname),
      ),
    );
  }

  static void openLiveRoom(BuildContext context, LiveRoomItem room) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LivePlayerPage(room: room),
      ),
    );
  }

  static void openBangumi(BuildContext context, BangumiItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BangumiDetailPage(
          seasonId: item.seasonId,
          initialTitle: item.title,
          initialCover: item.cover,
        ),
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
    Navigator.of(context).push(
      MaterialPageRoute(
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
