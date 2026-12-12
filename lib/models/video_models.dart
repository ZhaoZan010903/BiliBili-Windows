import '../core/utils/format_utils.dart';

class VideoItem {
  final int aid;
  final String bvid;
  final int cid;
  final String title;
  final String cover;
  final String ownerName;
  final int ownerMid;
  final String ownerFace;
  final int duration;
  final int viewCount;
  final int danmakuCount;
  final int likeCount;
  final int pubdate;
  final String rcmdReason;
  final String tname;
  final int progress;

  const VideoItem({
    required this.aid,
    required this.bvid,
    this.cid = 0,
    required this.title,
    required this.cover,
    required this.ownerName,
    this.ownerMid = 0,
    this.ownerFace = '',
    this.duration = 0,
    this.viewCount = 0,
    this.danmakuCount = 0,
    this.likeCount = 0,
    this.pubdate = 0,
    this.rcmdReason = '',
    this.tname = '',
    this.progress = 0,
  });

  factory VideoItem.fromRcmdJson(Map<String, dynamic> json) {
    final owner = json['owner'] is Map
        ? Map<String, dynamic>.from(json['owner'])
        : const <String, dynamic>{};
    final stat = json['stat'] is Map
        ? Map<String, dynamic>.from(json['stat'])
        : const <String, dynamic>{};
    String reason = '';
    if (json['rcmd_reason'] is Map) {
      reason = json['rcmd_reason']['content']?.toString() ?? '';
    } else if (json['rcmd_reason'] is String) {
      reason = json['rcmd_reason'] as String;
    }

    return VideoItem(
      aid: (json['id'] as num?)?.toInt() ?? (json['aid'] as num?)?.toInt() ?? 0,
      bvid: json['bvid']?.toString() ?? '',
      cid: (json['cid'] as num?)?.toInt() ?? 0,
      title: FormatUtils.stripHtmlTags(json['title']?.toString() ?? ''),
      cover: FormatUtils.normalizeUrl(json['pic']?.toString()),
      ownerName: owner['name']?.toString() ?? '',
      ownerMid: (owner['mid'] as num?)?.toInt() ?? 0,
      ownerFace: FormatUtils.normalizeUrl(owner['face']?.toString()),
      duration: FormatUtils.parseDurationString(json['duration']),
      viewCount: (stat['view'] as num?)?.toInt() ?? 0,
      danmakuCount: (stat['danmaku'] as num?)?.toInt() ?? 0,
      likeCount: (stat['like'] as num?)?.toInt() ?? 0,
      pubdate: (json['pubdate'] as num?)?.toInt() ?? 0,
      rcmdReason: reason,
      tname: json['tname']?.toString() ?? '',
    );
  }

  factory VideoItem.fromSearchJson(Map<String, dynamic> json) {
    return VideoItem(
      aid: (json['aid'] as num?)?.toInt() ?? (json['id'] as num?)?.toInt() ?? 0,
      bvid: json['bvid']?.toString() ?? '',
      title: FormatUtils.stripHtmlTags(json['title']?.toString() ?? ''),
      cover: FormatUtils.normalizeUrl(json['pic']?.toString()),
      ownerName: json['author']?.toString() ?? '',
      ownerMid: (json['mid'] as num?)?.toInt() ?? 0,
      ownerFace: FormatUtils.normalizeUrl(json['upic']?.toString()),
      duration: FormatUtils.parseDurationString(json['duration']),
      viewCount: FormatUtils.asInt(json['play']),
      danmakuCount: FormatUtils.asInt(
        json['video_review'] ?? json['danmaku'],
      ),
      likeCount: FormatUtils.asInt(json['like']),
      pubdate: FormatUtils.asInt(json['pubdate']),
      tname: json['typename']?.toString() ?? '',
    );
  }

  factory VideoItem.fromHistoryJson(Map<String, dynamic> json) {
    final history = json['history'] is Map
        ? Map<String, dynamic>.from(json['history'])
        : const <String, dynamic>{};
    return VideoItem(
      aid: (history['oid'] as num?)?.toInt() ?? 0,
      bvid: history['bvid']?.toString() ?? '',
      cid: (history['cid'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? '',
      cover: FormatUtils.normalizeUrl(json['cover']?.toString()),
      ownerName: json['author_name']?.toString() ?? '',
      ownerMid: (json['author_mid'] as num?)?.toInt() ?? 0,
      ownerFace: FormatUtils.normalizeUrl(json['author_face']?.toString()),
      duration: (json['duration'] as num?)?.toInt() ?? 0,
      pubdate: (json['view_at'] as num?)?.toInt() ?? 0,
      tname: json['tag_name']?.toString() ?? '',
      progress: (json['progress'] as num?)?.toInt() ?? 0,
    );
  }

  factory VideoItem.fromFavMediaJson(Map<String, dynamic> json) {
    final upper = json['upper'] is Map
        ? Map<String, dynamic>.from(json['upper'])
        : const <String, dynamic>{};
    final cntInfo = json['cnt_info'] is Map
        ? Map<String, dynamic>.from(json['cnt_info'])
        : const <String, dynamic>{};
    return VideoItem(
      aid: (json['id'] as num?)?.toInt() ?? 0,
      bvid: json['bvid']?.toString() ?? json['bv_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      cover: FormatUtils.normalizeUrl(json['cover']?.toString()),
      ownerName: upper['name']?.toString() ?? '',
      ownerMid: (upper['mid'] as num?)?.toInt() ?? 0,
      ownerFace: FormatUtils.normalizeUrl(upper['face']?.toString()),
      duration: (json['duration'] as num?)?.toInt() ?? 0,
      viewCount: (cntInfo['play'] as num?)?.toInt() ?? 0,
      danmakuCount: (cntInfo['danmaku'] as num?)?.toInt() ?? 0,
      pubdate: (json['pubtime'] as num?)?.toInt() ?? 0,
    );
  }

  factory VideoItem.fromSpaceArcJson(Map<String, dynamic> json) {
    return VideoItem(
      aid: (json['aid'] as num?)?.toInt() ?? 0,
      bvid: json['bvid']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      cover: FormatUtils.normalizeUrl(json['pic']?.toString()),
      ownerName: json['author']?.toString() ?? '',
      ownerMid: (json['mid'] as num?)?.toInt() ?? 0,
      duration: FormatUtils.parseDurationString(json['length']),
      viewCount: (json['play'] is num) ? (json['play'] as num).toInt() : 0,
      danmakuCount: (json['video_review'] as num?)?.toInt() ?? 0,
      pubdate: (json['created'] as num?)?.toInt() ?? 0,
    );
  }
}

class VideoPage {
  final int cid;
  final int page;
  final String part;
  final int duration;

  const VideoPage({
    required this.cid,
    required this.page,
    required this.part,
    required this.duration,
  });

  factory VideoPage.fromJson(Map<String, dynamic> json) {
    return VideoPage(
      cid: (json['cid'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? 1,
      part: json['part']?.toString() ?? 'P1',
      duration: (json['duration'] as num?)?.toInt() ?? 0,
    );
  }
}

class SeasonEpisode {
  final int aid;
  final int cid;
  final String bvid;
  final String title;
  final int duration;

  const SeasonEpisode({
    required this.aid,
    required this.cid,
    required this.bvid,
    required this.title,
    required this.duration,
  });
}

class UgcSeasonInfo {
  final String title;
  final List<SeasonEpisode> episodes;

  const UgcSeasonInfo({required this.title, required this.episodes});
}

class VideoDetail {
  final int aid;
  final String bvid;
  final int cid;
  final String title;
  final String desc;
  final String cover;
  final int duration;
  final int pubdate;
  final String tname;
  final int ownerMid;
  final String ownerName;
  final String ownerFace;
  final String ownerSign;
  final int ownerFans;
  final int viewCount;
  final int danmakuCount;
  final int replyCount;
  final int favoriteCount;
  final int coinCount;
  final int shareCount;
  final int likeCount;
  final List<VideoPage> pages;
  final List<String> tags;
  final List<VideoItem> related;
  final UgcSeasonInfo? ugcSeason;

  const VideoDetail({
    required this.aid,
    required this.bvid,
    required this.cid,
    required this.title,
    required this.desc,
    required this.cover,
    required this.duration,
    required this.pubdate,
    required this.tname,
    required this.ownerMid,
    required this.ownerName,
    required this.ownerFace,
    this.ownerSign = '',
    this.ownerFans = 0,
    this.viewCount = 0,
    this.danmakuCount = 0,
    this.replyCount = 0,
    this.favoriteCount = 0,
    this.coinCount = 0,
    this.shareCount = 0,
    this.likeCount = 0,
    this.pages = const [],
    this.tags = const [],
    this.related = const [],
    this.ugcSeason,
  });
}

class DashMediaStream {
  final int id;
  final int codecId;
  final String baseUrl;
  final List<String> backupUrls;
  final int bandwidth;
  final String codecs;
  final int width;
  final int height;
  final String frameRate;

  const DashMediaStream({
    required this.id,
    this.codecId = 0,
    required this.baseUrl,
    this.backupUrls = const [],
    this.bandwidth = 0,
    this.codecs = '',
    this.width = 0,
    this.height = 0,
    this.frameRate = '',
  });

  List<String> get allUrls => [
        if (baseUrl.isNotEmpty) baseUrl,
        ...backupUrls,
      ];

  String get codecLabel {
    final lower = codecs.toLowerCase();
    if (codecId == 7 || lower.startsWith('avc')) return 'AVC';
    if (codecId == 12 || lower.startsWith('hvc') || lower.startsWith('hev')) {
      return 'HEVC';
    }
    if (codecId == 13 || lower.startsWith('av01')) return 'AV1';
    return codecs.isEmpty ? '默认' : codecs;
  }

  String get audioLabel {
    switch (id) {
      case 30251:
        return 'Hi-Res 无损';
      case 30250:
        return '杜比全景声';
      case 30280:
        return '192K 高音质';
      case 30232:
        return '132K 标准';
      case 30216:
        return '64K 流畅';
      default:
        if (bandwidth > 0) {
          return '${(bandwidth / 1000).round()}K';
        }
        return '音轨 $id';
    }
  }

  factory DashMediaStream.fromJson(Map<String, dynamic> json) {
    final backups =
        (json['backupUrl'] as List? ?? json['backup_url'] as List? ?? const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList();
    return DashMediaStream(
      id: (json['id'] as num?)?.toInt() ?? 0,
      codecId: (json['codecid'] as num?)?.toInt() ??
          (json['codecId'] as num?)?.toInt() ??
          0,
      baseUrl:
          json['baseUrl']?.toString() ?? json['base_url']?.toString() ?? '',
      backupUrls: backups,
      bandwidth: (json['bandwidth'] as num?)?.toInt() ?? 0,
      codecs: json['codecs']?.toString() ?? '',
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      frameRate: json['frameRate']?.toString() ??
          json['frame_rate']?.toString() ??
          '',
    );
  }
}

class VideoQualityOption {
  final int qn;
  final String description;
  final bool needLogin;
  final bool needVip;
  final String displayDesc;
  final String superscript;
  final bool isFreeTrial;

  const VideoQualityOption({
    required this.qn,
    required this.description,
    this.needLogin = false,
    this.needVip = false,
    this.displayDesc = '',
    this.superscript = '',
    this.isFreeTrial = false,
  });

  String get badgeLabel {
    if (isFreeTrial) return '限免';
    if (needVip) return '大会员';
    if (needLogin) return '登录';
    return '';
  }
}

class PlayUrlResult {
  final int currentQuality;
  final List<VideoQualityOption> qualities;
  final List<DashMediaStream> dashVideos;
  final List<DashMediaStream> dashAudios;
  final String? fallbackDurl;

  const PlayUrlResult({
    required this.currentQuality,
    required this.qualities,
    required this.dashVideos,
    required this.dashAudios,
    this.fallbackDurl,
  });

  List<String> availableCodecsForQuality(int qn) {
    final exact = dashVideos.where((v) => v.id == qn).toList();
    final pool = exact.isNotEmpty ? exact : dashVideos;
    final seen = <String>{};
    final result = <String>[];
    for (final v in pool) {
      final label = v.codecLabel;
      if (seen.add(label)) result.add(label);
    }
    return result;
  }

  List<DashMediaStream> get sortedAudios {
    final map = <int, DashMediaStream>{};
    for (final a in dashAudios) {
      final existing = map[a.id];
      if (existing == null || a.bandwidth > existing.bandwidth) {
        map[a.id] = a;
      }
    }
    final list = map.values.toList()
      ..sort((a, b) => b.bandwidth.compareTo(a.bandwidth));
    return list;
  }

  DashMediaStream? pickVideoStream(
    int preferredQn, {
    String preferredCodec = 'AUTO',
  }) {
    if (dashVideos.isEmpty) return null;
    final exact = dashVideos.where((v) => v.id == preferredQn).toList();
    final pool = exact.isNotEmpty ? exact : dashVideos;

    if (preferredCodec != 'AUTO') {
      final matched = pool.where((v) => v.codecLabel == preferredCodec).toList();
      if (matched.isNotEmpty) return matched.first;
    }

    // Default AUTO priority: AVC (universal hwdec) -> HEVC (hvc1/codecid 12) -> AV1 (codecid 13)
    final avc = pool.where((v) => v.codecLabel == 'AVC').toList();
    if (avc.isNotEmpty) return avc.first;
    final hev = pool.where((v) => v.codecLabel == 'HEVC').toList();
    if (hev.isNotEmpty) return hev.first;
    final av1 = pool.where((v) => v.codecLabel == 'AV1').toList();
    if (av1.isNotEmpty) return av1.first;
    return pool.first;
  }

  DashMediaStream? pickAudioStream({int? preferredAudioId}) {
    final list = sortedAudios;
    if (list.isEmpty) return null;
    if (preferredAudioId != null) {
      for (final a in list) {
        if (a.id == preferredAudioId) return a;
      }
    }
    return list.first;
  }

  DashMediaStream? pickBestAudioStream() => pickAudioStream();
}

/// Official Bilibili progress-bar thumbnail sprite sheet metadata (/x/player/videoshot).
class VideoShotData {
  final List<String> images;
  final int imgXLen;
  final int imgYLen;
  final int imgXSize;
  final int imgYSize;
  final List<int> index;

  const VideoShotData({
    required this.images,
    required this.imgXLen,
    required this.imgYLen,
    required this.imgXSize,
    required this.imgYSize,
    required this.index,
  });

  bool get isValid => images.isNotEmpty && imgXLen > 0 && imgYLen > 0;

  /// Resolves which sprite sheet URL and (col, row) tile correspond to [second].
  ({String imageUrl, int col, int row})? resolveFrame(
    double second,
    double totalSeconds,
  ) {
    if (!isValid) return null;
    final perSheet = imgXLen * imgYLen;
    int frameIdx = 0;

    if (index.isNotEmpty) {
      // Bilibili index array typically starts with [0, 0, t1, t2, ...]
      int lo = 0;
      int hi = index.length - 1;
      while (lo < hi) {
        final mid = (lo + hi + 1) >> 1;
        if (index[mid] <= second) {
          lo = mid;
        } else {
          hi = mid - 1;
        }
      }
      final hasLeadingZero = index.length > 1 && index[0] == 0 && index[1] == 0;
      frameIdx = (hasLeadingZero ? lo - 1 : lo).clamp(0, images.length * perSheet - 1);
    } else if (totalSeconds > 0) {
      final totalFrames = images.length * perSheet;
      frameIdx = ((second / totalSeconds) * totalFrames)
          .floor()
          .clamp(0, totalFrames - 1);
    }

    final sheetIdx = (frameIdx ~/ perSheet).clamp(0, images.length - 1);
    final localIdx = frameIdx % perSheet;
    final row = localIdx ~/ imgXLen;
    final col = localIdx % imgXLen;
    return (imageUrl: images[sheetIdx], col: col, row: row);
  }
}

class SubtitleTrackInfo {
  final int id;
  final String lan;
  final String lanDoc;
  final String subtitleUrl;

  const SubtitleTrackInfo({
    required this.id,
    required this.lan,
    required this.lanDoc,
    required this.subtitleUrl,
  });
}

class SubtitleCue {
  final double fromSec;
  final double toSec;
  final String content;

  const SubtitleCue({
    required this.fromSec,
    required this.toSec,
    required this.content,
  });
}

class VideoChapterPoint {
  final int fromSec;
  final int toSec;
  final String content;
  final String imgUrl;

  const VideoChapterPoint({
    required this.fromSec,
    required this.toSec,
    required this.content,
    this.imgUrl = '',
  });
}

class PlayerV2Info {
  final List<SubtitleTrackInfo> subtitles;
  final List<VideoChapterPoint> chapters;
  final int lastPlayTimeMs;
  final int lastPlayCid;

  const PlayerV2Info({
    this.subtitles = const [],
    this.chapters = const [],
    this.lastPlayTimeMs = 0,
    this.lastPlayCid = 0,
  });
}

class DanmakuItem {
  final double timeSec;
  final int mode; // 1-3 scroll, 4 bottom, 5 top, 6 reverse, 7-9 advanced/code
  final double fontSize;
  final int color;
  final String text;
  final bool isSelf;
  final int weight; // 1-10 Bilibili smart shield quality weight
  final int dmid;
  final int ctime; // Unix seconds
  final int pool; // 0 normal, 1 subtitle, 2 special
  final String midHash;
  final int likeCount;

  const DanmakuItem({
    required this.timeSec,
    required this.mode,
    required this.fontSize,
    required this.color,
    required this.text,
    this.isSelf = false,
    this.weight = 5,
    this.dmid = 0,
    this.ctime = 0,
    this.pool = 0,
    this.midHash = '',
    this.likeCount = 0,
  });

  DanmakuItem copyWith({
    int? likeCount,
    bool? isSelf,
  }) {
    return DanmakuItem(
      timeSec: timeSec,
      mode: mode,
      fontSize: fontSize,
      color: color,
      text: text,
      isSelf: isSelf ?? this.isSelf,
      weight: weight,
      dmid: dmid,
      ctime: ctime,
      pool: pool,
      midHash: midHash,
      likeCount: likeCount ?? this.likeCount,
    );
  }
}

/// Real image-backed Bilibili comment emote sticker.
class BiliEmoteItem {
  final String text; // e.g. '[doge]'
  final String url; // HTTPS sticker image URL (empty for kaomoji/text emotes)
  final String alias;

  const BiliEmoteItem({
    required this.text,
    this.url = '',
    this.alias = '',
  });
}

/// Category package inside Bilibili's comment emoji panel (e.g. 小黄脸 / tv_小电视 / 颜文字).
class BiliEmotePackage {
  final int id;
  final String name;
  final String iconUrl;
  final List<BiliEmoteItem> emotes;

  const BiliEmotePackage({
    required this.id,
    required this.name,
    this.iconUrl = '',
    required this.emotes,
  });
}

class LiveQualityOption {
  final int qn;
  final String description;

  const LiveQualityOption({
    required this.qn,
    required this.description,
  });
}

/// Complete live room stream info with all quality tiers & CDN mirror lines.
class LivePlayInfo {
  final int roomId;
  final int realRoomId;
  final int uid;
  final String streamUrl;
  final List<String> backupUrls;
  final int currentQn;
  final List<LiveQualityOption> qualities;
  final String title;
  final int online;
  final String areaName;
  final int liveStatus; // 0 offline, 1 live, 2 round

  const LivePlayInfo({
    required this.roomId,
    required this.realRoomId,
    this.uid = 0,
    required this.streamUrl,
    this.backupUrls = const [],
    this.currentQn = 10000,
    this.qualities = const [],
    this.title = '',
    this.online = 0,
    this.areaName = '',
    this.liveStatus = 1,
  });
}

enum LiveDanmakuEventType {
  danmaku,
  gift,
  superChat,
  guard,
  onlineCount,
}

/// Typed real-time event pushed by Bilibili Live WebSocket (`broadcastlv`).
class LiveDanmakuEvent {
  final LiveDanmakuEventType type;
  final int uid;
  final String uname;
  final String text;
  final int color;
  final String fansMedalName;
  final int fansMedalLevel;
  final String emoteUrl;
  final String giftName;
  final int giftNum;
  final int priceCny; // For SuperChat / Guard
  final int guardLevel; // 1 总督, 2 提督, 3 舰长
  final int onlineCount;
  final DateTime timestamp;

  const LiveDanmakuEvent({
    required this.type,
    this.uid = 0,
    this.uname = '',
    this.text = '',
    this.color = 0xFFFFFFFF,
    this.fansMedalName = '',
    this.fansMedalLevel = 0,
    this.emoteUrl = '',
    this.giftName = '',
    this.giftNum = 0,
    this.priceCny = 0,
    this.guardLevel = 0,
    this.onlineCount = 0,
    required this.timestamp,
  });
}

class CommentItem {
  final int rpid;
  final int type;
  final int oid;
  final int root;
  final int parent;
  final int mid;
  final String uname;
  final String avatar;
  final String pendantUrl;
  final int officialType; // -1 none, 0 personal (yellow), 1 org (blue)
  final int level;
  final bool isVip;
  final String fansMedalName;
  final int fansMedalLevel;
  final String message;
  final int likeCount;
  final bool liked;
  final bool disliked;
  final int replyCount;
  final int ctime;
  final bool upLiked;
  final bool isPinned;
  final String location;
  final Map<String, int> atNameToMid;
  final Map<String, String> emotes;
  final List<String> pictures;
  final List<CommentItem> previewReplies;

  const CommentItem({
    required this.rpid,
    this.type = 0,
    required this.oid,
    this.root = 0,
    this.parent = 0,
    required this.mid,
    required this.uname,
    required this.avatar,
    this.pendantUrl = '',
    this.officialType = -1,
    required this.level,
    required this.isVip,
    this.fansMedalName = '',
    this.fansMedalLevel = 0,
    required this.message,
    required this.likeCount,
    required this.liked,
    this.disliked = false,
    required this.replyCount,
    required this.ctime,
    this.upLiked = false,
    this.isPinned = false,
    this.location = '',
    this.atNameToMid = const {},
    this.emotes = const {},
    this.pictures = const [],
    this.previewReplies = const [],
  });

  String? get videoCommentUrl {
    if (type != 1 || oid <= 0 || rpid <= 0) return null;
    return 'https://www.bilibili.com/video/av$oid/#reply$rpid';
  }

  CommentItem copyWith({
    int? likeCount,
    bool? liked,
    bool? disliked,
    int? replyCount,
    bool? isPinned,
    List<CommentItem>? previewReplies,
  }) {
    return CommentItem(
      rpid: rpid,
      type: type,
      oid: oid,
      root: root,
      parent: parent,
      mid: mid,
      uname: uname,
      avatar: avatar,
      pendantUrl: pendantUrl,
      officialType: officialType,
      level: level,
      isVip: isVip,
      fansMedalName: fansMedalName,
      fansMedalLevel: fansMedalLevel,
      message: message,
      likeCount: likeCount ?? this.likeCount,
      liked: liked ?? this.liked,
      disliked: disliked ?? this.disliked,
      replyCount: replyCount ?? this.replyCount,
      ctime: ctime,
      upLiked: upLiked,
      isPinned: isPinned ?? this.isPinned,
      location: location,
      atNameToMid: atNameToMid,
      emotes: emotes,
      pictures: pictures,
      previewReplies: previewReplies ?? this.previewReplies,
    );
  }

  /// Keep a located reply visible even if it is outside the first three
  /// previews. New replies can arrive via a page request before the POST ends.
  CommentItem withVisibleReply(
    CommentItem target, {
    CommentItem? directParent,
    bool posted = false,
  }) {
    final seen = <int>{};
    final previews = [
      if (directParent != null && directParent.rpid != rpid) directParent,
      target,
      ...previewReplies,
    ].where((item) => item.rpid > 0 && seen.add(item.rpid)).take(3).toList();
    final added = posted && !previewReplies.any((r) => r.rpid == target.rpid);
    final count = replyCount + (added ? 1 : 0);
    return copyWith(
      replyCount: count < previews.length ? previews.length : count,
      previewReplies: previews,
    );
  }

  factory CommentItem.fromJson(
    Map<String, dynamic> json, {
    bool isPinned = false,
  }) {
    final member = json['member'] is Map
        ? Map<String, dynamic>.from(json['member'])
        : const <String, dynamic>{};
    final levelInfo = member['level_info'] is Map
        ? Map<String, dynamic>.from(member['level_info'])
        : const <String, dynamic>{};
    final vip = member['vip'] is Map
        ? Map<String, dynamic>.from(member['vip'])
        : const <String, dynamic>{};
    final pendant = member['pendant'] is Map
        ? Map<String, dynamic>.from(member['pendant'])
        : const <String, dynamic>{};
    final officialVerify = member['official_verify'] is Map
        ? Map<String, dynamic>.from(member['official_verify'])
        : const <String, dynamic>{};
    final fansDetail = member['fans_detail'] is Map
        ? Map<String, dynamic>.from(member['fans_detail'])
        : const <String, dynamic>{};
    final content = json['content'] is Map
        ? Map<String, dynamic>.from(json['content'])
        : const <String, dynamic>{};
    final upAction = json['up_action'] is Map
        ? Map<String, dynamic>.from(json['up_action'])
        : const <String, dynamic>{};
    final replyControl = json['reply_control'] is Map
        ? Map<String, dynamic>.from(json['reply_control'])
        : const <String, dynamic>{};
    final rawReplies = json['replies'] as List? ?? const [];

    // Parse @mention name -> mid mapping from both at_name_to_mid and members
    final atMap = <String, int>{};
    if (content['at_name_to_mid'] is Map) {
      for (final entry in (content['at_name_to_mid'] as Map).entries) {
        final name = entry.key.toString().trim();
        final id = (entry.value is num)
            ? (entry.value as num).toInt()
            : int.tryParse(entry.value?.toString() ?? '') ?? 0;
        if (name.isNotEmpty && id > 0) atMap[name] = id;
      }
    }
    if (content['members'] is List) {
      for (final m in content['members'] as List) {
        if (m is Map) {
          final name = m['uname']?.toString().trim() ?? '';
          final id = int.tryParse(m['mid']?.toString() ?? '0') ?? 0;
          if (name.isNotEmpty && id > 0) atMap.putIfAbsent(name, () => id);
        }
      }
    }

    // Parse official Bilibili [emote] sticker map
    final emoteMap = <String, String>{};
    if (content['emote'] is Map) {
      for (final entry in (content['emote'] as Map).entries) {
        final key = entry.key.toString();
        if (entry.value is Map) {
          final url = FormatUtils.normalizeUrl(
            (entry.value as Map)['url']?.toString(),
          );
          if (key.isNotEmpty && url.isNotEmpty) {
            emoteMap[key] = url;
          }
        }
      }
    }

    // Parse attached comment pictures
    final picList = <String>[];
    if (content['pictures'] is List) {
      for (final pic in content['pictures'] as List) {
        if (pic is Map) {
          final src = FormatUtils.normalizeUrl(pic['img_src']?.toString());
          if (src.isNotEmpty) picList.add(src);
        }
      }
    }

    int id(String key) {
      final raw = json[key] ?? json['${key}_str'];
      return raw is num ? raw.toInt() : int.tryParse('$raw') ?? 0;
    }

    final actionVal = id('action');

    return CommentItem(
      rpid: id('rpid'),
      type: id('type'),
      oid: id('oid'),
      root: id('root'),
      parent: id('parent'),
      mid: int.tryParse(member['mid']?.toString() ?? '') ?? id('mid'),
      uname: member['uname']?.toString() ?? '匿名用户',
      avatar: FormatUtils.normalizeUrl(member['avatar']?.toString()),
      pendantUrl: FormatUtils.normalizeUrl(pendant['image']?.toString()),
      officialType: (officialVerify['type'] as num?)?.toInt() ?? -1,
      level: (levelInfo['current_level'] as num?)?.toInt() ?? 0,
      isVip: ((vip['vipStatus'] as num?)?.toInt() ?? 0) == 1,
      fansMedalName: fansDetail['medal_name']?.toString() ?? '',
      fansMedalLevel: (fansDetail['level'] as num?)?.toInt() ?? 0,
      message: FormatUtils.decodeEntities(content['message']?.toString() ?? ''),
      likeCount: id('like'),
      liked: actionVal == 1,
      disliked: actionVal == 2,
      replyCount: id('rcount'),
      ctime: id('ctime'),
      upLiked: upAction['like'] == true,
      isPinned: isPinned || replyControl['is_up_top'] == true,
      location: replyControl['location']?.toString() ?? '',
      atNameToMid: atMap,
      emotes: emoteMap,
      pictures: picList,
      previewReplies: rawReplies
          .whereType<Map>()
          .map((e) => CommentItem.fromJson(Map<String, dynamic>.from(e)))
          .where((reply) => reply.rpid > 0)
          .toList(),
    );
  }
}

class LiveRoomItem {
  final int roomId;
  final int uid;
  final String title;
  final String uname;
  final String face;
  final String cover;
  final String areaName;
  final String parentAreaName;
  final int online;
  final String watchedText;

  const LiveRoomItem({
    required this.roomId,
    required this.uid,
    required this.title,
    required this.uname,
    required this.face,
    required this.cover,
    required this.areaName,
    this.parentAreaName = '',
    this.online = 0,
    this.watchedText = '',
  });

  factory LiveRoomItem.fromJson(Map<String, dynamic> json) {
    final watchedShow = json['watched_show'] is Map
        ? Map<String, dynamic>.from(json['watched_show'])
        : const <String, dynamic>{};
    return LiveRoomItem(
      roomId: (json['roomid'] as num?)?.toInt() ??
          (json['room_id'] as num?)?.toInt() ??
          0,
      uid: (json['uid'] as num?)?.toInt() ?? 0,
      title: FormatUtils.stripHtmlTags(json['title']?.toString() ?? ''),
      uname: FormatUtils.stripHtmlTags(json['uname']?.toString() ?? ''),
      face: FormatUtils.normalizeUrl(
        FormatUtils.firstNonEmpty([json['face'], json['uface']]),
      ),
      cover: FormatUtils.normalizeUrl(
        FormatUtils.firstNonEmpty([
          json['cover'],
          json['user_cover'],
          json['system_cover'],
        ]),
      ),
      areaName: FormatUtils.firstNonEmpty([json['area_name'], json['cate_name']]),
      parentAreaName: json['parent_name']?.toString() ?? '',
      online: (json['online'] as num?)?.toInt() ?? 0,
      watchedText: watchedShow['text_small']?.toString() ?? '',
    );
  }
}

class BangumiItem {
  final int seasonId;
  final int mediaId;
  final String title;
  final String cover;
  final String badge;
  final String indexShow;
  final String score;
  final String desc;
  final String seasonTypeName;

  const BangumiItem({
    required this.seasonId,
    this.mediaId = 0,
    required this.title,
    required this.cover,
    this.badge = '',
    this.indexShow = '',
    this.score = '',
    this.desc = '',
    this.seasonTypeName = '',
  });

  factory BangumiItem.fromIndexJson(Map<String, dynamic> json) {
    return BangumiItem(
      seasonId: (json['season_id'] as num?)?.toInt() ?? 0,
      mediaId: (json['media_id'] as num?)?.toInt() ?? 0,
      title: FormatUtils.stripHtmlTags(json['title']?.toString() ?? ''),
      cover: FormatUtils.normalizeUrl(json['cover']?.toString()),
      badge: json['badge']?.toString() ?? '',
      indexShow: json['index_show']?.toString() ?? '',
      score: json['score']?.toString() ?? '',
      desc: json['subTitle']?.toString() ?? json['desc']?.toString() ?? '',
      seasonTypeName: json['season_type_name']?.toString() ?? '',
    );
  }
}

class BangumiEpisode {
  final int epId;
  final int aid;
  final int cid;
  final String bvid;
  final String title;
  final String longTitle;
  final String cover;
  final String badge;

  const BangumiEpisode({
    required this.epId,
    required this.aid,
    required this.cid,
    required this.bvid,
    required this.title,
    required this.longTitle,
    required this.cover,
    this.badge = '',
  });

  factory BangumiEpisode.fromJson(Map<String, dynamic> json) {
    return BangumiEpisode(
      epId: (json['id'] as num?)?.toInt() ?? (json['ep_id'] as num?)?.toInt() ?? 0,
      aid: (json['aid'] as num?)?.toInt() ?? 0,
      cid: (json['cid'] as num?)?.toInt() ?? 0,
      bvid: json['bvid']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      longTitle: json['long_title']?.toString() ?? '',
      cover: FormatUtils.normalizeUrl(json['cover']?.toString()),
      badge: json['badge']?.toString() ?? '',
    );
  }
}

class BangumiDetail {
  final int seasonId;
  final String title;
  final String cover;
  final String evaluate;
  final String score;
  final String newEpDesc;
  final List<String> styles;
  final List<BangumiEpisode> episodes;

  const BangumiDetail({
    required this.seasonId,
    required this.title,
    required this.cover,
    required this.evaluate,
    required this.score,
    required this.newEpDesc,
    required this.styles,
    required this.episodes,
  });
}

class HotSearchWord {
  final String keyword;
  final String showName;
  final String iconUrl;

  const HotSearchWord({
    required this.keyword,
    required this.showName,
    this.iconUrl = '',
  });
}
