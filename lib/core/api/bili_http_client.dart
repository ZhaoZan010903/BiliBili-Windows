import 'dart:io';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:path_provider/path_provider.dart';
import '../constants/bili_constants.dart';
import 'wbi_signer.dart';

class BiliApiException implements Exception {
  final int code;
  final String message;

  const BiliApiException(this.code, this.message);

  @override
  String toString() => 'BiliApiException($code): $message';
}

class BiliHttpClient {
  BiliHttpClient._();
  static final BiliHttpClient instance = BiliHttpClient._();

  late Dio dio;
  late CookieJar cookieJar;
  final WbiSigner wbiSigner = WbiSigner();
  bool _initialized = false;

  Future<void> init({bool useMemoryCookieJar = false}) async {
    if (_initialized) return;

    if (useMemoryCookieJar) {
      cookieJar = CookieJar();
    } else {
      final supportDir = await getApplicationSupportDirectory();
      final cookieDir = Directory('${supportDir.path}${Platform.pathSeparator}cookies');
      if (!await cookieDir.exists()) {
        await cookieDir.create(recursive: true);
      }
      cookieJar = PersistCookieJar(
        ignoreExpires: false,
        storage: FileStorage(cookieDir.path),
      );
    }

    dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 12),
        headers: {
          'User-Agent': BiliConstants.userAgent,
          'Referer': BiliConstants.referer,
          'Accept': 'application/json, text/plain, */*',
          'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
        },
      ),
    );

    dio.interceptors.add(CookieManager(cookieJar));
    _initialized = true;

    await ensureBaseCookies();
  }

  /// Ensures anonymous session cookies (buvid3 / buvid4 / b_nut) exist so public Web APIs succeed.
  Future<void> ensureBaseCookies() async {
    try {
      final uri = Uri.parse('https://www.bilibili.com');
      final existing = await cookieJar.loadForRequest(uri);
      final hasBuvid3 = existing.any((c) => c.name == 'buvid3');
      final hasBnut = existing.any((c) => c.name == 'b_nut');
      if (!hasBuvid3 || !hasBnut) {
        try {
          await dio.get(
            'https://www.bilibili.com/',
            options: Options(
              responseType: ResponseType.plain,
              headers: {'Accept': 'text/html,application/xhtml+xml,*/*;q=0.8'},
            ),
          );
        } catch (_) {}
      }
      final afterHome = await cookieJar.loadForRequest(uri);
      if (!afterHome.any((c) => c.name == 'buvid3')) {
        final res = await dio.get('${BiliConstants.apiBase}/x/frontend/finger/spi');
        final data = res.data;
        if (data is Map && data['code'] == 0 && data['data'] is Map) {
          final b3 = data['data']['b_3']?.toString();
          final b4 = data['data']['b_4']?.toString();
          final newCookies = <Cookie>[];
          if (b3 != null && b3.isNotEmpty) {
            newCookies.add(Cookie('buvid3', b3)
              ..domain = '.bilibili.com'
              ..path = '/');
          }
          if (b4 != null && b4.isNotEmpty) {
            newCookies.add(Cookie('buvid4', b4)
              ..domain = '.bilibili.com'
              ..path = '/');
          }
          if (newCookies.isNotEmpty) {
            await cookieJar.saveFromResponse(uri, newCookies);
          }
        }
      }
    } catch (_) {
      // Non-fatal; subsequent requests still proceed.
    }
  }

  Future<void> ensureWbiKeys({bool force = false}) async {
    if (!force && wbiSigner.hasValidKeys) return;
    try {
      final res = await dio.get('${BiliConstants.apiBase}/x/web-interface/nav');
      final data = res.data;
      if (data is Map && data['data'] is Map) {
        final wbiImg = data['data']['wbi_img'];
        if (wbiImg is Map) {
          final imgUrl = wbiImg['img_url']?.toString() ?? '';
          final subUrl = wbiImg['sub_url']?.toString() ?? '';
          if (imgUrl.isNotEmpty && subUrl.isNotEmpty) {
            wbiSigner.updateKeysFromUrls(imgUrl, subUrl);
          }
        }
      }
    } catch (_) {}
  }

  Future<String?> getCookieValue(String name) async {
    final cookies =
        await cookieJar.loadForRequest(Uri.parse('https://api.bilibili.com'));
    for (final c in cookies) {
      if (c.name == name) return c.value;
    }
    return null;
  }

  Future<String?> getCsrf() => getCookieValue('bili_jct');

  Future<bool> hasLoginCookie() async {
    final sess = await getCookieValue('SESSDATA');
    return sess != null && sess.isNotEmpty;
  }

  Future<String> getCookieHeader() async {
    final cookies =
        await cookieJar.loadForRequest(Uri.parse('https://api.bilibili.com'));
    return cookies.map((c) => '${c.name}=${c.value}').join('; ');
  }

  Future<void> clearSession() async {
    await cookieJar.deleteAll();
    await ensureBaseCookies();
    await ensureWbiKeys(force: true);
  }

  Future<Map<String, dynamic>> getJson(
    String url, {
    Map<String, dynamic>? params,
    bool signWbi = false,
    Map<String, dynamic>? headers,
  }) async {
    Map<String, dynamic>? queryParams = params;
    if (signWbi) {
      await ensureWbiKeys();
      queryParams = wbiSigner.signParams(params ?? const {});
    }
    final res = await dio.get(
      url,
      queryParameters: queryParams,
      options: headers != null ? Options(headers: headers) : null,
    );
    return _unwrapJson(res.data);
  }

  Future<Map<String, dynamic>> postForm(
    String url, {
    required Map<String, dynamic> data,
    bool includeCsrf = true,
    Map<String, dynamic>? headers,
  }) async {
    final payload = Map<String, dynamic>.from(data);
    if (includeCsrf && !payload.containsKey('csrf')) {
      final csrf = await getCsrf();
      if (csrf == null || csrf.isEmpty) {
        throw const BiliApiException(-101, '请先登录哔哩哔哩账号');
      }
      payload['csrf'] = csrf;
    }
    final postHeaders = <String, dynamic>{
      'Origin': BiliConstants.origin,
      ...?headers,
    };
    final res = await dio.post(
      url,
      data: payload,
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: postHeaders,
      ),
    );
    return _unwrapJson(res.data);
  }

  Map<String, dynamic> _unwrapJson(dynamic raw) {
    if (raw is! Map) {
      throw const BiliApiException(-1, '服务端返回数据格式异常');
    }
    final map = Map<String, dynamic>.from(raw);
    final code = (map['code'] as num?)?.toInt() ?? 0;
    if (code != 0) {
      final msg = map['message']?.toString() ?? map['msg']?.toString() ?? '请求失败';
      throw BiliApiException(code, msg);
    }
    return map;
  }
}
