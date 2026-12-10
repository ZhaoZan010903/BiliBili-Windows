import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../constants/bili_constants.dart';
import '../state/app_state.dart';
import '../utils/format_utils.dart';
import '../../models/message_models.dart';
import 'bili_http_client.dart';

class MessageApi {
  MessageApi._();
  static final BiliHttpClient _client = BiliHttpClient.instance;
  static const String _vcBase = 'https://api.vc.bilibili.com';
  static const Map<String, String> _msgHeaders = {
    'Referer': 'https://message.bilibili.com/',
    'Origin': 'https://message.bilibili.com',
  };
  static final Uuid _uuid = Uuid();

  static Future<UnreadSummary> fetchUnreadSummary() async {
    int at = 0;
    int reply = 0;
    int like = 0;
    int whisper = 0;

    if (!await _client.hasLoginCookie()) {
      return const UnreadSummary();
    }

    await Future.wait([
      () async {
        try {
          final r = await _client.getJson(
            '${BiliConstants.apiBase}/x/msgfeed/unread',
            headers: _msgHeaders,
          );
          final d = r['data'];
          if (d is Map) {
            at = (d['at'] as num?)?.toInt() ?? 0;
            reply = (d['reply'] as num?)?.toInt() ?? 0;
            like = (d['like'] as num?)?.toInt() ?? 0;
          }
        } catch (_) {}
      }(),
      () async {
        try {
          final r = await _client.getJson(
            '$_vcBase/session_svr/v1/session_svr/single_unread',
            headers: _msgHeaders,
            params: {'build': 0, 'mobi_app': 'web'},
          );
          final d = r['data'];
          if (d is Map) {
            whisper = ((d['unfollow_unread'] as num?)?.toInt() ?? 0) +
                ((d['follow_unread'] as num?)?.toInt() ?? 0);
          }
        } catch (_) {}
      }(),
    ]);

    return UnreadSummary(at: at, reply: reply, like: like, whisper: whisper);
  }

  static Future<List<AtMessageItem>> fetchAtMessages() async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/msgfeed/at',
      headers: _msgHeaders,
      params: {'build': 0, 'mobi_app': 'web'},
    );
    final items = json['data']?['items'] as List? ?? const [];
    return items
        .whereType<Map>()
        .map((e) => AtMessageItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<List<ReplyMessageItem>> fetchReplyMessages() async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/msgfeed/reply',
      headers: _msgHeaders,
      params: {'build': 0, 'mobi_app': 'web'},
    );
    final items = json['data']?['items'] as List? ?? const [];
    return items
        .whereType<Map>()
        .map((e) => ReplyMessageItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<List<LikeMessageItem>> fetchLikeMessages() async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/msgfeed/like',
      headers: _msgHeaders,
      params: {'build': 0, 'mobi_app': 'web'},
    );
    final total = json['data']?['total'];
    final items = (total is Map ? total['items'] : null) as List? ?? const [];
    return items
        .whereType<Map>()
        .map((e) => LikeMessageItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Fetches private message sessions & hydrates talker avatars/nicknames in batch.
  static Future<List<WhisperSession>> fetchWhisperSessions() async {
    final json = await _client.getJson(
      '$_vcBase/session_svr/v1/session_svr/get_sessions',
      headers: _msgHeaders,
      params: {
        'session_type': 1,
        'group_fold': 1,
        'unfollow_fold': 0,
        'sort_rule': 2,
        'size': 30,
        'build': 0,
        'mobi_app': 'web',
      },
    );
    final list = json['data']?['session_list'] as List? ?? const [];
    final sessions = <WhisperSession>[];
    final uids = <int>[];

    for (final raw in list) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final talkerId = (m['talker_id'] as num?)?.toInt() ?? 0;
      if (talkerId <= 0) continue;
      uids.add(talkerId);

      String preview = '';
      int ts = (m['session_ts'] as num?)?.toInt() ?? 0;
      if (ts > 100000000000000) {
        ts = ts ~/ 1000000;
      } else if (ts > 100000000000) {
        ts = ts ~/ 1000;
      }
      if (m['last_msg'] is Map) {
        final msg = WhisperMessage.fromJson(
          Map<String, dynamic>.from(m['last_msg']),
        );
        preview = msg.displayText;
        if (msg.timestamp > 0) ts = msg.timestamp;
      }

      String name = '用户 $talkerId';
      String avatar = '';
      if (m['account_info'] is Map) {
        name = m['account_info']['name']?.toString() ?? name;
        avatar = FormatUtils.normalizeUrl(m['account_info']['pic_url']?.toString());
      }

      sessions.add(
        WhisperSession(
          talkerId: talkerId,
          talkerName: name,
          talkerAvatar: avatar,
          unreadCount: (m['unread_count'] as num?)?.toInt() ?? 0,
          ackSeqno: (m['ack_seqno'] as num?)?.toInt() ?? 0,
          maxSeqno: (m['max_seqno'] as num?)?.toInt() ?? 0,
          lastMessagePreview: preview,
          lastTimestamp: ts,
        ),
      );
    }

    if (uids.isNotEmpty) {
      final cards = await fetchUserCardsBatch(uids);
      return sessions.map((s) {
        final info = cards[s.talkerId];
        if (info == null) return s;
        return s.copyWith(
          talkerName: info.name.isNotEmpty ? info.name : s.talkerName,
          talkerAvatar: info.face.isNotEmpty ? info.face : s.talkerAvatar,
        );
      }).toList();
    }
    return sessions;
  }

  static Future<Map<int, ({String name, String face})>> fetchUserCardsBatch(
    List<int> uids,
  ) async {
    final map = <int, ({String name, String face})>{};
    if (uids.isEmpty) return map;
    final unique = uids.where((id) => id > 0).toSet().take(30).toList();
    try {
      final r = await _client.getJson(
        '$_vcBase/account/v1/user/cards',
        headers: _msgHeaders,
        params: {'uids': unique.join(',')},
      );
      final data = r['data'];
      if (data is List) {
        for (final item in data) {
          if (item is Map) {
            final mid = (item['mid'] as num?)?.toInt() ?? 0;
            if (mid > 0) {
              map[mid] = (
                name: item['name']?.toString() ?? '',
                face: FormatUtils.normalizeUrl(item['face']?.toString()),
              );
            }
          }
        }
      }
    } catch (_) {}

    // Fallback for any missing user via public /x/web-interface/card
    final missing = unique.where((id) => !map.containsKey(id)).take(12).toList();
    if (missing.isNotEmpty) {
      await Future.wait(missing.map((mid) async {
        try {
          final r = await _client.getJson(
            '${BiliConstants.apiBase}/x/web-interface/card',
            params: {'mid': mid, 'photo': false},
          );
          final card = r['data']?['card'];
          if (card is Map) {
            map[mid] = (
              name: card['name']?.toString() ?? '',
              face: FormatUtils.normalizeUrl(card['face']?.toString()),
            );
          }
        } catch (_) {}
      }));
    }
    return map;
  }

  static Future<List<WhisperMessage>> fetchSessionMessages({
    required int talkerId,
    int size = 35,
  }) async {
    final json = await _client.getJson(
      '$_vcBase/svr_sync/v1/svr_sync/fetch_session_msgs',
      headers: _msgHeaders,
      params: {
        'talker_id': talkerId,
        'session_type': 1,
        'size': size,
        'sender_device_id': 1,
        'build': 0,
        'mobi_app': 'web',
      },
    );
    final raw = json['data']?['messages'] as List? ?? const [];
    final list = raw
        .whereType<Map>()
        .map((e) => WhisperMessage.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    // API returns newest-first; reverse for chronological chat display
    return list.reversed.toList();
  }

  static Future<void> sendWhisperMessage({
    required int senderUid,
    required int receiverUid,
    required String content,
  }) async {
    final csrf = await _client.getCsrf();
    if (csrf == null || csrf.isEmpty) {
      throw const BiliApiException(-101, '请先登录哔哩哔哩账号');
    }
    final devId = _uuid.v4().toUpperCase();
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    await _client.postForm(
      '$_vcBase/web_im/v1/web_im/send_msg',
      includeCsrf: false,
      headers: _msgHeaders,
      data: {
        'msg[sender_uid]': senderUid,
        'msg[receiver_id]': receiverUid,
        'msg[receiver_type]': 1,
        'msg[msg_type]': 1,
        'msg[msg_status]': 0,
        'msg[content]': jsonEncode({'content': content}),
        'msg[timestamp]': nowSec,
        'msg[new_face_version]': 0,
        'msg[dev_id]': devId,
        'from_firework': 0,
        'build': 0,
        'mobi_app': 'web',
        'csrf': csrf,
        'csrf_token': csrf,
      },
    );
  }

  static Future<void> markSessionRead({
    required int talkerId,
    required int ackSeqno,
  }) async {
    if (ackSeqno <= 0) return;
    try {
      final csrf = await _client.getCsrf();
      if (csrf == null || csrf.isEmpty) return;
      await _client.postForm(
        '$_vcBase/session_svr/v1/session_svr/update_ack',
        includeCsrf: false,
        headers: _msgHeaders,
        data: {
          'talker_id': talkerId,
          'session_type': 1,
          'ack_seqno': ackSeqno,
          'build': 0,
          'mobi_app': 'web',
          'csrf': csrf,
          'csrf_token': csrf,
        },
      );
    } catch (_) {}
  }
}
