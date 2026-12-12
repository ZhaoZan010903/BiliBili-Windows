import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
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
        'fnver': 0,
        'fourk': 1,
        'try_look': 1,
      },
    );
    final raw = json['result'] ?? json['data'];
    if (raw is! Map) {
      throw const BiliApiException(-1, '番剧播放地址暂不可用（可能需要大会员或地区限制）');
    }
    final data = Map<String, dynamic>.from(raw);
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

    // Parse official support_formats metadata for accurate 登录 / 大会员 / 限免 badges
    final formatMeta = <int, Map<String, dynamic>>{};
    for (final sf in (data['support_formats'] as List? ?? const [])) {
      if (sf is Map) {
        final q = (sf['quality'] as num?)?.toInt() ?? 0;
        if (q > 0) {
          formatMeta[q] = Map<String, dynamic>.from(sf);
        }
      }
    }

    final qualities = <VideoQualityOption>[];
    for (int i = 0; i < acceptQ.length; i++) {
      final q = acceptQ[i];
      final meta = formatMeta[q];
      final desc = i < acceptDesc.length
          ? acceptDesc[i]
          : (meta?['new_description']?.toString() ??
              BiliConstants.qualityLabels[q] ??
              '${q}P');
      final needLogin = meta != null
          ? (meta['need_login'] == true || q == 80 && formatMeta.isEmpty)
          : q >= 80;
      final needVip = meta != null
          ? (meta['need_vip'] == true)
          : (q >= 112 || q == 74);
      final superText = meta?['superscript']?.toString() ?? '';
      qualities.add(
        VideoQualityOption(
          qn: q,
          description: desc,
          needLogin: needLogin && !needVip,
          needVip: needVip,
          displayDesc: meta?['display_desc']?.toString() ?? '',
          superscript: superText,
          isFreeTrial: superText.contains('限免'),
        ),
      );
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

  /// Fetches complete live room info, all quality tiers, and all CDN backup lines.
  static Future<LivePlayInfo> fetchLivePlayDetail(
    int roomId, {
    int qn = 10000,
  }) async {
    const liveHeaders = {
      'Referer': 'https://live.bilibili.com/',
      'Origin': 'https://live.bilibili.com',
    };
    String title = '';
    int online = 0;
    String areaName = '';
    int realRoomId = roomId;
    int uid = 0;
    int liveStatus = 1;

    try {
      final infoJson = await _client.getJson(
        '${BiliConstants.liveApiBase}/room/v1/Room/get_info',
        headers: liveHeaders,
        params: {'room_id': roomId},
      );
      final infoData = infoJson['data'];
      if (infoData is Map) {
        realRoomId = (infoData['room_id'] as num?)?.toInt() ?? roomId;
        uid = (infoData['uid'] as num?)?.toInt() ?? 0;
        title = infoData['title']?.toString() ?? '';
        online = (infoData['online'] as num?)?.toInt() ?? 0;
        areaName = infoData['area_name']?.toString() ?? '';
        liveStatus = (infoData['live_status'] as num?)?.toInt() ?? 1;
      }
    } catch (_) {}

    final playJson = await _client.getJson(
      '${BiliConstants.liveApiBase}/xlive/web-room/v2/index/getRoomPlayInfo',
      headers: liveHeaders,
      params: {
        'room_id': realRoomId,
        'protocol': '0,1',
        'format': '0,1,2',
        'codec': '0,1',
        'qn': qn,
        'platform': 'web',
        'ptype': 8,
      },
    );

    final playData = playJson['data'] is Map
        ? Map<String, dynamic>.from(playJson['data'] as Map)
        : const <String, dynamic>{};
    if (uid <= 0) {
      uid = (playData['uid'] as num?)?.toInt() ?? 0;
    }
    if (realRoomId <= 0) {
      realRoomId = (playData['room_id'] as num?)?.toInt() ?? roomId;
    }

    final playurlInfo = playData['playurl_info'] is Map
        ? playData['playurl_info'] as Map
        : const {};
    final playurl = playurlInfo['playurl'] is Map
        ? playurlInfo['playurl'] as Map
        : const {};

    // Parse quality descriptions (g_qn_desc)
    final qnDescMap = <int, String>{};
    for (final item in (playurl['g_qn_desc'] as List? ?? const [])) {
      if (item is Map) {
        final q = (item['qn'] as num?)?.toInt() ?? 0;
        final desc = item['desc']?.toString() ?? '';
        if (q > 0 && desc.isNotEmpty) qnDescMap[q] = desc;
      }
    }

    final urls = <String>[];
    final acceptQns = <int>[];
    int currentQn = qn;

    final streams = playurl['stream'];
    if (streams is List) {
      for (final s in streams) {
        if (s is! Map) continue;
        final formats = s['format'] as List? ?? const [];
        for (final f in formats) {
          if (f is! Map) continue;
          final codecs = f['codec'] as List? ?? const [];
          for (final c in codecs) {
            if (c is! Map) continue;
            if (acceptQns.isEmpty) {
              currentQn = (c['current_qn'] as num?)?.toInt() ?? currentQn;
              for (final aq in (c['accept_qn'] as List? ?? const [])) {
                if (aq is num) acceptQns.add(aq.toInt());
              }
            }
            final baseUrl = c['base_url']?.toString() ?? '';
            final urlInfos = c['url_info'] as List? ?? const [];
            for (final ui in urlInfos) {
              if (ui is! Map) continue;
              final host = ui['host']?.toString() ?? '';
              final extra = ui['extra']?.toString() ?? '';
              if (baseUrl.isNotEmpty && host.isNotEmpty) {
                final full = '$host$baseUrl$extra';
                if (!urls.contains(full)) urls.add(full);
              }
            }
          }
        }
      }
    }

    if (urls.isEmpty) {
      try {
        final h5Json = await _client.getJson(
          '${BiliConstants.liveApiBase}/room/v1/Room/playUrl',
          headers: liveHeaders,
          params: {'cid': realRoomId, 'platform': 'h5', 'quality': 4},
        );
        final durl = h5Json['data']?['durl'];
        if (durl is List) {
          for (final d in durl) {
            if (d is Map) {
              final u = d['url']?.toString() ?? '';
              if (u.isNotEmpty && !urls.contains(u)) urls.add(u);
            }
          }
        }
      } catch (_) {}
    }

    final qualities = acceptQns
        .map(
          (q) => LiveQualityOption(
            qn: q,
            description: qnDescMap[q] ??
                switch (q) {
                  10000 => '原画',
                  400 => '蓝光',
                  250 => '超清',
                  150 => '高清',
                  80 => '流畅',
                  _ => '画质 $q',
                },
          ),
        )
        .toList();

    return LivePlayInfo(
      roomId: roomId,
      realRoomId: realRoomId,
      uid: uid,
      streamUrl: urls.isNotEmpty ? urls.first : '',
      backupUrls: urls.length > 1 ? urls.sublist(1) : const [],
      currentQn: currentQn,
      qualities: qualities,
      title: title,
      online: online,
      areaName: areaName,
      liveStatus: liveStatus,
    );
  }

  /// Fetches live room WebSocket connection hosts & auth token (`getDanmuInfo`).
  static Future<({String token, List<String> wsUrls})> fetchLiveDanmuInfo(
    int realRoomId,
  ) async {
    const fallback = (
      token: '',
      wsUrls: ['wss://broadcastlv.chat.bilibili.com:443/sub'],
    );
    if (realRoomId <= 0) return fallback;
    try {
      final json = await _client.getJson(
        '${BiliConstants.liveApiBase}/xlive/web-room/v1/index/getDanmuInfo',
        signWbi: true,
        headers: const {
          'Referer': 'https://live.bilibili.com/',
          'Origin': 'https://live.bilibili.com',
        },
        params: {'id': realRoomId, 'type': 0},
      );
      final data = json['data'];
      if (data is! Map) return fallback;
      final token = data['token']?.toString() ?? '';
      final urls = <String>[];
      for (final h in (data['host_list'] as List? ?? const [])) {
        if (h is Map) {
          final host = h['host']?.toString() ?? '';
          final wssPort = (h['wss_port'] as num?)?.toInt() ?? 443;
          if (host.isNotEmpty) {
            urls.add('wss://$host:$wssPort/sub');
          }
        }
      }
      if (urls.isEmpty) {
        urls.add('wss://broadcastlv.chat.bilibili.com:443/sub');
      }
      return (token: token, wsUrls: urls);
    } catch (_) {
      return fallback;
    }
  }

  /// Backward-compatible live room stream URL helper.
  static Future<({String streamUrl, String title, int online, String areaName})>
      fetchLivePlayInfo(int roomId) async {
    final detail = await fetchLivePlayDetail(roomId);
    return (
      streamUrl: detail.streamUrl,
      title: detail.title,
      online: detail.online,
      areaName: detail.areaName,
    );
  }

  /// Fetches official Protobuf segmented danmaku (`/x/v2/dm/web/seg.so`) with REAL
  /// 1..10 Smart Cloud Shield weights, `dmid`, `ctime`, `midHash`, and high-density coverage!
  /// Falls back transparently to XML `list.so` when protobuf segments are unavailable.
  static Future<List<DanmakuItem>> fetchDanmakuSegments({
    required int aid,
    required int cid,
    int durationSec = 0,
  }) async {
    if (cid <= 0) return const [];
    final segmentCount = durationSec > 0
        ? ((durationSec / 360.0).ceil()).clamp(1, 8)
        : 2;

    try {
      final rawSegments = await Future.wait(
        List.generate(segmentCount, (i) async {
          try {
            final res = await _client.dio.get<List<int>>(
              '${BiliConstants.apiBase}/x/v2/dm/web/seg.so',
              queryParameters: {
                'type': 1,
                'oid': cid,
                if (aid > 0) 'pid': aid,
                'segment_index': i + 1,
              },
              options: Options(
                responseType: ResponseType.bytes,
                headers: {'Referer': BiliConstants.referer},
                receiveTimeout: const Duration(seconds: 6),
              ),
            );
            final data = res.data;
            if (data != null && data.length > 4) return data;
          } catch (_) {}
          return const <int>[];
        }),
      );

      final nonEmpty = rawSegments.where((b) => b.isNotEmpty).toList();
      if (nonEmpty.isNotEmpty) {
        final parsed = await Isolate.run(
          () => _parseDanmakuProtoSegmentsIsolate(nonEmpty),
        );
        if (parsed.isNotEmpty) return parsed;
      }
    } catch (_) {}

    return fetchDanmakuXml(cid);
  }

  /// Likes or unlikes an individual on-screen danmaku (`/x/v2/dm/thumbup/add`).
  static Future<void> likeDanmaku({
    required int cid,
    required int dmid,
    required bool like,
  }) async {
    if (cid <= 0 || dmid <= 0) return;
    await _client.postForm(
      '${BiliConstants.apiBase}/x/v2/dm/thumbup/add',
      data: {
        'oid': cid,
        'dmid': dmid,
        'op': like ? 1 : 2,
        'platform': 'web_player',
      },
    );
  }

  static List<BiliEmotePackage>? _emoteCache;

  /// Clears cached comment emote packages (e.g. after login/logout).
  static void clearEmoteCache() {
    _emoteCache = null;
  }

  /// Fetches real image-backed Bilibili comment sticker packages (小黄脸 / tv小电视 / 热词系列).
  static Future<List<BiliEmotePackage>> fetchCommentEmotes() async {
    if (_emoteCache != null && _emoteCache!.isNotEmpty) {
      return _emoteCache!;
    }
    final endpoints = [
      '${BiliConstants.apiBase}/x/emote/user/panel/web',
      '${BiliConstants.apiBase}/x/emote/setting/panel',
    ];
    for (final ep in endpoints) {
      try {
        final json = await _client.getJson(
          ep,
          params: {'business': 'reply'},
        );
        final rawPkgs = json['data']?['packages'] as List? ?? const [];
        final pkgs = <BiliEmotePackage>[];
        for (final p in rawPkgs) {
          if (p is! Map) continue;
          final name = p['text']?.toString().trim() ?? '';
          final rawEmotes = p['emote'] as List? ?? const [];
          if (name.isEmpty || rawEmotes.isEmpty) continue;
          final items = <BiliEmoteItem>[];
          for (final e in rawEmotes) {
            if (e is! Map) continue;
            final txt = e['text']?.toString() ?? '';
            final url = FormatUtils.normalizeUrl(e['url']?.toString());
            if (txt.isEmpty) continue;
            items.add(
              BiliEmoteItem(
                text: txt,
                url: url,
                alias: e['meta'] is Map
                    ? (e['meta']['alias']?.toString() ?? '')
                    : '',
              ),
            );
          }
          if (items.isNotEmpty) {
            pkgs.add(
              BiliEmotePackage(
                id: (p['id'] as num?)?.toInt() ?? pkgs.length,
                name: name,
                iconUrl: FormatUtils.normalizeUrl(p['url']?.toString()),
                emotes: items,
              ),
            );
          }
        }
        if (pkgs.isNotEmpty) {
          _emoteCache = pkgs;
          return pkgs;
        }
      } catch (_) {}
    }
    return const [];
  }

  /// Fetches real Bilibili XML danmaku for a video CID, decoding & parsing off the UI thread.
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
        final items = await Isolate.run(() => _parseDanmakuBytesIsolate(bytes));
        if (items.isNotEmpty) {
          return items;
        }
      } catch (_) {}
    }
    return const [];
  }

  /// Fetches Bilibili's official High-Energy Progress Bar (高能进度条 / PBP) density curve.
  /// Returns normalized values in [0.0, 1.0] (up to 120 buckets), or empty list if unavailable.
  static Future<List<double>> fetchHighEnergyCurve({
    required String bvid,
    required int cid,
  }) async {
    if (cid <= 0) return const [];
    try {
      final res = await _client.dio.get<dynamic>(
        'https://bvc.bilivideo.com/pbp/data',
        queryParameters: {
          'cid': cid,
          if (bvid.isNotEmpty) 'bvid': bvid,
        },
        options: Options(
          headers: {'Referer': BiliConstants.referer},
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
      final raw =
          res.data is String ? jsonDecode(res.data as String) : res.data;
      if (raw is! Map) return const [];
      final events = raw['events'];
      if (events is! Map) return const [];
      final rawPoints = events['default'];
      if (rawPoints is! List || rawPoints.length < 4) return const [];

      final vals = <double>[];
      double maxVal = 0;
      for (final e in rawPoints) {
        if (e is num) {
          final v = e.toDouble().clamp(0.0, double.infinity);
          vals.add(v);
          if (v > maxVal) maxVal = v;
        }
      }
      if (vals.length < 4 || maxVal <= 0) return const [];

      // Downsample cleanly to at most 100 buckets for buttery 60fps spline painting
      const targetBuckets = 100;
      if (vals.length <= targetBuckets) {
        return vals.map((v) => (v / maxVal).clamp(0.0, 1.0)).toList();
      }
      final result = <double>[];
      final step = vals.length / targetBuckets;
      for (int i = 0; i < targetBuckets; i++) {
        final start = (i * step).floor();
        final end = ((i + 1) * step).ceil().clamp(start + 1, vals.length);
        double peak = 0;
        for (int j = start; j < end; j++) {
          if (vals[j] > peak) peak = vals[j];
        }
        result.add((peak / maxVal).clamp(0.0, 1.0));
      }
      return result;
    } catch (_) {
      return const [];
    }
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

  static List<CommentItem> _extractPinnedComments(Map<String, dynamic> data) {
    final pinned = <CommentItem>[];
    final seen = <int>{};
    void addRaw(dynamic raw) {
      if (raw is Map) {
        final item = CommentItem.fromJson(
          Map<String, dynamic>.from(raw),
          isPinned: true,
        );
        if (item.rpid > 0 && seen.add(item.rpid)) {
          pinned.add(item);
        }
      }
    }

    if (data['top'] is Map) {
      final top = data['top'] as Map;
      addRaw(top['upper']);
      addRaw(top['admin']);
    }
    if (data['top_replies'] is List) {
      for (final raw in data['top_replies'] as List) {
        addRaw(raw);
      }
    }
    return pinned;
  }

  /// Fetches paginated comments (mode: 3 = hot, 2 = latest), preserving UP pinned comments
  /// on page 1 and avoiding cross-endpoint duplicate fallback on subsequent pages.
  static Future<
    ({
      List<CommentItem> replies,
      int total,
      int nextPage,
      String nextOffset,
      bool isEnd,
    })
  >
  fetchComments({
    required int oid,
    int type = 1,
    int mode = 3,
    int next = 0,
    String offset = '',
  }) async {
    final isFirstPage = next <= 0 && offset.isEmpty;
    final isLoggedIn = await _client.hasLoginCookie();
    if (isLoggedIn && (isFirstPage || offset.isNotEmpty)) {
      try {
        final paginationStr = jsonEncode({'offset': offset});
        final json = await _client.getJson(
          '${BiliConstants.apiBase}/x/v2/reply/wbi/main',
          signWbi: true,
          params: {
            'type': type,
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
        final pinned = isFirstPage
            ? _extractPinnedComments(data)
            : <CommentItem>[];
        final pinnedIds = pinned.map((e) => e.rpid).toSet();
        final rawReplies = data['replies'] as List? ?? const [];
        final normalReplies = rawReplies
            .whereType<Map>()
            .map((e) => CommentItem.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.rpid > 0 && pinnedIds.add(e.rpid))
            .toList();
        final merged = [...pinned, ...normalReplies];
        final total = (cursor['all_count'] as num?)?.toInt() ?? merged.length;
        final nextOffset = pagReply['next_offset']?.toString() ?? '';
        final isEnd =
            cursor['is_end'] == true ||
            nextOffset.isEmpty ||
            nextOffset == offset;
        if (!isFirstPage || merged.length >= 5 || total <= 5 || isEnd) {
          return (
            replies: merged,
            total: total,
            nextPage: next + 1,
            nextOffset: nextOffset,
            isEnd: isEnd,
          );
        }
      } catch (_) {
        if (!isFirstPage) rethrow;
      }
    }

    // Reliable full 20-reply/page endpoint (works cleanly for guests or page-1 fallback)
    final page = next <= 0 ? 1 : next;
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/v2/reply',
      params: {
        'type': type,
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
    final pinned = page == 1 ? _extractPinnedComments(data) : <CommentItem>[];
    final pinnedIds = pinned.map((e) => e.rpid).toSet();
    final rawReplies = data['replies'] as List? ?? const [];
    final normalReplies = rawReplies
        .whereType<Map>()
        .map((e) => CommentItem.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.rpid > 0 && pinnedIds.add(e.rpid))
        .toList();
    final merged = [...pinned, ...normalReplies];
    return (
      replies: merged,
      total: (pageInfo['count'] as num?)?.toInt() ?? merged.length,
      nextPage: page + 1,
      nextOffset: '',
      // A pinned reply can be in both 'top' and a full page of replies.
      isEnd: rawReplies.length < 20,
    );
  }

  /// The detail endpoint accepts a sub-reply as 'root' too. In that case
  /// data.root.root identifies its actual thread, even without a message hint.
  static Future<CommentItem> _fetchReplyDetail({
    required int oid,
    int type = 1,
    required int root,
    required int rpid,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/v2/reply/detail',
      params: {'type': type, 'oid': oid, 'root': root, 'rpid': rpid, 'ps': 3},
    );
    final raw = json['data']?['root'];
    if (raw is Map) {
      final item = CommentItem.fromJson(Map<String, dynamic>.from(raw));
      if (item.rpid == root && item.oid == oid) return item;
    }
    throw const BiliApiException(12002, '评论已删除或暂不可见');
  }

  /// Resolve an exact comment using the server's reply cursor. Never scan
  /// every page or silently substitute a different comment from the thread.
  static Future<CommentItem> fetchCommentThread({
    required int oid,
    int type = 1,
    required int targetRpid,
    int? rootRpid,
  }) async {
    CommentItem? root;
    CommentItem? target;
    if (rootRpid != null && rootRpid > 0 && rootRpid != targetRpid) {
      try {
        root = await _fetchReplyDetail(
          oid: oid,
          type: type,
          root: rootRpid,
          rpid: targetRpid,
        );
        target = root.previewReplies
            .where(
              (r) => r.rpid == targetRpid && r.root == rootRpid && r.oid == oid,
            )
            .firstOrNull;
      } on BiliApiException catch (e) {
        // Some older notifications provide the direct parent as root.
        if (!const {12002, 12057, 12089}.contains(e.code)) rethrow;
      }
    }
    target ??= await _fetchReplyDetail(
      oid: oid,
      type: type,
      root: targetRpid,
      rpid: targetRpid,
    );
    if (target.root <= 0 || target.root == target.rpid) return target;
    if (root == null || root.rpid != target.root) {
      root = await _fetchReplyDetail(
        oid: oid,
        type: type,
        root: target.root,
        rpid: targetRpid,
      );
    }
    CommentItem? parent;
    final parentId = target.parent;
    if (parentId > 0 && parentId != root.rpid && parentId != targetRpid) {
      parent = root.previewReplies.where((r) => r.rpid == parentId).firstOrNull;
      if (parent == null) {
        try {
          parent = await _fetchReplyDetail(
            oid: oid,
            type: type,
            root: parentId,
            rpid: parentId,
          );
        } on Exception {
          // A missing parent must not hide the requested reply.
        }
      }
      if (parent?.root != root.rpid || parent?.oid != oid) parent = null;
    }
    return root.withVisibleReply(target, directParent: parent);
  }

  static Future<List<CommentItem>> fetchSubReplies({
    required int oid,
    int type = 1,
    required int rootRpid,
    int page = 1,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/v2/reply/reply',
      params: {
        'type': type,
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

  static Future<CommentItem?> postComment({
    required int oid,
    int type = 1,
    required String message,
    int? rootRpid,
    int? parentRpid,
  }) async {
    final data = <String, dynamic>{
      'type': type,
      'oid': oid,
      'message': message,
      'plat': 1,
    };
    if (rootRpid != null) data['root'] = rootRpid;
    if (parentRpid != null) data['parent'] = parentRpid;
    final response = await _client.postForm(
      '${BiliConstants.apiBase}/x/v2/reply/add',
      data: data,
    );
    // Some moderation responses acknowledge submission without a public
    // reply. A missing preview must never cause the caller to retry the POST.
    final result = response['data'];
    if (result is! Map) return null;
    final raw = result['reply'];
    if (raw is Map) {
      try {
        final item = CommentItem.fromJson(Map<String, dynamic>.from(raw));
        if (item.rpid > 0 &&
            item.oid == oid &&
            item.root == (rootRpid ?? 0) &&
            item.message.isNotEmpty) {
          return item;
        }
      } catch (_) {
        // Resolve by ID below when a partial response cannot be decoded.
      }
    }
    final id = int.tryParse('${result['rpid'] ?? result['rpid_str']}');
    if (id != null && id > 0) {
      try {
        return await _fetchReplyDetail(
          oid: oid,
          type: type,
          root: id,
          rpid: id,
        );
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static Future<void> likeComment({
    required int oid,
    int type = 1,
    required int rpid,
    required bool like,
  }) async {
    await _client.postForm(
      '${BiliConstants.apiBase}/x/v2/reply/action',
      data: {'type': type, 'oid': oid, 'rpid': rpid, 'action': like ? 1 : 0},
    );
  }

  static Future<void> dislikeComment({
    required int oid,
    int type = 1,
    required int rpid,
    required bool dislike,
  }) async {
    await _client.postForm(
      '${BiliConstants.apiBase}/x/v2/reply/hate',
      data: {'type': type, 'oid': oid, 'rpid': rpid, 'action': dislike ? 1 : 0},
    );
  }

  static Future<void> deleteComment({
    required int oid,
    int type = 1,
    required int rpid,
  }) async {
    await _client.postForm(
      '${BiliConstants.apiBase}/x/v2/reply/del',
      data: {'type': type, 'oid': oid, 'rpid': rpid},
    );
  }

  /// Atomic official Bilibili One-Click Triple endpoint (点赞 + 投2币 + 收藏).
  static Future<({bool like, bool coin, bool fav, int multiply})> tripleLike({
    required String bvid,
  }) async {
    final json = await _client.postForm(
      '${BiliConstants.apiBase}/x/web-interface/archive/like/triple',
      data: {'bvid': bvid},
    );
    final data = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : const <String, dynamic>{};
    return (
      like: data['like'] == true,
      coin: data['coin'] == true,
      fav: data['fav'] == true,
      multiply: (data['multiply'] as num?)?.toInt() ??
          (data['coin'] == true ? 2 : 0),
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

/// Top-level isolate worker for decompressing and parsing Bilibili XML danmaku off the UI thread.
List<DanmakuItem> _parseDanmakuBytesIsolate(List<int> bytes) {
  String xmlText;
  if (bytes.length > 5 && bytes[0] == 0x3C) {
    xmlText = utf8.decode(bytes, allowMalformed: true);
  } else {
    String? decoded;
    try {
      decoded = utf8.decode(ZLibCodec(raw: true).decode(bytes), allowMalformed: true);
    } catch (_) {}
    if (decoded == null) {
      try {
        decoded = utf8.decode(zlib.decode(bytes), allowMalformed: true);
      } catch (_) {}
    }
    if (decoded == null) {
      try {
        decoded = utf8.decode(gzip.decode(bytes), allowMalformed: true);
      } catch (_) {}
    }
    xmlText = decoded ?? utf8.decode(bytes, allowMalformed: true);
  }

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
    final ctime = parts.length > 4 ? (int.tryParse(parts[4]) ?? 0) : 0;
    final pool = parts.length > 5 ? (int.tryParse(parts[5]) ?? 0) : 0;
    final midHash = parts.length > 6 ? parts[6] : '';
    final dmid = parts.length > 7 ? (int.tryParse(parts[7]) ?? 0) : 0;
    final weight = parts.length > 8 ? (int.tryParse(parts[8]) ?? 5) : 5;
    items.add(
      DanmakuItem(
        timeSec: timeSec,
        mode: mode,
        fontSize: fontSize,
        color: 0xFF000000 | (colorVal & 0xFFFFFF),
        text: text,
        weight: weight,
        dmid: dmid,
        ctime: ctime,
        pool: pool,
        midHash: midHash,
      ),
    );
  }

  items.sort((a, b) => a.timeSec.compareTo(b.timeSec));
  return items;
}

/// Top-level pure-Dart Protobuf decoder for official Bilibili `DmSegMobileReply`
/// (`bilibili.community.service.dm.v1`) running off the UI thread.
List<DanmakuItem> _parseDanmakuProtoSegmentsIsolate(List<List<int>> segments) {
  final items = <DanmakuItem>[];
  final seenIds = <int>{};

  for (final raw in segments) {
    final buf = raw is Uint8List ? raw : Uint8List.fromList(raw);
    final reader = _ProtoReader(buf);
    while (!reader.isEnd) {
      final tag = reader.readVarint();
      if (tag <= 0) break;
      final fieldNum = tag >> 3;
      final wireType = tag & 7;
      if (fieldNum == 1 && wireType == 2) {
        final len = reader.readVarint();
        final elemBytes = reader.readBytes(len);
        if (elemBytes != null) {
          final item = _parseDanmakuElem(elemBytes);
          if (item != null && (item.dmid == 0 || seenIds.add(item.dmid))) {
            items.add(item);
          }
        }
      } else {
        if (!reader.skipField(wireType)) break;
      }
    }
  }

  items.sort((a, b) => a.timeSec.compareTo(b.timeSec));
  return items;
}

DanmakuItem? _parseDanmakuElem(Uint8List bytes) {
  final r = _ProtoReader(bytes);
  int dmid = 0;
  int progressMs = 0;
  int mode = 1;
  int fontSize = 25;
  int colorVal = 0xFFFFFF;
  String midHash = '';
  String content = '';
  int ctime = 0;
  int weight = 5;
  int pool = 0;

  while (!r.isEnd) {
    final tag = r.readVarint();
    if (tag <= 0) break;
    final fieldNum = tag >> 3;
    final wireType = tag & 7;
    switch (fieldNum) {
      case 1 when wireType == 0:
        dmid = r.readVarint();
      case 2 when wireType == 0:
        progressMs = r.readVarint();
      case 3 when wireType == 0:
        mode = r.readVarint();
      case 4 when wireType == 0:
        fontSize = r.readVarint();
      case 5 when wireType == 0:
        colorVal = r.readVarint();
      case 6 when wireType == 2:
        final b = r.readBytes(r.readVarint());
        if (b != null) midHash = utf8.decode(b, allowMalformed: true);
      case 7 when wireType == 2:
        final b = r.readBytes(r.readVarint());
        if (b != null) content = utf8.decode(b, allowMalformed: true).trim();
      case 8 when wireType == 0:
        ctime = r.readVarint();
      case 9 when wireType == 0:
        weight = r.readVarint().clamp(0, 10);
      case 11 when wireType == 0:
        pool = r.readVarint();
      default:
        if (!r.skipField(wireType)) return null;
    }
  }

  if (content.isEmpty) return null;
  return DanmakuItem(
    timeSec: progressMs / 1000.0,
    mode: mode <= 0 ? 1 : mode,
    fontSize: fontSize <= 0 ? 25.0 : fontSize.toDouble(),
    color: 0xFF000000 | (colorVal & 0xFFFFFF),
    text: content,
    weight: weight,
    dmid: dmid,
    ctime: ctime,
    pool: pool,
    midHash: midHash,
  );
}

class _ProtoReader {
  final Uint8List _buf;
  int _pos = 0;
  bool _hasError = false;

  _ProtoReader(this._buf);

  bool get isEnd => _hasError || _pos >= _buf.length;

  int readVarint() {
    int result = 0;
    int shift = 0;
    while (_pos < _buf.length) {
      final b = _buf[_pos++];
      result |= (b & 0x7F) << shift;
      if ((b & 0x80) == 0) return result;
      shift += 7;
      if (shift > 63) {
        _hasError = true;
        return -1;
      }
    }
    _hasError = true;
    return -1;
  }

  Uint8List? readBytes(int length) {
    if (_hasError || length < 0 || _pos + length > _buf.length) {
      _hasError = true;
      _pos = _buf.length;
      return null;
    }
    final slice = Uint8List.sublistView(_buf, _pos, _pos + length);
    _pos += length;
    return slice;
  }

  bool skipField(int wireType) {
    switch (wireType) {
      case 0:
        readVarint();
        return !_hasError;
      case 1:
        if (_pos + 8 > _buf.length) {
          _hasError = true;
          return false;
        }
        _pos += 8;
        return true;
      case 2:
        final len = readVarint();
        if (_hasError || len < 0 || _pos + len > _buf.length) {
          _hasError = true;
          return false;
        }
        _pos += len;
        return true;
      case 5:
        if (_pos + 4 > _buf.length) {
          _hasError = true;
          return false;
        }
        _pos += 4;
        return true;
      default:
        _hasError = true;
        return false;
    }
  }
}
