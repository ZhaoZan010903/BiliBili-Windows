import 'dart:convert';

import '../core/utils/format_utils.dart';
import '../core/utils/video_link.dart';

enum NotificationKind { reply, at, like }

/// A feed record, the content it belongs to, and a specific comment all have
/// distinct IDs. A like on a comment uses item_id for the RPID, not the video.
class NotificationTarget {
  final String bvid;
  final int oid;
  final int? rpid;
  final int? rootRpid;
  final int? type;
  final Uri? webUrl;
  final VideoCue cue;

  const NotificationTarget({
    this.bvid = '',
    this.oid = 0,
    this.rpid,
    this.rootRpid,
    this.type,
    this.webUrl,
    this.cue = const VideoCue(),
  });

  bool get isVideo => bvid.isNotEmpty || (type == 1 && oid > 0);
  bool get canLocate => rpid != null && (isVideo || (type != null && oid > 0));

  /// The desktop search box doubles as a local video / comment address bar.
  static NotificationTarget? parseVideoAddress(String input) {
    final trimmed = input.trim();
    // Mobile share text may contain a title before the full video URL.
    final value = RegExp(
      r'(?:^|[\s】）(])(https?://(?:www\.|m\.)?bilibili\.com/video/[^\s，。！】）]+)',
    ).firstMatch(trimmed)?.group(1) ?? trimmed;
    if (RegExp(r'^BV[A-Za-z0-9]{10}$').hasMatch(value)) {
      return NotificationTarget(type: 1, bvid: value);
    }
    final av = RegExp(r'^av(\d+)$', caseSensitive: false).firstMatch(value);
    final aid = int.tryParse(av?.group(1) ?? '');
    if (aid != null && aid > 0) return NotificationTarget(type: 1, oid: aid);
    if (!value.contains('://') && !value.startsWith('//')) return null;
    try {
      final uri = Uri.tryParse(value);
      if (uri == null ||
          (!uri.path.startsWith('/video/') &&
              !(uri.scheme == 'bilibili' && uri.host == 'video'))) {
        return null;
      }
      final target = NotificationTarget.fromItem({
        'uri': value,
      }, NotificationKind.at);
      return target.isVideo ? target : null;
    } on FormatException {
      return null;
    }
  }

  static int? _positive(Iterable<dynamic> candidates) {
    for (final value in candidates) {
      final number = FormatUtils.asInt(value);
      if (number > 0) return number;
    }
    return null;
  }

  factory NotificationTarget.fromItem(
    Map<String, dynamic> item,
    NotificationKind kind,
  ) {
    final links = <Uri>[];
    Uri? webUrl;
    for (final field in ['uri', 'native_uri', 'url']) {
      final raw = item[field]?.toString().trim() ?? '';
      if (raw.isEmpty) continue;
      final uri = Uri.tryParse(raw.startsWith('//') ? 'https:$raw' : raw);
      if (uri == null) continue;
      if (uri.scheme == 'http' || uri.scheme == 'https') {
        if (uri.userInfo.isNotEmpty ||
            !(uri.host == 'bilibili.com' ||
                uri.host.endsWith('.bilibili.com'))) {
          continue;
        }
        webUrl ??= uri.replace(scheme: 'https');
      } else if (uri.scheme != 'bilibili' && uri.hasScheme) {
        continue;
      }
      try {
        // A malformed percent-encoded query must not break the complete feed.
        uri.queryParameters;
        links.add(uri);
      } on FormatException {
        continue;
      }
    }
    int? query(List<String> names) => _positive([
      for (final link in links)
        for (final key in names) link.queryParameters[key],
    ]);

    final paths = links.map((u) => '/${u.host}${u.path}').join(' ');
    final bv = RegExp(r'\bBV[A-Za-z0-9]{10}\b');
    final bvid = bv.firstMatch([item['bvid'], paths].join(' '))?.group(0) ?? '';
    final pathAid = RegExp(
      r'/video/(?:av)?(\d+)\b',
      caseSensitive: false,
    ).firstMatch(paths)?.group(1);
    final business = item['business']?.toString().trim().toLowerCase() ?? '';
    final itemType = item['type']?.toString().trim().toLowerCase() ?? '';
    final aid = _positive([
      pathAid,
      item['aid'],
      query(['aid']),
    ]);
    final video =
        bvid.isNotEmpty ||
        aid != null ||
        paths.contains('/video/') ||
        const {'视频', '稿件', 'video'}.contains(business) ||
        itemType == 'video';
    // A dynamic URL alone doesn't tell us whether its comment type is 11 or 17.
    final rawType = _positive([
      item['comment_type'],
      item['reply_type'],
      query(['comment_type', 'reply_type']),
      item['business_id'],
    ]);
    final type = video
        ? 1
        : const {1, 11, 12, 17}.contains(rawType)
        ? rawType
        : business == '专栏'
        ? 12
        : null;
    final fragmentId = _positive([
      for (final link in links)
        RegExp(
          r'^reply(?:=|/)?(\d+)$',
          caseSensitive: false,
        ).firstMatch(link.fragment)?.group(1),
    ]);
    final root = _positive([
      item['root_id'],
      item['root'],
      item['root_rpid'],
      query(['root_id', 'root', 'root_rpid']),
    ]);
    final comment =
        kind == NotificationKind.reply ||
        const {'reply', 'comment'}.contains(itemType) ||
        business == '评论' ||
        business == '回复' ||
        root != null;
    final rpid = _positive([
      if (kind == NotificationKind.reply) item['source_id'],
      item['rpid'],
      query(['rpid', 'reply_id', 'comment_id', 'seek_rpid']),
      fragmentId,
      if (comment) ...[item['item_id'], item['source_id'], root],
    ]);
    final oid = _positive([
      if (type == 1) aid,
      item['subject_id'],
      item['oid'],
      query(['oid']),
      if (type == 1 && !comment && rpid == null) item['item_id'],
    ]);
    return NotificationTarget(
      bvid: bvid,
      cue: VideoCue(
        part: query(['p']),
        cid: query(['cid']),
        position: links.map((link) => VideoCue.parseTime(link.queryParameters['t']))
            .whereType<Duration>().firstOrNull,
      ),
      oid: oid ?? 0,
      rpid: rpid,
      rootRpid: root,
      type: type,
      webUrl: webUrl,
    );
  }
}

class AtMessageItem {
  final int id;
  final int senderMid;
  final String senderName;
  final String senderAvatar;
  final String sourceContent;
  final String title;
  final String image;
  final NotificationTarget target;
  final int atTime;
  final String business;

  const AtMessageItem({
    required this.id,
    required this.senderMid,
    required this.senderName,
    required this.senderAvatar,
    required this.sourceContent,
    required this.title,
    this.image = '',
    required this.target,
    required this.atTime,
    this.business = '',
  });

  factory AtMessageItem.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map
        ? Map<String, dynamic>.from(json['user'])
        : const <String, dynamic>{};
    final item = json['item'] is Map
        ? Map<String, dynamic>.from(json['item'])
        : const <String, dynamic>{};

    return AtMessageItem(
      id: FormatUtils.asInt(json['id']),
      senderMid: FormatUtils.asInt(user['mid']),
      senderName: user['nickname']?.toString() ?? '匿名用户',
      senderAvatar: FormatUtils.normalizeUrl(user['avatar']?.toString()),
      sourceContent: FormatUtils.decodeEntities(
        item['source_content']?.toString() ?? '',
      ),
      title: item['title']?.toString() ?? '',
      image: FormatUtils.normalizeUrl(item['image']?.toString()),
      target: NotificationTarget.fromItem(item, NotificationKind.at),
      atTime: FormatUtils.asInt(json['at_time']),
      business: item['business']?.toString() ?? '',
    );
  }
}

class ReplyMessageItem {
  final int id;
  final int senderMid;
  final String senderName;
  final String senderAvatar;
  final String sourceContent;
  final String targetContent;
  final String title;
  final String image;
  final NotificationTarget target;
  final int replyTime;
  final String business;

  const ReplyMessageItem({
    required this.id,
    required this.senderMid,
    required this.senderName,
    required this.senderAvatar,
    required this.sourceContent,
    required this.targetContent,
    required this.title,
    this.image = '',
    required this.target,
    required this.replyTime,
    this.business = '',
  });

  factory ReplyMessageItem.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map
        ? Map<String, dynamic>.from(json['user'])
        : const <String, dynamic>{};
    final item = json['item'] is Map
        ? Map<String, dynamic>.from(json['item'])
        : const <String, dynamic>{};

    return ReplyMessageItem(
      id: FormatUtils.asInt(json['id']),
      senderMid: FormatUtils.asInt(user['mid']),
      senderName: user['nickname']?.toString() ?? '匿名用户',
      senderAvatar: FormatUtils.normalizeUrl(user['avatar']?.toString()),
      sourceContent: FormatUtils.decodeEntities(
        item['source_content']?.toString() ?? '',
      ),
      targetContent: FormatUtils.decodeEntities(
        FormatUtils.firstNonEmpty([
          item['target_reply_content'],
          item['root_reply_content'],
        ]),
      ),
      title: item['title']?.toString() ?? '',
      image: FormatUtils.normalizeUrl(item['image']?.toString()),
      target: NotificationTarget.fromItem(item, NotificationKind.reply),
      replyTime: FormatUtils.asInt(json['reply_time']),
      business: item['business']?.toString() ?? '',
    );
  }
}

class LikeMessageItem {
  final int id;
  final List<({int mid, String name, String avatar})> users;
  final int counts;
  final String title;
  final String desc;
  final String image;
  final NotificationTarget target;
  final int likeTime;
  final String business;

  const LikeMessageItem({
    required this.id,
    required this.users,
    required this.counts,
    required this.title,
    this.desc = '',
    this.image = '',
    required this.target,
    required this.likeTime,
    this.business = '',
  });

  factory LikeMessageItem.fromJson(Map<String, dynamic> json) {
    final rawUsers = json['users'] as List? ?? const [];
    final users = rawUsers.whereType<Map>().map((u) {
      final m = Map<String, dynamic>.from(u);
      return (
        mid: FormatUtils.asInt(m['mid']),
        name: m['nickname']?.toString() ?? '',
        avatar: FormatUtils.normalizeUrl(m['avatar']?.toString()),
      );
    }).toList();
    final item = json['item'] is Map
        ? Map<String, dynamic>.from(json['item'])
        : const <String, dynamic>{};

    return LikeMessageItem(
      id: FormatUtils.asInt(json['id']),
      users: users,
      counts: FormatUtils.asInt(json['counts'], users.length),
      title: item['title']?.toString() ?? '',
      desc: item['desc']?.toString() ?? '',
      image: FormatUtils.normalizeUrl(item['image']?.toString()),
      target: NotificationTarget.fromItem(item, NotificationKind.like),
      likeTime: FormatUtils.asInt(json['like_time']),
      business: item['business']?.toString() ?? '',
    );
  }
}

class WhisperMessage {
  final int msgKey;
  final int msgSeqno;
  final int senderUid;
  final int receiverId;
  final int msgType; // 1=text, 2=image, 5=recalled, 7/14=share
  final String displayText;
  final String imageUrl;
  final String shareBvid;
  final String shareTitle;
  final int timestamp;

  const WhisperMessage({
    required this.msgKey,
    required this.msgSeqno,
    required this.senderUid,
    required this.receiverId,
    required this.msgType,
    required this.displayText,
    this.imageUrl = '',
    this.shareBvid = '',
    this.shareTitle = '',
    required this.timestamp,
  });

  factory WhisperMessage.fromJson(Map<String, dynamic> json) {
    final msgType = (json['msg_type'] as num?)?.toInt() ?? 1;
    final rawContent = json['content']?.toString() ?? '';
    String text = rawContent;
    String img = '';
    String shareBvid = '';
    String shareTitle = '';

    try {
      final decoded = jsonDecode(rawContent);
      if (decoded is Map) {
        if (msgType == 1) {
          text = decoded['content']?.toString() ?? rawContent;
        } else if (msgType == 2) {
          img = FormatUtils.normalizeUrl(decoded['url']?.toString());
          text = '[图片]';
        } else if (msgType == 5) {
          text = '撤回了一条消息';
        } else if (decoded['title'] != null) {
          shareTitle = decoded['title'].toString();
          shareBvid = decoded['bvid']?.toString() ?? '';
          text = '[分享] $shareTitle';
        } else if (decoded['text'] != null) {
          text = decoded['text'].toString();
        } else if (decoded['content'] != null) {
          text = decoded['content'].toString();
        } else {
          text = '[富文本消息]';
        }
      }
    } catch (_) {
      if (msgType == 5) text = '撤回了一条消息';
    }

    return WhisperMessage(
      msgKey: (json['msg_key'] as num?)?.toInt() ?? 0,
      msgSeqno: (json['msg_seqno'] as num?)?.toInt() ?? 0,
      senderUid: (json['sender_uid'] as num?)?.toInt() ?? 0,
      receiverId: (json['receiver_id'] as num?)?.toInt() ?? 0,
      msgType: msgType,
      displayText: text,
      imageUrl: img,
      shareBvid: shareBvid,
      shareTitle: shareTitle,
      timestamp: (json['timestamp'] as num?)?.toInt() ?? 0,
    );
  }
}

class WhisperSession {
  final int talkerId;
  final String talkerName;
  final String talkerAvatar;
  final int unreadCount;
  final int ackSeqno;
  final int maxSeqno;
  final String lastMessagePreview;
  final int lastTimestamp;

  const WhisperSession({
    required this.talkerId,
    required this.talkerName,
    required this.talkerAvatar,
    this.unreadCount = 0,
    this.ackSeqno = 0,
    this.maxSeqno = 0,
    this.lastMessagePreview = '',
    this.lastTimestamp = 0,
  });

  WhisperSession copyWith({
    String? talkerName,
    String? talkerAvatar,
    int? unreadCount,
    String? lastMessagePreview,
    int? lastTimestamp,
  }) {
    return WhisperSession(
      talkerId: talkerId,
      talkerName: talkerName ?? this.talkerName,
      talkerAvatar: talkerAvatar ?? this.talkerAvatar,
      unreadCount: unreadCount ?? this.unreadCount,
      ackSeqno: ackSeqno,
      maxSeqno: maxSeqno,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      lastTimestamp: lastTimestamp ?? this.lastTimestamp,
    );
  }
}
