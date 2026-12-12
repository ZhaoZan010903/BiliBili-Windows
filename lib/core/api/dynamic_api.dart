import '../constants/bili_constants.dart';
import '../../models/dynamic_models.dart';
import 'bili_http_client.dart';

class DynamicApi {
  DynamicApi._();
  static final BiliHttpClient _client = BiliHttpClient.instance;
  static const _headers = {
    'Referer': 'https://t.bilibili.com/',
    'Origin': 'https://t.bilibili.com',
  };

  /// This action takes the post's own ID, not its comment oid or video aid.
  static Future<void> setLike({
    required String dynamicId,
    required int userMid,
    required bool liked,
  }) async {
    if ((int.tryParse(dynamicId) ?? 0) <= 0) {
      throw const BiliApiException(-400, '动态编号无效');
    }
    final csrf = await _client.getCsrf();
    if (userMid <= 0 || csrf == null || csrf.isEmpty) {
      throw const BiliApiException(-101, '请先登录哔哩哔哩账号');
    }
    final result = await _client.postForm(
      'https://api.vc.bilibili.com/dynamic_like/v1/dynamic_like/thumb',
      includeCsrf: false,
      headers: _headers,
      data: {
        'uid': userMid,
        'dynamic_id': dynamicId,
        'up': liked ? 1 : 2,
        'csrf': csrf,
        'csrf_token': csrf,
      },
    );
    if (result['code'] != 0) {
      throw const BiliApiException(-1, '未能确认点赞结果，请刷新动态');
    }
  }

  /// Fetches dynamic feed (type: 'all', 'video', 'article'). Requires login.
  static Future<({List<DynamicItem> items, String offset, bool hasMore})>
  fetchDynamicFeed({
    String type = 'all',
    String offset = '',
  }) async {
    final params = <String, dynamic>{
      'timezone_offset': -480,
      'type': type,
      'features': 'itemOpusStyle,listOnlyfans,opusBigCover',
    };
    if (offset.isNotEmpty) {
      params['offset'] = offset;
    }

    final json = await _client.getJson(
      '${BiliConstants.apiBase}/x/polymer/web-dynamic/v1/feed/all',
      headers: _headers,
      params: params,
    );
    final data = Map<String, dynamic>.from(json['data'] as Map);
    final rawItems = data['items'] as List? ?? const [];
    final items = rawItems
        .whereType<Map>()
        .map((e) => DynamicItem.fromJson(Map<String, dynamic>.from(e)))
        .where((d) => d.idStr.isNotEmpty)
        .toList();

    return (
      items: items,
      offset: data['offset']?.toString() ?? '',
      hasMore: data['has_more'] == true,
    );
  }
}
