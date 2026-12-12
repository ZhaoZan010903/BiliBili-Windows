import 'dart:io';

import '../constants/bili_constants.dart';
import 'video_link.dart';

/// A mobile share may include a title. Only hand the public short code to
/// the resolver, never the surrounding text or the desktop account cookies.
abstract final class ShareAddress {
  static final _short = RegExp(
    r'(?:^|[\s】）(])(?:https?://)?b23\.tv/([a-zA-Z0-9_-]{1,64})(?=$|[\s/?#，。！】）])',
    caseSensitive: false,
  );
  static final _episode = RegExp(
    r'(?:^|[\s】）(])https?://(?:www\.|m\.)?bilibili\.com/bangumi/play/(ep|ss)(\d{1,15})(?=$|[/?#\s，。！】）])[^\s，。！】）]*',
  );

  static Uri? shortUrl(String input) {
    final code = _short.firstMatch(input.trim())?.group(1);
    return code == null ? null : Uri.https('b23.tv', '/$code');
  }

  static ({int season, int? episode, Duration? time})? bangumi(String input) {
    final match = _episode.firstMatch(input.trim());
    if (match == null) return null;
    final id = int.parse(match[2]!);
    if (id < 1) return null;
    try {
      final uri = Uri.parse(match[0]!.substring(match[0]!.indexOf('http')));
      return (
        season: match[1] == 'ss' ? id : 0,
        episode: match[1] == 'ep' ? id : null,
        time: VideoCue.parseTime(uri.queryParameters['t']),
      );
    } on FormatException {
      return null;
    }
  }

  static String? videoDestination(String? location) {
    final uri = location == null ? null : Uri.tryParse(location);
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        !{
          'www.bilibili.com',
          'm.bilibili.com',
          'bilibili.com',
        }.contains(uri.host) ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        !(uri.path.startsWith('/video/') ||
            uri.path.startsWith('/bangumi/play/'))) {
      return null;
    }
    return uri.replace(scheme: 'https').toString();
  }

  static Future<String?> resolve(String input) async {
    final url = shortUrl(input);
    if (url == null) return null;
    const timeout = Duration(seconds: 6);
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..userAgent = BiliConstants.userAgent;
    try {
      final request = await client.getUrl(url).timeout(timeout);
      request.followRedirects = false;
      final response = await request.close().timeout(timeout);
      if (!response.isRedirect) return null;
      return videoDestination(
        response.headers.value(HttpHeaders.locationHeader),
      );
    } on Exception {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
