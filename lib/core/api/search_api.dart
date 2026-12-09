import 'dart:convert';
import '../constants/bili_constants.dart';
import '../../models/user_models.dart';
import '../../models/video_models.dart';
import '../utils/format_utils.dart';
import 'bili_http_client.dart';

class SearchApi {
  SearchApi._();
  static final BiliHttpClient _client = BiliHttpClient.instance;

  static dynamic _decodeIfString(dynamic raw) {
    if (raw is String) {
      try {
        return jsonDecode(raw);
      } catch (_) {
        return null;
      }
    }
    return raw;
  }

  static Future<List<HotSearchWord>> fetchHotWords() async {
    try {
      final json = await _client.getJson(
        '${BiliConstants.apiBase}/x/web-interface/wbi/search/square',
        signWbi: true,
        params: {'limit': 15},
      );
      final list = json['data']?['trending']?['list'];
      if (list is List && list.isNotEmpty) {
        return list.whereType<Map>().map((e) {
          final m = Map<String, dynamic>.from(e);
          return HotSearchWord(
            keyword: m['keyword']?.toString() ?? '',
            showName: m['show_name']?.toString() ?? m['keyword']?.toString() ?? '',
            iconUrl: FormatUtils.normalizeUrl(m['icon']?.toString()),
          );
        }).where((w) => w.keyword.isNotEmpty).toList();
      }
    } catch (_) {}

    try {
      final res = await _client.dio.get(
        '${BiliConstants.searchApiBase}/main/hotword',
      );
      final data = _decodeIfString(res.data);
      if (data is Map && data['list'] is List) {
        return (data['list'] as List).whereType<Map>().map((e) {
          final m = Map<String, dynamic>.from(e);
          return HotSearchWord(
            keyword: m['keyword']?.toString() ?? '',
            showName: m['show_name']?.toString() ?? m['keyword']?.toString() ?? '',
            iconUrl: FormatUtils.normalizeUrl(m['icon']?.toString()),
          );
        }).where((w) => w.keyword.isNotEmpty).toList();
      }
    } catch (_) {}
    return const [];
  }

  static Future<List<String>> fetchSuggestions(String term) async {
    if (term.trim().isEmpty) return const [];
    try {
      final res = await _client.dio.get(
        '${BiliConstants.searchApiBase}/main/suggest',
        queryParameters: {'term': term, 'main_ver': 'v1'},
      );
      final data = _decodeIfString(res.data);
      if (data is Map && data['result'] is Map && data['result']['tag'] is List) {
        return (data['result']['tag'] as List)
            .whereType<Map>()
            .map((e) => e['value']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  static Future<List<VideoItem>> searchVideos({
    required String keyword,
    String order = 'totalrank',
    int duration = 0,
    int page = 1,
    int pageSize = 24,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/wbi/search/type',
      signWbi: true,
      params: {
        'search_type': 'video',
        'keyword': keyword,
        'order': order,
        'duration': duration,
        'page': page,
        'page_size': pageSize,
      },
    );
    final result = json['data']?['result'];
    if (result is List) {
      return result
          .whereType<Map>()
          .map((e) => VideoItem.fromSearchJson(Map<String, dynamic>.from(e)))
          .where((v) => v.bvid.isNotEmpty)
          .toList();
    }
    return const [];
  }

  static Future<List<BangumiItem>> searchPgc({
    required String keyword,
    required String searchType, // media_bangumi or media_ft
    int page = 1,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/wbi/search/type',
      signWbi: true,
      params: {
        'search_type': searchType,
        'keyword': keyword,
        'page': page,
      },
    );
    final result = json['data']?['result'];
    if (result is List) {
      return result.whereType<Map>().map((e) {
        final m = Map<String, dynamic>.from(e);
        final mediaScore = m['media_score'] is Map
            ? Map<String, dynamic>.from(m['media_score'])
            : const <String, dynamic>{};
        return BangumiItem(
          seasonId: (m['season_id'] as num?)?.toInt() ?? 0,
          mediaId: (m['media_id'] as num?)?.toInt() ?? 0,
          title: FormatUtils.stripHtmlTags(m['title']?.toString() ?? ''),
          cover: FormatUtils.normalizeUrl(m['cover']?.toString()),
          badge: m['season_type_name']?.toString() ?? '',
          indexShow: m['index_show']?.toString() ?? '',
          score: mediaScore['score']?.toString() ?? '',
          desc: FormatUtils.stripHtmlTags(m['desc']?.toString() ?? ''),
          seasonTypeName: m['season_type_name']?.toString() ?? '',
        );
      }).where((b) => b.seasonId > 0).toList();
    }
    return const [];
  }

  static Future<List<BiliRelationUser>> searchUsers({
    required String keyword,
    int page = 1,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/wbi/search/type',
      signWbi: true,
      params: {
        'search_type': 'bili_user',
        'keyword': keyword,
        'page': page,
      },
    );
    final result = json['data']?['result'];
    if (result is List) {
      return result.whereType<Map>().map((e) {
        final m = Map<String, dynamic>.from(e);
        return BiliRelationUser(
          mid: (m['mid'] as num?)?.toInt() ?? 0,
          uname: m['uname']?.toString() ?? '',
          face: FormatUtils.normalizeUrl(m['upic']?.toString()),
          sign: m['usign']?.toString() ?? '',
          fans: (m['fans'] as num?)?.toInt() ?? 0,
          videos: (m['videos'] as num?)?.toInt() ?? 0,
        );
      }).where((u) => u.mid > 0).toList();
    }
    return const [];
  }

  static Future<List<LiveRoomItem>> searchLive({
    required String keyword,
    int page = 1,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/wbi/search/type',
      signWbi: true,
      params: {
        'search_type': 'live_room',
        'keyword': keyword,
        'page': page,
      },
    );
    final result = json['data']?['result'];
    if (result is List) {
      return result
          .whereType<Map>()
          .map((e) => LiveRoomItem.fromJson(Map<String, dynamic>.from(e)))
          .where((r) => r.roomId > 0)
          .toList();
    }
    return const [];
  }
}
