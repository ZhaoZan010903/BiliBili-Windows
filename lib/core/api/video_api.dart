import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:xml/xml.dart';
import '../constants/bili_constants.dart';
import '../../models/user_models.dart';
import '../../models/video_models.dart';
import '../utils/format_utils.dart';
import 'bili_http_client.dart';

class VideoApi {
  VideoApi._();
  static final BiliHttpClient _client = BiliHttpClient.instance;

  /// Fetches complete video detail, pages, UGC season, tags, UP card, and related videos.
  static Future<VideoDetail> fetchVideoDetail({
    String? bvid,
    int? aid,
  }) async {
    final params = <String, dynamic>{};
    if (bvid != null && bvid.isNotEmpty) {
      params['bvid'] = bvid;
    } else if (aid != null && aid > 0) {
      params['aid'] = aid;
    }

    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/view/detail',
      params: params,
    );
    final data = Map<String, dynamic>.from(json['data'] as Map);
    final view = Map<String, dynamic>.from(data['View'] as Map);
    final owner = view['owner'] is Map
        ? Map<String, dynamic>.from(view['owner'])
        : const <String, dynamic>{};
    final stat = view['stat'] is Map
        ? Map<String, dynamic>.from(view['stat'])
        : const <String, dynamic>{};
    final card = data['Card'] is Map
        ? Map<String, dynamic>.from(data['Card'])
        : const <String, dynamic>{};
    final cardInner = card['card'] is Map
        ? Map<String, dynamic>.from(card['card'])
        : const <String, dynamic>{};

    final pages = (view['pages'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => VideoPage.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final tags = (data['Tags'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => e['tag_name']?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();

    final related = (data['Related'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => VideoItem.fromRcmdJson(Map<String, dynamic>.from(e)))
        .where((v) => v.bvid.isNotEmpty)
        .toList();

    UgcSeasonInfo? season;
    if (view['ugc_season'] is Map) {
      final rawSeason = Map<String, dynamic>.from(view['ugc_season']);
      final episodes = <SeasonEpisode>[];
      final sections = rawSeason['sections'] as List? ?? const [];
      for (final sec in sections) {
        if (sec is Map && sec['episodes'] is List) {
          for (final ep in sec['episodes'] as List) {
            if (ep is Map) {
              final arc = ep['arc'] is Map
                  ? Map<String, dynamic>.from(ep['arc'])
                  : const <String, dynamic>{};
              episodes.add(
                SeasonEpisode(
                  aid: (ep['aid'] as num?)?.toInt() ?? 0,
                  cid: (ep['cid'] as num?)?.toInt() ?? 0,
                  bvid: ep['bvid']?.toString() ?? '',
                  title: ep['title']?.toString() ?? '',
                  duration: (arc['duration'] as num?)?.toInt() ?? 0,
                ),
              );
            }
          }
        }
      }
      if (episodes.isNotEmpty) {
        season = UgcSeasonInfo(
          title: rawSeason['title']?.toString() ?? '合集',
          episodes: episodes,
        );
      }
    }

    return VideoDetail(
      aid: (view['aid'] as num?)?.toInt() ?? 0,
      bvid: view['bvid']?.toString() ?? '',
      cid: (view['cid'] as num?)?.toInt() ?? (pages.isNotEmpty ? pages.first.cid : 0),
      title: view['title']?.toString() ?? '',
      desc: view['desc']?.toString() ?? '',
      cover: FormatUtils.normalizeUrl(view['pic']?.toString()),
      duration: (view['duration'] as num?)?.toInt() ?? 0,
      pubdate: (view['pubdate'] as num?)?.toInt() ?? 0,
      tname: view['tname']?.toString() ?? '',
      ownerMid: (owner['mid'] as num?)?.toInt() ?? 0,
      ownerName: owner['name']?.toString() ?? '',
      ownerFace: FormatUtils.normalizeUrl(owner['face']?.toString()),
      ownerSign: cardInner['sign']?.toString() ?? '',
      ownerFans: (card['follower'] as num?)?.toInt() ?? 0,
      viewCount: (stat['view'] as num?)?.toInt() ?? 0,
      danmakuCount: (stat['danmaku'] as num?)?.toInt() ?? 0,
      replyCount: (stat['reply'] as num?)?.toInt() ?? 0,
      favoriteCount: (stat['favorite'] as num?)?.toInt() ?? 0,
      coinCount: (stat['coin'] as num?)?.toInt() ?? 0,
      shareCount: (stat['share'] as num?)?.toInt() ?? 0,
      likeCount: (stat['like'] as num?)?.toInt() ?? 0,
      pages: pages,
      tags: tags,
      related: related,
      ugcSeason: season,
    );
  }

  /// Fetches video play streams (DASH video+audio and/or MP4 fallback), respecting account permissions.
  static Future<PlayUrlResult> fetchPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/player/wbi/playurl',
      signWbi: true,
      params: {
        'bvid': bvid,
        'cid': cid,
        'qn': qn,
        'fnval': 4048,
        'fnver': 0,
        'fourk': 1,
        'try_look': 1,
      },
    );
    return _parsePlayUrlData(Map<String, dynamic>.from(json['data'] as Map));
  }

  /// Fetches Bangumi / PGC season details and episode list.
  static Future<BangumiDetail> fetchBangumiDetail(int seasonId) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/pgc/view/web/season',
      params: {'season_id': seasonId},
    );
    final result = Map<String, dynamic>.from(json['result'] as Map);
    final rating = result['rating'] is Map
        ? Map<String, dynamic>.from(result['rating'])
        : const <String, dynamic>{};
    final newEp = result['new_ep'] is Map
        ? Map<String, dynamic>.from(result['new_ep'])
        : const <String, dynamic>{};
    final styles = (result['styles'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    final episodes = (result['episodes'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => BangumiEpisode.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    return BangumiDetail(
      seasonId: seasonId,
      title: result['title']?.toString() ?? '',
      cover: FormatUtils.normalizeUrl(result['cover']?.toString()),
      evaluate: result['evaluate']?.toString() ?? '',
      score: rating['score']?.toString() ?? '',
      newEpDesc: newEp['desc']?.toString() ?? '',
      styles: styles,
      episodes: episodes,
    );
  }

  /// Fetches Bangumi / PGC episode playurl (respects user account permissions).
  static Future<PlayUrlResult> fetchPgcPlayUrl({
    required int epId,
    required int cid,
    int qn = 80,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/pgc/player/web/playurl',
      params: {
        'ep_id': epId,
        'cid': cid,
        'qn': qn,
        'fnval': 4048,
        'fourk': 1,
      },
    );
    final data = json['result'] is Map
        ? Map<String, dynamic>.from(json['result'] as Map)
        : Map<String, dynamic>.from(json['data'] as Map);
    return _parsePlayUrlData(data);
  }

  static PlayUrlResult _parsePlayUrlData(Map<String, dynamic> data) {
    final currentQuality = (data['quality'] as num?)?.toInt() ?? 80;
    final acceptQ = (data['accept_quality'] as List? ?? const [])
        .map((e) => (e as num).toInt())
        .toList();
    final acceptDesc = (data['accept_description'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();

    final qualities = <VideoQualityOption>[];
    for (int i = 0; i < acceptQ.length; i++) {
      final q = acceptQ[i];
      final desc = i < acceptDesc.length
          ? acceptDesc[i]
          : (BiliConstants.qualityLabels[q] ?? '${q}P');
      qualities.add(VideoQualityOption(qn: q, description: desc));
    }

    final dashVideos = <DashMediaStream>[];
    final dashAudios = <DashMediaStream>[];
    if (data['dash'] is Map) {
      final dash = Map<String, dynamic>.from(data['dash'] as Map);
      for (final v in (dash['video'] as List? ?? const [])) {
        if (v is Map) {
          dashVideos.add(DashMediaStream.fromJson(Map<String, dynamic>.from(v)));
        }
      }
      for (final a in (dash['audio'] as List? ?? const [])) {
        if (a is Map) {
          dashAudios.add(DashMediaStream.fromJson(Map<String, dynamic>.from(a)));
        }
      }
      // Parse official Dolby Atmos (30250) and Hi-Res FLAC (30251) audio tracks if present
      if (dash['dolby'] is Map) {
        final dolbyAudios = (dash['dolby'] as Map)['audio'];
        if (dolbyAudios is List) {
          for (final a in dolbyAudios) {
            if (a is Map) {
              dashAudios.add(
                DashMediaStream.fromJson(Map<String, dynamic>.from(a)),
              );
            }
          }
        }
      }
      if (dash['flac'] is Map) {
        final flacAudio = (dash['flac'] as Map)['audio'];
        if (flacAudio is Map) {
          dashAudios.add(
            DashMediaStream.fromJson(Map<String, dynamic>.from(flacAudio)),
          );
        }
      }
    }

    String? durl;
    if (data['durl'] is List && (data['durl'] as List).isNotEmpty) {
      final first = (data['durl'] as List).first;
      if (first is Map) {
        durl = first['url']?.toString();
      }
    }

    return PlayUrlResult(
      currentQuality: currentQuality,
      qualities: qualities,
      dashVideos: dashVideos,
      dashAudios: dashAudios,
      fallbackDurl: durl,
    );
  }

  /// Fetches live room stream URL (HLS or FLV).
  static Future<({String streamUrl, String title, int online, String areaName})>
      fetchLivePlayInfo(int roomId) async {
    const liveHeaders = {
      'Referer': 'https://live.bilibili.com/',
      'Origin': 'https://live.bilibili.com',
    };
    String title = '';
    int online = 0;
    String areaName = '';

    try {
      final infoJson = await _client.getJson(
        '${BiliConstants.liveApiBase}/room/v1/Room/get_info',
        headers: liveHeaders,
        params: {'room_id': roomId},
      );
      final infoData = infoJson['data'];
      if (infoData is Map) {
        title = infoData['title']?.toString() ?? '';
        online = (infoData['online'] as num?)?.toInt() ?? 0;
        areaName = infoData['area_name']?.toString() ?? '';
      }
    } catch (_) {}

    final playJson = await _client.getJson(
      '${BiliConstants.liveApiBase}/xlive/web-room/v2/index/getRoomPlayInfo',
      headers: liveHeaders,
      params: {
        'room_id': roomId,
        'protocol': '0,1',
        'format': '0,1,2',
        'codec': '0,1',
        'qn': 10000,
        'platform': 'web',
        'ptype': 8,
      },
    );

    String streamUrl = '';
    final streams = playJson['data']?['playurl_info']?['playurl']?['stream'];
    if (streams is List) {
      // Prefer http_hls (fmp4/ts) or http_stream (flv)
      for (final s in streams) {
        if (s is! Map) continue;
        final formats = s['format'] as List? ?? const [];
        for (final f in formats) {
          if (f is! Map) continue;
          final codecs = f['codec'] as List? ?? const [];
          for (final c in codecs) {
            if (c is! Map) continue;
            final baseUrl = c['base_url']?.toString() ?? '';
            final urlInfos = c['url_info'] as List? ?? const [];
            if (baseUrl.isNotEmpty && urlInfos.isNotEmpty && urlInfos.first is Map) {
              final host = urlInfos.first['host']?.toString() ?? '';
              final extra = urlInfos.first['extra']?.toString() ?? '';
              if (host.isNotEmpty) {
                streamUrl = '$host$baseUrl$extra';
                break;
              }
            }
          }
          if (streamUrl.isNotEmpty) break;
        }
        if (streamUrl.isNotEmpty) break;
      }
    }

    if (streamUrl.isEmpty) {
      try {
        final h5Json = await _client.getJson(
          '${BiliConstants.liveApiBase}/room/v1/Room/playUrl',
          headers: liveHeaders,
          params: {'cid': roomId, 'platform': 'h5', 'quality': 4},
        );
        final durl = h5Json['data']?['durl'];
        if (durl is List && durl.isNotEmpty && durl.first is Map) {
          streamUrl = durl.first['url']?.toString() ?? '';
        }
      } catch (_) {}
    }

    return (
      streamUrl: streamUrl,
      title: title,
      online: online,
      areaName: areaName,
    );
  }

  /// Fetches real Bilibili XML danmaku for a video CID, trying `/x/v1/dm/list.so` first then `comment.bilibili.com`.
  static Future<List<DanmakuItem>> fetchDanmakuXml(int cid) async {
    if (cid <= 0) return const [];
    final urls = [
      '${BiliConstants.apiBase}/x/v1/dm/list.so?oid=$cid',
      '${BiliConstants.commentBase}/$cid.xml',
    ];
    for (final url in urls) {
      try {
        final res = await _client.dio.get<List<int>>(
          url,
          options: Options(
            responseType: ResponseType.bytes,
            headers: {'Accept-Encoding': 'identity'},
          ),
        );
        final bytes = res.data;
        if (bytes == null || bytes.isEmpty) continue;
        final xmlText = _decodeDanmakuBytes(bytes);
        final doc = XmlDocument.parse(xmlText);
        final items = <DanmakuItem>[];

        for (final node in doc.findAllElements('d')) {
          final pAttr = node.getAttribute('p');
          final text = node.innerText.trim();
          if (pAttr == null || text.isEmpty) continue;
          final parts = pAttr.split(',');
          if (parts.length < 4) continue;
          final timeSec = double.tryParse(parts[0]) ?? 0;
          final mode = int.tryParse(parts[1]) ?? 1;
          final fontSize = double.tryParse(parts[2]) ?? 25;
          final colorVal = int.tryParse(parts[3]) ?? 0xFFFFFF;
          items.add(
            DanmakuItem(
              timeSec: timeSec,
              mode: mode,
              fontSize: fontSize,
              color: 0xFF000000 | (colorVal & 0xFFFFFF),
              text: text,
            ),
          );
        }
        if (items.isNotEmpty) {
          items.sort((a, b) => a.timeSec.compareTo(b.timeSec));
          return items;
        }
      } catch (_) {}
    }
    return const [];
  }

  static String _decodeDanmakuBytes(List<int> bytes) {
    // Try plain UTF-8 first if it already looks like XML
    if (bytes.length > 5 && bytes[0] == 0x3C) {
      return utf8.decode(bytes, allowMalformed: true);
    }
    try {
      return utf8.decode(ZLibCodec(raw: true).decode(bytes), allowMalformed: true);
    } catch (_) {}
    try {
      return utf8.decode(zlib.decode(bytes), allowMalformed: true);
    } catch (_) {}
    try {
      return utf8.decode(gzip.decode(bytes), allowMalformed: true);
    } catch (_) {}
    return utf8.decode(bytes, allowMalformed: true);
  }

  static Future<void> sendDanmaku({
    required int oid,
    required String bvid,
    required String msg,
    required int progressMs,
    int mode = 1,
    int color = 16777215,
    int fontsize = 25,
  }) async {
    await _client.postForm(
      '${BiliConstants.apiBase}/x/v2/dm/post',
      data: {
        'type': 1,
        'oid': oid,
        'bvid': bvid,
        'msg': msg,
        'progress': progressMs,
        'mode': mode,
        'color': color,
        'fontsize': fontsize,
        'pool': 0,
        'rnd': DateTime.now().microsecondsSinceEpoch,
      },
    );
  }

  /// Fetches paginated comments (mode: 3 = hot, 2 = latest), returning full 20-item pages.
  static Future<({
    List<CommentItem> replies,
    int total,
    int nextPage,
    String nextOffset,
    bool isEnd,
  })> fetchComments({
    required int oid,
    int mode = 3,
    int next = 0,
    String offset = '',
  }) async {
    final isLoggedIn = await _client.hasLoginCookie();
    if (isLoggedIn) {
      try {
        final paginationStr = jsonEncode({'offset': offset});
        final json = await _client.getJson(
          '${BiliConstants.apiBase}/x/v2/reply/wbi/main',
          signWbi: true,
          params: {
            'type': 1,
            'oid': oid,
            'mode': mode,
            'pagination_str': paginationStr,
            'plat': 1,
          },
        );
        final data = Map<String, dynamic>.from(json['data'] as Map);
        final cursor = data['cursor'] is Map
            ? Map<String, dynamic>.from(data['cursor'])
            : const <String, dynamic>{};
        final pagReply = cursor['pagination_reply'] is Map
            ? Map<String, dynamic>.from(cursor['pagination_reply'])
            : const <String, dynamic>{};
        final rawReplies = data['replies'] as List? ?? const [];
        final replies = rawReplies
            .whereType<Map>()
            .map((e) => CommentItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        final total = (cursor['all_count'] as num?)?.toInt() ?? replies.length;
        final nextOffset = pagReply['next_offset']?.toString() ?? '';
        final isEnd = cursor['is_end'] == true || nextOffset.isEmpty;
        if (replies.length >= 5 || total <= 5 || isEnd) {
          return (
            replies: replies,
            total: total,
            nextPage: next + 1,
            nextOffset: nextOffset,
            isEnd: isEnd,
          );
        }
      } catch (_) {}
    }

    // Reliable full 20-reply/page endpoint (works cleanly for both guests & logged-in users)
    final page = next <= 0 ? 1 : next;
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/v2/reply',
      params: {
        'type': 1,
        'oid': oid,
        'sort': mode == 3 ? 2 : 0,
        'pn': page,
        'ps': 20,
      },
    );
    final data = Map<String, dynamic>.from(json['data'] as Map);
    final pageInfo = data['page'] is Map
        ? Map<String, dynamic>.from(data['page'])
        : const <String, dynamic>{};
    final rawReplies = data['replies'] as List? ?? const [];
    final replies = rawReplies
        .whereType<Map>()
        .map((e) => CommentItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return (
      replies: replies,
      total: (pageInfo['count'] as num?)?.toInt() ?? replies.length,
      nextPage: page + 1,
      nextOffset: '',
      isEnd: replies.length < 20,
    );
  }

  static Future<List<CommentItem>> fetchSubReplies({
    required int oid,
    required int rootRpid,
    int page = 1,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/v2/reply/reply',
      params: {
        'type': 1,
        'oid': oid,
        'root': rootRpid,
        'pn': page,
        'ps': 20,
      },
    );
    final raw = json['data']?['replies'] as List? ?? const [];
    return raw
        .whereType<Map>()
        .map((e) => CommentItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<void> postComment({
    required int oid,
    required String message,
    int? rootRpid,
    int? parentRpid,
  }) async {
    final data = <String, dynamic>{
      'type': 1,
      'oid': oid,
      'message': message,
      'plat': 1,
    };
    if (rootRpid != null) data['root'] = rootRpid;
    if (parentRpid != null) data['parent'] = parentRpid;
    await _client.postForm('${BiliConstants.apiBase}/x/v2/reply/add', data: data);
  }

  static Future<void> likeComment({
    required int oid,
    required int rpid,
    required bool like,
  }) async {
    await _client.postForm(
      '${BiliConstants.apiBase}/x/v2/reply/action',
      data: {
        'type': 1,
        'oid': oid,
        'rpid': rpid,
        'action': like ? 1 : 0,
      },
    );
  }

  static Future<({bool liked, int coins, bool favored, bool following})>
      fetchVideoRelationStatus({
    required String bvid,
    required int aid,
    required int ownerMid,
  }) async {
    bool liked = false;
    int coins = 0;
    bool favored = false;
    bool following = false;

    if (!await _client.hasLoginCookie()) {
      return (liked: false, coins: 0, favored: false, following: false);
    }

    await Future.wait([
      () async {
        try {
          final r = await _client.getJson(
            '${BiliConstants.apiBase}/x/web-interface/archive/has/like',
            params: {'bvid': bvid},
          );
          liked = ((r['data'] as num?)?.toInt() ?? 0) == 1;
        } catch (_) {}
      }(),
      () async {
        try {
          final r = await _client.getJson(
            '${BiliConstants.apiBase}/x/web-interface/archive/coins',
            params: {'bvid': bvid},
          );
          coins = (r['data']?['multiply'] as num?)?.toInt() ?? 0;
        } catch (_) {}
      }(),
      () async {
        try {
          final r = await _client.getJson(
            '${BiliConstants.apiBase}/x/v2/fav/video/favoured',
            params: {'aid': aid},
          );
          favored = r['data']?['favoured'] == true;
        } catch (_) {}
      }(),
      () async {
        if (ownerMid <= 0) return;
        try {
          final r = await _client.getJson(
            '${BiliConstants.apiBase}/x/relation',
            params: {'fid': ownerMid},
          );
          final attr = (r['data']?['attribute'] as num?)?.toInt() ?? 0;
          following = attr == 2 || attr == 6;
        } catch (_) {}
      }(),
    ]);

    return (liked: liked, coins: coins, favored: favored, following: following);
  }

  static Future<void> toggleLike({
    required String bvid,
    required bool like,
  }) async {
    await _client.postForm(
      '${BiliConstants.apiBase}/x/web-interface/archive/like',
      data: {'bvid': bvid, 'like': like ? 1 : 2},
    );
  }

  static Future<void> addCoin({
    required String bvid,
    int multiply = 1,
    bool alsoLike = true,
  }) async {
    await _client.postForm(
      '${BiliConstants.apiBase}/x/web-interface/coin/add',
      data: {
        'bvid': bvid,
        'multiply': multiply,
        'select_like': alsoLike ? 1 : 0,
      },
    );
  }

  static Future<List<FavFolder>> fetchFavFoldersForVideo({
    required int mid,
    required int aid,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/v3/fav/folder/created/list-all',
      params: {'up_mid': mid, 'rid': aid, 'type': 2},
    );
    final list = json['data']?['list'] as List? ?? const [];
    return list
        .whereType<Map>()
        .map((e) => FavFolder.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<void> dealFavorite({
    required int aid,
    List<int> addFolderIds = const [],
    List<int> delFolderIds = const [],
  }) async {
    await _client.postForm(
      '${BiliConstants.apiBase}/x/v3/fav/resource/deal',
      data: {
        'rid': aid,
        'type': 2,
        'add_media_ids': addFolderIds.join(','),
        'del_media_ids': delFolderIds.join(','),
      },
    );
  }

  static Future<void> modifyFollow({
    required int fid,
    required bool follow,
  }) async {
    await _client.postForm(
      '${BiliConstants.apiBase}/x/relation/modify',
      data: {
        'fid': fid,
        'act': follow ? 1 : 2,
        're_src': 11,
      },
    );
  }

  static Future<void> addWatchLater({required String bvid}) async {
    await _client.postForm(
      '${BiliConstants.apiBase}/x/v2/history/toview/add',
      data: {'bvid': bvid},
    );
  }

  /// Fetches official progress-bar thumbnail sprite sheets (`/x/player/videoshot`).
  static Future<VideoShotData?> fetchVideoShot({
    required String bvid,
    required int cid,
  }) async {
    if (bvid.isEmpty || cid <= 0) return null;
    try {
      final json = await _client.getJson(
        '${BiliConstants.apiBase}/x/player/videoshot',
        params: {'bvid': bvid, 'cid': cid, 'index': 1},
      );
      final data = json['data'];
      if (data is! Map) return null;
      final images = (data['image'] as List? ?? const [])
          .map((e) => FormatUtils.normalizeUrl(e?.toString()))
          .where((s) => s.isNotEmpty)
          .toList();
      if (images.isEmpty) return null;
      final index = (data['index'] as List? ?? const [])
          .whereType<num>()
          .map((e) => e.toInt())
          .toList();
      return VideoShotData(
        images: images,
        imgXLen: (data['img_x_len'] as num?)?.toInt() ?? 10,
        imgYLen: (data['img_y_len'] as num?)?.toInt() ?? 10,
        imgXSize: (data['img_x_size'] as num?)?.toInt() ?? 160,
        imgYSize: (data['img_y_size'] as num?)?.toInt() ?? 90,
        index: index,
      );
    } catch (_) {
      return null;
    }
  }

  /// Fetches real-time concurrent viewer count (`/x/player/online/total`).
  static Future<String> fetchOnlineTotal({
    required String bvid,
    required int cid,
  }) async {
    if (bvid.isEmpty || cid <= 0) return '';
    try {
      final json = await _client.getJson(
        '${BiliConstants.apiBase}/x/player/online/total',
        params: {'bvid': bvid, 'cid': cid},
      );
      final data = json['data'];
      if (data is Map) {
        final total = data['total']?.toString() ?? '';
        if (total.isNotEmpty) return total;
        return data['count']?.toString() ?? '';
      }
    } catch (_) {}
    return '';
  }

  /// Fetches player v2 metadata: CC/AI subtitles, video chapters (`view_points`), and resume position.
  static Future<PlayerV2Info> fetchPlayerV2({
    required String bvid,
    required int cid,
  }) async {
    if (bvid.isEmpty || cid <= 0) return const PlayerV2Info();
    Map<String, dynamic>? data;
    try {
      final json = await _client.getJson(
        '${BiliConstants.apiBase}/x/player/wbi/v2',
        signWbi: true,
        params: {'bvid': bvid, 'cid': cid},
      );
      if (json['data'] is Map) {
        data = Map<String, dynamic>.from(json['data'] as Map);
      }
    } catch (_) {}

    if (data == null) {
      try {
        final json = await _client.getJson(
          '${BiliConstants.apiBase}/x/player/v2',
          params: {'bvid': bvid, 'cid': cid},
        );
        if (json['data'] is Map) {
          data = Map<String, dynamic>.from(json['data'] as Map);
        }
      } catch (_) {}
    }

    if (data == null) return const PlayerV2Info();

    final subtitles = <SubtitleTrackInfo>[];
    final rawSub = data['subtitle'];
    if (rawSub is Map && rawSub['subtitles'] is List) {
      for (final s in rawSub['subtitles'] as List) {
        if (s is! Map) continue;
        final url = FormatUtils.normalizeUrl(s['subtitle_url']?.toString());
        if (url.isEmpty) continue;
        subtitles.add(
          SubtitleTrackInfo(
            id: (s['id'] as num?)?.toInt() ?? 0,
            lan: s['lan']?.toString() ?? '',
            lanDoc: s['lan_doc']?.toString() ?? '字幕',
            subtitleUrl: url,
          ),
        );
      }
    }

    final chapters = <VideoChapterPoint>[];
    final rawVp = data['view_points'];
    if (rawVp is List) {
      for (final vp in rawVp) {
        if (vp is! Map) continue;
        final content = vp['content']?.toString().trim() ?? '';
        if (content.isEmpty) continue;
        chapters.add(
          VideoChapterPoint(
            fromSec: (vp['from'] as num?)?.toInt() ?? 0,
            toSec: (vp['to'] as num?)?.toInt() ?? 0,
            content: content,
            imgUrl: FormatUtils.normalizeUrl(vp['imgUrl']?.toString()),
          ),
        );
      }
    }

    return PlayerV2Info(
      subtitles: subtitles,
      chapters: chapters,
      lastPlayTimeMs: (data['last_play_time'] as num?)?.toInt() ?? 0,
      lastPlayCid: (data['last_play_cid'] as num?)?.toInt() ?? 0,
    );
  }

  /// Downloads and parses Bilibili JSON subtitle cues.
  static Future<List<SubtitleCue>> fetchSubtitleCues(String subtitleUrl) async {
    final url = FormatUtils.normalizeUrl(subtitleUrl);
    if (url.isEmpty) return const [];
    try {
      final res = await _client.dio.get<dynamic>(
        url,
        options: Options(headers: {'Referer': BiliConstants.referer}),
      );
      final raw = res.data is String
          ? jsonDecode(res.data as String)
          : res.data;
      if (raw is! Map) return const [];
      final body = raw['body'] as List? ?? const [];
      final cues = <SubtitleCue>[];
      for (final item in body) {
        if (item is! Map) continue;
        final content = item['content']?.toString().trim() ?? '';
        if (content.isEmpty) continue;
        cues.add(
          SubtitleCue(
            fromSec: (item['from'] as num?)?.toDouble() ?? 0,
            toSec: (item['to'] as num?)?.toDouble() ?? 0,
            content: content,
          ),
        );
      }
      return cues;
    } catch (_) {
      return const [];
    }
  }

  static Future<void> reportHeartbeat({
    required int aid,
    required int cid,
    required int playedTimeSec,
  }) async {
    if (!await _client.hasLoginCookie()) return;
    try {
      await _client.postForm(
        '${BiliConstants.apiBase}/x/click-interface/web/heartbeat',
        data: {
          'aid': aid,
          'cid': cid,
          'played_time': playedTimeSec,
          'realtime': playedTimeSec,
          'type': 3,
          'play_type': 0,
        },
      );
    } catch (_) {}
  }
}
