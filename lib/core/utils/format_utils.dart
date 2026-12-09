import 'package:intl/intl.dart';

class FormatUtils {
  FormatUtils._();

  static String formatCount(num? value) {
    if (value == null || value < 0) return '0';
    if (value >= 100000000) {
      return '${(value / 100000000).toStringAsFixed(1)}亿';
    }
    if (value >= 10000) {
      return '${(value / 10000).toStringAsFixed(1)}万';
    }
    return value.toInt().toString();
  }

  static String formatDuration(int seconds) {
    if (seconds <= 0) return '00:00';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = secs.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }

  static String formatDurationObj(Duration d) {
    return formatDuration(d.inSeconds);
  }

  /// Parses duration string like "12:34" or "1:02:03" into seconds.
  static int parseDurationString(dynamic raw) {
    if (raw == null) return 0;
    if (raw is int) return raw;
    if (raw is double) return raw.toInt();
    final str = raw.toString().trim();
    if (str.isEmpty) return 0;
    final asInt = int.tryParse(str);
    if (asInt != null) return asInt;
    final parts = str.split(':').map((e) => int.tryParse(e) ?? 0).toList();
    if (parts.length == 2) {
      return parts[0] * 60 + parts[1];
    }
    if (parts.length == 3) {
      return parts[0] * 3600 + parts[1] * 60 + parts[2];
    }
    return 0;
  }

  static String formatTimestamp(int? unixSeconds) {
    if (unixSeconds == null || unixSeconds <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inSeconds < 60) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays < 7) return '${diff.inDays}天前';
    if (dt.year == now.year) {
      return DateFormat('MM-dd').format(dt);
    }
    return DateFormat('yyyy-MM-dd').format(dt);
  }

  static String formatFullDateTime(int? unixSeconds) {
    if (unixSeconds == null || unixSeconds <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
    return DateFormat('yyyy-MM-dd HH:mm').format(dt);
  }

  static String normalizeUrl(String? url) {
    if (url == null || url.isEmpty) return '';
    if (url.startsWith('//')) return 'https:$url';
    if (url.startsWith('http://')) {
      return url.replaceFirst('http://', 'https://');
    }
    return url;
  }

  static String stripHtmlTags(String input) {
    return input
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .trim();
  }
}
