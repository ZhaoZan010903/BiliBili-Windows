import 'dart:math' as math;

import '../core/utils/format_utils.dart';

class DynamicVideoAttachment {
  final String bvid;
  final int aid;
  final String title;
  final String cover;
  final String durationText;
  final String playText;
  final String danmakuText;

  const DynamicVideoAttachment({
    required this.bvid,
    required this.aid,
    required this.title,
    required this.cover,
    this.durationText = '',
    this.playText = '',
    this.danmakuText = '',
  });
}

class DynamicItem {
  final String idStr;
  final String type;
  final int authorMid;
  final String authorName;
  final String authorFace;
  final String pubTime;
  final String pubAction;
  final String text;
  final List<String> images;
  final DynamicVideoAttachment? video;
  final DynamicItem? origin;
  final int likeCount;
  final int commentCount;
  final int commentId;
  final int commentType;
  final bool commentDisabled;
  final bool liked;
  final bool likeDisabled;
  final int forwardCount;

  bool get canComment => !commentDisabled && commentId > 0 && commentType > 0;

  const DynamicItem({
    required this.idStr,
    required this.type,
    required this.authorMid,
    required this.authorName,
    required this.authorFace,
    required this.pubTime,
    this.pubAction = '',
    this.text = '',
    this.images = const [],
    this.video,
    this.origin,
    this.likeCount = 0,
    this.commentCount = 0,
    this.commentId = 0,
    this.commentType = 0,
    this.commentDisabled = false,
    this.liked = false,
    this.likeDisabled = false,
    this.forwardCount = 0,
  });

  DynamicItem withFeedback({bool? liked, int? comments}) {
    final delta = liked == null || liked == this.liked ? 0 : (liked ? 1 : -1);
    return DynamicItem(
      idStr: idStr,
      type: type,
      authorMid: authorMid,
      authorName: authorName,
      authorFace: authorFace,
      pubTime: pubTime,
      pubAction: pubAction,
      text: text,
      images: images,
      video: video,
      origin: origin,
      likeCount: math.max(0, likeCount + delta),
      commentCount: comments ?? commentCount,
      forwardCount: forwardCount,
      commentType: commentType,
      commentId: commentId,
      commentDisabled: commentDisabled,
      liked: liked ?? this.liked,
      likeDisabled: likeDisabled,
    );
  }

  factory DynamicItem.fromJson(Map<String, dynamic> json) {
    final modules = json['modules'] is Map
        ? Map<String, dynamic>.from(json['modules'])
        : const <String, dynamic>{};
    final author = modules['module_author'] is Map
        ? Map<String, dynamic>.from(modules['module_author'])
        : const <String, dynamic>{};
    final dynamicMod = modules['module_dynamic'] is Map
        ? Map<String, dynamic>.from(modules['module_dynamic'])
        : const <String, dynamic>{};
    final statMod = modules['module_stat'] is Map
        ? Map<String, dynamic>.from(modules['module_stat'])
        : const <String, dynamic>{};
    final basic = json['basic'] is Map
        ? Map<String, dynamic>.from(json['basic'])
        : const <String, dynamic>{};

    String text = '';
    if (dynamicMod['desc'] is Map) {
      text = dynamicMod['desc']['text']?.toString() ?? '';
    }

    final images = <String>[];
    DynamicVideoAttachment? video;

    final major = dynamicMod['major'] is Map
        ? Map<String, dynamic>.from(dynamicMod['major'])
        : null;
    if (major != null) {
      final majorType = major['type']?.toString() ?? '';
      if (majorType == 'MAJOR_TYPE_ARCHIVE' && major['archive'] is Map) {
        final arc = Map<String, dynamic>.from(major['archive']);
        final arcStat = arc['stat'] is Map
            ? Map<String, dynamic>.from(arc['stat'])
            : const <String, dynamic>{};
        video = DynamicVideoAttachment(
          bvid: arc['bvid']?.toString() ?? '',
          aid: int.tryParse(arc['aid']?.toString() ?? '0') ?? 0,
          title: arc['title']?.toString() ?? '',
          cover: FormatUtils.normalizeUrl(arc['cover']?.toString()),
          durationText: arc['duration_text']?.toString() ?? '',
          playText: arcStat['play']?.toString() ?? '',
          danmakuText: arcStat['danmaku']?.toString() ?? '',
        );
      } else if (majorType == 'MAJOR_TYPE_DRAW' && major['draw'] is Map) {
        final items = major['draw']['items'] as List? ?? const [];
        for (final img in items) {
          if (img is Map && img['src'] != null) {
            images.add(FormatUtils.normalizeUrl(img['src'].toString()));
          }
        }
      } else if (majorType == 'MAJOR_TYPE_OPUS' && major['opus'] is Map) {
        final opus = Map<String, dynamic>.from(major['opus']);
        if (text.isEmpty && opus['summary'] is Map) {
          text = opus['summary']['text']?.toString() ?? '';
        }
        final title = opus['title']?.toString() ?? '';
        if (title.isNotEmpty) {
          text = text.isEmpty ? title : '$title\n$text';
        }
        final pics = opus['pics'] as List? ?? const [];
        for (final p in pics) {
          if (p is Map && p['url'] != null) {
            images.add(FormatUtils.normalizeUrl(p['url'].toString()));
          }
        }
      }
    }

    DynamicItem? originItem;
    if (json['orig'] is Map) {
      originItem = DynamicItem.fromJson(
        Map<String, dynamic>.from(json['orig']),
      );
    }

    int parseStatCount(String key) {
      final sub = statMod[key];
      if (sub is Map) {
        return FormatUtils.asInt(sub['count']);
      }
      return 0;
    }

    bool flag(String key, String field) {
      final sub = statMod[key];
      if (sub is! Map) return false;
      return sub[field] == true || FormatUtils.asInt(sub[field]) == 1;
    }

    final idStr = FormatUtils.safeText(json['id_str']?.toString(), '');
    final type = json['type']?.toString() ?? '';
    // The outer post and the quoted original have independent threads.
    // A video attachment inside orig never supplies the outer post's oid.
    final isForward = type == 'DYNAMIC_TYPE_FORWARD' || originItem != null;
    final explicitType = FormatUtils.asInt(basic['comment_type']);
    final commentType = isForward
        ? 17
        : explicitType > 0
        ? explicitType
        : switch (type) {
            'DYNAMIC_TYPE_AV' => 1,
            'DYNAMIC_TYPE_DRAW' => 11,
            'DYNAMIC_TYPE_ARTICLE' => 12,
            'DYNAMIC_TYPE_WORD' => 17,
            _ => 0,
          };
    final explicitId = FormatUtils.asInt(basic['comment_id_str']);
    final oid = explicitId > 0
        ? explicitId
        : FormatUtils.asInt(basic['comment_id']);
    final commentId = oid > 0 && !(isForward && explicitType == 1)
        ? oid
        : switch (commentType) {
            1 => video?.aid ?? 0,
            17 => FormatUtils.asInt(idStr),
            _ => 0,
          };

    return DynamicItem(
      idStr: idStr,
      type: type,
      authorMid: FormatUtils.asInt(author['mid']),
      authorName: author['name']?.toString() ?? '',
      authorFace: FormatUtils.normalizeUrl(author['face']?.toString()),
      pubTime: FormatUtils.safeText(author['pub_time']?.toString(), ''),
      pubAction: FormatUtils.safeText(author['pub_action']?.toString(), ''),
      text: FormatUtils.safeText(text, ''),
      images: images,
      video: video,
      origin: originItem,
      likeCount: parseStatCount('like'),
      commentCount: parseStatCount('comment'),
      commentId: commentId,
      commentType: commentType,
      commentDisabled: flag('comment', 'forbidden'),
      liked: flag('like', 'status'),
      likeDisabled: flag('like', 'forbidden'),
      forwardCount: parseStatCount('forward'),
    );
  }
}
