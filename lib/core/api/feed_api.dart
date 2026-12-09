import '../constants/bili_constants.dart';
import '../../models/video_models.dart';
import 'bili_http_client.dart';

class FeedApi {
  FeedApi._();
  static final BiliHttpClient _client = BiliHttpClient.instance;

  /// Home personalized / top recommendations (mirrors Android Bilibili Home Recommend).
  static Future<List<VideoItem>> fetchRecommend({
    int freshIdx = 1,
    int pageSize = 20,
  }) async {
    try {
      final json = await _client.getJson(
        '${BiliConstants.apiBase}/x/web-interface/wbi/index/top/feed/rcmd',
        signWbi: true,
        params: {
          'ps': pageSize,
          'fresh_type': 3,
          'fresh_idx': freshIdx,
          'fresh_idx_1h': freshIdx,
          'brush': freshIdx,
          'version': 1,
          'homepage_ver': 1,
        },
      );
      final data = json['data'];
      if (data is Map && data['item'] is List) {
        return (data['item'] as List)
            .whereType<Map>()
            .map((e) => VideoItem.fromRcmdJson(Map<String, dynamic>.from(e)))
            .where((v) => v.bvid.isNotEmpty)
            .toList();
      }
    } catch (_) {
      // Fallback to popular feed if WBI feed temporarily fails for anonymous users
      return fetchPopular(page: freshIdx, pageSize: pageSize);
    }
    return const [];
  }

  /// Popular videos feed.
  static Future<List<VideoItem>> fetchPopular({
    int page = 1,
    int pageSize = 20,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/popular',
      params: {'pn': page, 'ps': pageSize},
    );
    final data = json['data'];
    if (data is Map && data['list'] is List) {
      return (data['list'] as List)
          .whereType<Map>()
          .map((e) => VideoItem.fromRcmdJson(Map<String, dynamic>.from(e)))
          .where((v) => v.bvid.isNotEmpty)
          .toList();
    }
    return const [];
  }

  /// Weekly must-watch latest episode.
  static Future<({String label, List<VideoItem> list})> fetchWeeklyLatest() async {
    final seriesJson = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/popular/series/list',
    );
    final seriesList = (seriesJson['data']?['list'] as List?) ?? const [];
    if (seriesList.isEmpty) {
      return (label: '每周必看', list: const <VideoItem>[]);
    }
    final latest = Map<String, dynamic>.from(seriesList.first as Map);
    final number = (latest['number'] as num?)?.toInt() ?? 1;
    final label = latest['name']?.toString() ?? '第$number期';

    final oneJson = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/popular/series/one',
      params: {'number': number},
    );
    final items = (oneJson['data']?['list'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => VideoItem.fromRcmdJson(Map<String, dynamic>.from(e)))
        .where((v) => v.bvid.isNotEmpty)
        .toList();
    return (label: label, list: items);
  }

  ///入站必刷 (Precious classics).
  static Future<List<VideoItem>> fetchPrecious() async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/popular/precious',
      params: {'page_size': 50, 'page': 1},
    );
    final list = (json['data']?['list'] as List?) ?? const [];
    return list
        .whereType<Map>()
        .map((e) => VideoItem.fromRcmdJson(Map<String, dynamic>.from(e)))
        .where((v) => v.bvid.isNotEmpty)
        .toList();
  }

  /// Official Ranking v2 by partition rid (with automatic guest fallback).
  static Future<List<VideoItem>> fetchRanking({int rid = 0}) async {
    try {
      final json = await _client.getJson(
        '${BiliConstants.apiBase}/x/web-interface/ranking/v2',
        signWbi: true,
        params: {'rid': rid, 'type': 'all'},
      );
      final list = (json['data']?['list'] as List?) ?? const [];
      if (list.isNotEmpty) {
        return list
            .whereType<Map>()
            .map((e) => VideoItem.fromRcmdJson(Map<String, dynamic>.from(e)))
            .where((v) => v.bvid.isNotEmpty)
            .toList();
      }
    } catch (_) {}

    if (rid > 0) {
      return fetchRegionHot(rid: rid);
    }
    return fetchPopular(page: 1, pageSize: 50);
  }

  /// Partition / Region latest feed via official `/x/web-interface/newlist`.
  static Future<List<VideoItem>> fetchRegionFeed({
    required int rid,
    int page = 1,
    int pageSize = 20,
  }) async {
    if (rid == 0) {
      return fetchPopular(page: page, pageSize: pageSize);
    }
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/newlist',
      params: {'rid': rid, 'pn': page, 'ps': pageSize},
    );
    final list = (json['data']?['archives'] as List?) ?? const [];
    return list
        .whereType<Map>()
        .map((e) => VideoItem.fromRcmdJson(Map<String, dynamic>.from(e)))
        .where((v) => v.bvid.isNotEmpty)
        .toList();
  }

  /// Partition / Region 3-day hot ranking via `/x/web-interface/ranking/region`.
  static Future<List<VideoItem>> fetchRegionHot({required int rid}) async {
    if (rid == 0) return fetchRanking(rid: 0);
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/ranking/region',
      params: {'rid': rid, 'day': 3},
    );
    final list = (json['data'] as List?) ?? const [];
    return list.whereType<Map>().map((e) {
      final m = Map<String, dynamic>.from(e);
      return VideoItem(
        aid: int.tryParse(m['aid']?.toString() ?? '0') ?? 0,
        bvid: m['bvid']?.toString() ?? '',
        title: m['title']?.toString() ?? '',
        cover: m['pic']?.toString() ?? '',
        ownerName: m['author']?.toString() ?? '',
        ownerMid: (m['mid'] as num?)?.toInt() ?? 0,
        duration: (m['duration'] is int)
            ? (m['duration'] as int)
            : 0,
        viewCount: (m['play'] as num?)?.toInt() ?? 0,
        danmakuCount: (m['video_review'] as num?)?.toInt() ?? 0,
        tname: m['typename']?.toString() ?? '',
      );
    }).where((v) => v.bvid.isNotEmpty).toList();
  }

  /// Live rooms by area.
  static Future<List<LiveRoomItem>> fetchLiveRooms({
    int parentAreaId = 0,
    int page = 1,
    int pageSize = 24,
  }) async {
    const liveHeaders = {
      'Referer': 'https://live.bilibili.com/',
      'Origin': 'https://live.bilibili.com',
    };
    try {
      final json = await _client.getJson(
        '${BiliConstants.liveApiBase}/xlive/web-interface/v1/second/getList',
        signWbi: true,
        headers: liveHeaders,
        params: {
          'platform': 'web',
          'parent_area_id': parentAreaId,
          'area_id': 0,
          'page': page,
          'page_size': pageSize,
        },
      );
      final list = (json['data']?['list'] as List?) ?? const [];
      if (list.isNotEmpty) {
        return list
            .whereType<Map>()
            .map((e) => LiveRoomItem.fromJson(Map<String, dynamic>.from(e)))
            .where((r) => r.roomId > 0)
            .toList();
      }
    } catch (_) {}

    final fallback = await _client.getJson(
      '${BiliConstants.liveApiBase}/room/v3/area/getRoomList',
      headers: liveHeaders,
      params: {
        'platform': 'web',
        'parent_area_id': parentAreaId,
        'area_id': 0,
        'sort_type': 'online',
        'page': page,
        'page_size': pageSize,
      },
    );
    final list = (fallback['data']?['list'] as List?) ?? const [];
    return list
        .whereType<Map>()
        .map((e) => LiveRoomItem.fromJson(Map<String, dynamic>.from(e)))
        .where((r) => r.roomId > 0)
        .toList();
  }

  /// Bangumi / Guochuang / Movie / Documentary index.
  static Future<List<BangumiItem>> fetchPgcIndex({
    required int seasonType,
    int page = 1,
    int pageSize = 24,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/pgc/season/index/result',
      params: {
        'season_type': seasonType,
        'type': 1,
        'order': 2,
        'sort': 0,
        'page': page,
        'pagesize': pageSize,
        'st': seasonType,
      },
    );
    final list = (json['data']?['list'] as List?) ?? const [];
    return list
        .whereType<Map>()
        .map((e) => BangumiItem.fromIndexJson(Map<String, dynamic>.from(e)))
        .where((b) => b.seasonId > 0)
        .toList();
  }
}
