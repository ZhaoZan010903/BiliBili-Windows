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

  /// Formats integer counts with locale grouping (e.g. `12,345`) for stats/totals.
  static String formatExactCount(num? value) {
    if (value == null || value < 0) return '0';
    return NumberFormat.decimalPattern().format(value.toInt());
  }

  /// Formats Bilibili coin balance preserving `.5` when present (e.g. `128.5` / `128`).
  static String formatCoinBalance(double? value) {
    if (value == null || value < 0) return '0';
    if ((value - value.truncateToDouble()).abs() < 0.01) {
      return NumberFormat.decimalPattern().format(value.toInt());
    }
    return value.toStringAsFixed(1);
  }

  /// Guards missing / null / literal `"null"` values so users never see `"null"`.
  static String safeText(String? value, [String placeholder = '-']) {
    if (value == null) return placeholder;
    final t = value.trim();
    final lower = t.toLowerCase();
    if (t.isEmpty ||
        lower == 'null' ||
        lower == 'none' ||
        lower == 'undefined') {
      return placeholder;
    }
    return t;
  }

  /// Normalizes bangumi/cinema scores (returns `""` for invalid/zero, avoids `"9.8分分"`).
  static String formatScore(String? raw) {
    if (raw == null) return '';
    final cleaned = raw.replaceAll('分', '').trim();
    final v = double.tryParse(cleaned);
    if (v == null || v <= 0) return '';
    return '${v.toStringAsFixed(1)}分';
  }

  /// Safely parses `int` from `num` or numeric `String` (handles Bilibili's `"--"` play counts).
  static int asInt(dynamic value, [int fallback = 0]) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim()) ?? fallback;
  }

  /// Returns the first non-null, non-empty string among [candidates].
  /// Guards against Bilibili APIs returning `""` instead of `null` before fallback keys.
  static String firstNonEmpty(
    List<dynamic> candidates, [
    String fallback = '',
  ]) {
    for (final c in candidates) {
      if (c == null) continue;
      final s = c.toString().trim();
      if (s.isNotEmpty && s.toLowerCase() != 'null') return s;
    }
    return fallback;
  }

  /// Converts raw exceptions (`DioException`, `BiliApiException`) into concise user messages.
  static String friendlyError(Object? error, [String fallback = '加载失败，请稍后重试']) {
    if (error == null) return fallback;
    final raw = error.toString().trim();
    if (raw.isEmpty || raw.toLowerCase() == 'null') return fallback;
    if (raw.contains('SocketException') || raw.contains('connectionError')) {
      return '网络连接异常，请检查网络后重试';
    }
    if (raw.contains('TimeoutException') || raw.contains('timeout')) {
      return '请求超时，请稍后重试';
    }
    final apiMatch = RegExp(r'^BiliApiException(?:\([^)]*\))?:\s*')
        .firstMatch(raw);
    if (apiMatch != null) {
      final msg = raw.substring(apiMatch.end).trim();
      return msg.isNotEmpty ? msg : fallback;
    }
    if (raw.startsWith('Exception:')) {
      final msg = raw.replaceFirst('Exception:', '').trim();
      return msg.isNotEmpty ? msg : fallback;
    }
    if (raw.length > 80) return '${raw.substring(0, 78)}…';
    return raw;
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

  static final _entities = RegExp(
    r'&(amp|lt|gt|quot|apos|nbsp|#\d{1,7}|#[xX][0-9a-fA-F]{1,6});',
  );

  /// Decode exactly once. Comment text may legitimately contain < or >.
  static String decodeEntities(String text) {
    if (!text.contains('&')) return text;
    return text.replaceAllMapped(_entities, (match) {
      final value = match[1]!;
      const named = {
        'amp': '&',
        'lt': '<',
        'gt': '>',
        'quot': '"',
        'apos': "'",
        'nbsp': '\u00a0',
      };
      if (named.containsKey(value)) return named[value]!;
      final hex = value[1] == 'x' || value[1] == 'X';
      final code = int.parse(
        value.substring(hex ? 2 : 1),
        radix: hex ? 16 : 10,
      );
      if (code < 32 || code > 0x10FFFF || (code >= 0xD800 && code <= 0xDFFF)) {
        return match[0]!;
      }
      return String.fromCharCode(code);
    });
  }

  static String stripHtmlTags(String input) {
    return decodeEntities(input.replaceAll(RegExp(r'<[^>]*>'), '')).trim();
  }
}
