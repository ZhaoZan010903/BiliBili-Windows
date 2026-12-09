import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Standard Bilibili Web WBI parameter signing helper.
/// Uses the public `img_url` and `sub_url` returned by `/x/web-interface/nav`.
class WbiSigner {
  static const List<int> _mixinKeyEncTab = [
    46, 47, 18, 2, 53, 8, 23, 32, 15, 50, 10, 31, 58, 3, 45, 35,
    27, 43, 5, 49, 33, 9, 42, 19, 29, 28, 14, 39, 12, 38, 41, 13,
    37, 48, 7, 16, 24, 55, 40, 61, 26, 17, 0, 1, 60, 51, 30, 4,
    22, 25, 54, 21, 56, 59, 6, 63, 57, 62, 11, 36, 20, 34, 44, 52,
  ];

  String? _imgKey;
  String? _subKey;
  DateTime? _updatedAt;

  bool get hasValidKeys {
    if (_imgKey == null || _subKey == null || _updatedAt == null) return false;
    return DateTime.now().difference(_updatedAt!).inHours < 6;
  }

  void updateKeysFromUrls(String imgUrl, String subUrl) {
    _imgKey = _extractKey(imgUrl);
    _subKey = _extractKey(subUrl);
    _updatedAt = DateTime.now();
  }

  static String _extractKey(String url) {
    final slashIdx = url.lastIndexOf('/');
    final fileName = slashIdx >= 0 ? url.substring(slashIdx + 1) : url;
    final dotIdx = fileName.lastIndexOf('.');
    return dotIdx >= 0 ? fileName.substring(0, dotIdx) : fileName;
  }

  String _getMixinKey() {
    final orig = '${_imgKey ?? ''}${_subKey ?? ''}';
    if (orig.length < 64) return orig;
    final buffer = StringBuffer();
    for (final idx in _mixinKeyEncTab) {
      if (idx < orig.length) {
        buffer.write(orig[idx]);
      }
      if (buffer.length == 32) break;
    }
    return buffer.toString();
  }

  Map<String, dynamic> signParams(Map<String, dynamic> rawParams) {
    final mixinKey = _getMixinKey();
    final wts = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
    final params = <String, String>{};
    rawParams.forEach((key, value) {
      if (value != null) {
        params[key] = value.toString();
      }
    });
    params['wts'] = wts;

    final sortedKeys = params.keys.toList()..sort();
    final filterRegex = RegExp(r"[!'()*]");
    final queryParts = <String>[];
    final signedMap = <String, dynamic>{};

    for (final key in sortedKeys) {
      final cleaned = params[key]!.replaceAll(filterRegex, '');
      signedMap[key] = cleaned;
      final encKey = Uri.encodeQueryComponent(key).replaceAll('+', '%20');
      final encVal = Uri.encodeQueryComponent(cleaned).replaceAll('+', '%20');
      queryParts.add('$encKey=$encVal');
    }

    final queryString = queryParts.join('&');
    final wRid = md5.convert(utf8.encode('$queryString$mixinKey')).toString();
    signedMap['w_rid'] = wRid;
    return signedMap;
  }
}
