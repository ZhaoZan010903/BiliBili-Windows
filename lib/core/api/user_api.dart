import '../constants/bili_constants.dart';
import '../../models/user_models.dart';
import '../../models/video_models.dart';
import '../utils/format_utils.dart';
import 'bili_http_client.dart';

class UserApi {
  UserApi._();
  static final BiliHttpClient _client = BiliHttpClient.instance;

  /// Watch history with cursor pagination.
  static Future<({List<VideoItem> items, int max, int viewAt, bool hasMore})>
      fetchHistory({int max = 0, int viewAt = 0}) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/history/cursor',
      params: {
        'max': max,
        'view_at': viewAt,
        'business': 'archive',
        'ps': 24,
      },
    );
    final rawData = json['data'];
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : const <String, dynamic>{};
    final cursor = data['cursor'] is Map
        ? Map<String, dynamic>.from(data['cursor'])
        : const <String, dynamic>{};
    final rawList = data['list'] as List? ?? const [];
    final list = rawList
        .whereType<Map>()
        .map((e) => VideoItem.fromHistoryJson(Map<String, dynamic>.from(e)))
        .where((v) => v.bvid.isNotEmpty)
        .toList();
    final nextMax = FormatUtils.asInt(cursor['max']);
    final nextViewAt = FormatUtils.asInt(cursor['view_at']);

    return (
      items: list,
      max: nextMax,
      viewAt: nextViewAt,
      hasMore: rawList.length >= 20 && nextMax > 0,
    );
  }

  /// Watch Later list.
  static Future<List<VideoItem>> fetchWatchLater() async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/v2/history/toview/web',
    );
    final list = json['data']?['list'] as List? ?? const [];
    return list
        .whereType<Map>()
        .map((e) => VideoItem.fromRcmdJson(Map<String, dynamic>.from(e)))
        .where((v) => v.bvid.isNotEmpty)
        .toList();
  }

  static Future<void> removeWatchLater(int aid) async {
    await _client.postForm(
      '${BiliConstants.apiBase}/x/v2/history/toview/del',
      data: {'aid': aid},
    );
  }

  /// User's created favorite folders.
  static Future<List<FavFolder>> fetchFavFolders(int mid) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/v3/fav/folder/created/list-all',
      params: {'up_mid': mid},
    );
    final list = json['data']?['list'] as List? ?? const [];
    return list
        .whereType<Map>()
        .map((e) => FavFolder.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Videos inside a specific favorite folder.
  static Future<({List<VideoItem> items, bool hasMore})> fetchFavFolderItems({
    required int mediaId,
    int page = 1,
    int pageSize = 20,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/v3/fav/resource/list',
      params: {
        'media_id': mediaId,
        'pn': page,
        'ps': pageSize,
        'platform': 'web',
      },
    );
    final rawData = json['data'];
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : const <String, dynamic>{};
    final medias = (data['medias'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => VideoItem.fromFavMediaJson(Map<String, dynamic>.from(e)))
        .where((v) => v.bvid.isNotEmpty)
        .toList();
    return (items: medias, hasMore: data['has_more'] == true);
  }

  /// User's followings list.
  static Future<List<BiliRelationUser>> fetchFollowings({
    required int mid,
    int page = 1,
    int pageSize = 30,
  }) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/relation/followings',
      params: {
        'vmid': mid,
        'pn': page,
        'ps': pageSize,
        'order': 'desc',
      },
    );
    final list = json['data']?['list'] as List? ?? const [];
    return list.whereType<Map>().map((e) {
      final m = Map<String, dynamic>.from(e);
      return BiliRelationUser(
        mid: (m['mid'] as num?)?.toInt() ?? 0,
        uname: m['uname']?.toString() ?? '',
        face: FormatUtils.normalizeUrl(m['face']?.toString()),
        sign: m['sign']?.toString() ?? '',
        isFollowed: true,
      );
    }).where((u) => u.mid > 0).toList();
  }

  /// UP user's space profile info via reliable public `/x/web-interface/card?photo=true`.
  static Future<UpSpaceInfo> fetchUpSpaceInfo(int mid) async {
    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/web-interface/card',
      headers: {'Referer': 'https://space.bilibili.com/$mid'},
      params: {'mid': mid, 'photo': true},
    );
    final rawData = json['data'];
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : const <String, dynamic>{};
    final card = data['card'] is Map
        ? Map<String, dynamic>.from(data['card'])
        : const <String, dynamic>{};
    final levelInfo = card['level_info'] is Map
        ? Map<String, dynamic>.from(card['level_info'])
        : const <String, dynamic>{};
    final vip = card['vip'] is Map
        ? Map<String, dynamic>.from(card['vip'])
        : const <String, dynamic>{};
    final vipLabel = vip['label'] is Map
        ? Map<String, dynamic>.from(vip['label'])
        : const <String, dynamic>{};
    final space = data['space'] is Map
        ? Map<String, dynamic>.from(data['space'])
        : const <String, dynamic>{};

    return UpSpaceInfo(
      mid: mid,
      name: card['name']?.toString() ?? '',
      face: FormatUtils.normalizeUrl(card['face']?.toString()),
      sign: card['sign']?.toString() ?? '',
      level: (levelInfo['current_level'] as num?)?.toInt() ?? 0,
      topPhoto: FormatUtils.normalizeUrl(
        FormatUtils.firstNonEmpty([space['l_img'], space['s_img']]),
      ),
      isFollowed: data['following'] == true,
      following: (card['friend'] as num?)?.toInt() ?? 0,
      follower: (data['follower'] as num?)?.toInt() ??
          (card['fans'] as num?)?.toInt() ??
          0,
      isVip: ((vip['status'] as num?)?.toInt() ?? 0) == 1 ||
          ((vip['vipStatus'] as num?)?.toInt() ?? 0) == 1,
      vipLabel: vipLabel['text']?.toString() ?? '',
    );
  }

  /// UP user's uploaded videos via reliable `/x/series/recArchivesByKeywords`
  /// (avoids HTTP 412/risk rejections on space/wbi/arc/search while supporting pagination & sorting).
  static Future<({List<VideoItem> items, int total})> fetchUpVideos({
    required int mid,
    int page = 1,
    int pageSize = 24,
    String order = 'pubdate',
    String ownerName = '',
  }) async {
    final spaceHeaders = {
      'Referer': 'https://space.bilibili.com/$mid/video',
    };
    try {
      final json = await _client.getJson(
        '${BiliConstants.apiBase}/x/series/recArchivesByKeywords',
        headers: spaceHeaders,
        params: {
          'mid': mid,
          'keywords': '',
          'pn': page,
          'ps': pageSize,
          'orderby': order == 'click' ? 'views' : 'pubdate',
        },
      );
      final rawData = json['data'];
      final data = rawData is Map
          ? Map<String, dynamic>.from(rawData)
          : const <String, dynamic>{};
      final archives = (data['archives'] as List? ?? const []);
      final items = archives.whereType<Map>().map((raw) {
        final m = Map<String, dynamic>.from(raw);
        final stat = m['stat'] is Map
            ? Map<String, dynamic>.from(m['stat'])
            : const <String, dynamic>{};
        return VideoItem(
          aid: (m['aid'] as num?)?.toInt() ?? 0,
          bvid: m['bvid']?.toString() ?? '',
          title: m['title']?.toString() ?? '',
          cover: FormatUtils.normalizeUrl(m['pic']?.toString()),
          ownerName: ownerName,
          ownerMid: mid,
          duration: (m['duration'] as num?)?.toInt() ?? 0,
          viewCount: (stat['view'] as num?)?.toInt() ?? 0,
          pubdate: (m['pubdate'] as num?)?.toInt() ?? 0,
        );
      }).where((v) => v.bvid.isNotEmpty).toList();
      final total = (data['page']?['total'] as num?)?.toInt() ?? items.length;
      if (items.isNotEmpty || page > 1) return (items: items, total: total);
    } catch (_) {}

    try {
      final json = await _client.getJson(
        '${BiliConstants.apiBase}/x/space/wbi/arc/search',
        signWbi: true,
        headers: spaceHeaders,
        params: {
          'mid': mid,
          'pn': page,
          'ps': pageSize,
          'order': order,
        },
      );
      final rawData = json['data'];
      final data = rawData is Map
          ? Map<String, dynamic>.from(rawData)
          : const <String, dynamic>{};
      final vlist = (data['list']?['vlist'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => VideoItem.fromSpaceArcJson(Map<String, dynamic>.from(e)))
          .where((v) => v.bvid.isNotEmpty)
          .toList();
      final total = (data['page']?['count'] as num?)?.toInt() ?? vlist.length;
      if (vlist.isNotEmpty || page > 1) return (items: vlist, total: total);
    } catch (_) {}

    if (page > 1) {
      return (items: const <VideoItem>[], total: 0);
    }

    // 3rd fallback: official public polymer seasons_series endpoint
    final ssJson = await _client.getJson(
      '${BiliConstants.apiBase}/x/polymer/web-space/home/seasons_series',
      headers: spaceHeaders,
      params: {'mid': mid, 'page_num': page, 'page_size': 20},
    );
    final lists = ssJson['data']?['items_lists'];
    final collected = <VideoItem>[];
    if (lists is Map) {
      for (final key in ['seasons_list', 'series_list']) {
        final groups = lists[key] as List? ?? const [];
        for (final g in groups) {
          if (g is Map && g['archives'] is List) {
            for (final raw in g['archives'] as List) {
              if (raw is Map) {
                final m = Map<String, dynamic>.from(raw);
                final stat = m['stat'] is Map
                    ? Map<String, dynamic>.from(m['stat'])
                    : const <String, dynamic>{};
                final bvid = m['bvid']?.toString() ?? '';
                if (bvid.isEmpty) continue;
                collected.add(
                  VideoItem(
                    aid: (m['aid'] as num?)?.toInt() ?? 0,
                    bvid: bvid,
                    title: m['title']?.toString() ?? '',
                    cover: FormatUtils.normalizeUrl(m['pic']?.toString()),
                    ownerName: ownerName,
                    ownerMid: mid,
                    duration: (m['duration'] as num?)?.toInt() ?? 0,
                    viewCount: (stat['view'] as num?)?.toInt() ?? 0,
                    pubdate: (m['pubdate'] as num?)?.toInt() ?? 0,
                  ),
                );
              }
            }
          }
        }
      }
    }
    return (items: collected, total: collected.length);
  }
}
